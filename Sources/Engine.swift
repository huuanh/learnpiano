import AVFoundation
import CoreMIDI

final class Input {
    var client = MIDIClientRef()
    var port = MIDIPortRef()
    var source = MIDIEndpointRef()
    var refresh: () -> Void = {}
    var receive: (Int,Int,Double) -> Void = { _,_,_ in }
    // Snapshot the live route so key strikes do not wait for SwiftUI or the main queue.
    private let lock = NSLock()
    private var live: ((Int,Int)->Void)?
    private var liveID: UInt32 = 0
    private var generation = 0
    private var down = Set<Int>()
    private var manualSustain = false
    private var hardwareSustain = 0
    // Combine both pedals on the same path as incoming notes. A pending UI
    // callback must not cut a sustained chord or leave the audio pedal latched.
    func setManualSustain(_ on:Bool) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        manualSustain = on
        guard let live else { return false }
        live(-1,on ? 127 : hardwareSustain)
        return true
    }
    func configure(_ action: ((Int,Int)->Void)?) {
        lock.lock()
        defer { lock.unlock() }
        if action == nil {
            for n in down { live?(n,0) }
            if manualSustain || hardwareSustain >= 64 { live?(-1,0) }
            hardwareSustain = 0
            manualSustain = false
            down.removeAll()
            generation &+= 1
        }
        live = action
        liveID = source
    }
    private func handle(_ id: UInt32,_ key: Int,_ value: Int,_ stamp:MIDITimeStamp) {
        // Keep the packet's host time even if a busy UI delivers several notes together.
        let time=AVAudioTime.seconds(forHostTime:stamp==0 ? mach_absolute_time() : stamp)
        lock.lock()
        defer { lock.unlock() }
        guard liveID == id, let live else { return }
        let token = generation
        if key == -2 {
            down.removeAll()
            hardwareSustain = 0
            manualSustain = false
            live(key,value)
        } else if key == -1 {
            hardwareSustain = value
            if !manualSustain { live(key,value) }
        } else {
            if value == 0 { down.remove(key) }
            else if !down.insert(key).inserted { live(key,0) }
            live(key,value)
        }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.generation == token, self.source == id else { return }
            self.receive(key,value,time)
        }
    }
    func start() -> Bool {
        let status = MIDIClientCreateWithBlock("Mây Piano" as CFString, &client) { [weak self] _ in
            DispatchQueue.main.async { self?.refresh() }
        }
        guard status == noErr else { return false }
        return MIDIInputPortCreateWithProtocol(client,"Keyboard" as CFString,._1_0,&port) { [weak self] list, ref in
            guard let self else { return }
            let id = UInt32(truncatingIfNeeded: UInt(bitPattern:ref))
            var context = (Unmanaged.passUnretained(self),id)
            MIDIEventListForEachEvent(list, { ctx, stamp, msg in
                guard msg.type.rawValue == 2, let ctx else { return }
                let pair = ctx.assumingMemoryBound(to: (Unmanaged<Input>,UInt32).self).pointee
                let voice = msg.channelVoice1
                let status=Int32(voice.status.rawValue)<<4
                let data1=status==176 ? voice.controlChange.index:voice.note.number
                let data2=status==176 ? voice.controlChange.data:voice.note.velocity
                var event=MPEvent()
                guard mpDecode(status,Int32(data1),Int32(data2),&event) else {return}
                pair.0.takeUnretainedValue().handle(pair.1,Int(event.key),Int(event.value),stamp)
            }, &context)
        } == noErr
    }
    func devices() -> [(UInt32,String)] {
        (0..<MIDIGetNumberOfSources()).compactMap {
            let id = MIDIGetSource($0)
            var name: Unmanaged<CFString>?
            var offline: Int32 = 0
            MIDIObjectGetIntegerProperty(id,kMIDIPropertyOffline,&offline)
            guard id != 0, offline == 0 else { return nil }
            MIDIObjectGetStringProperty(id,kMIDIPropertyDisplayName,&name)
            return (id, (name?.takeRetainedValue() as String?) ?? "MIDI \(id)")
        }
    }
    func connect(_ id: UInt32) -> Bool {
        if source != 0 { MIDIPortDisconnectSource(port,source) }
        source = 0
        guard id != 0 else { return true }
        guard MIDIPortConnectSource(port,id,UnsafeMutableRawPointer(bitPattern:UInt(id))) == noErr else { return false }
        source = id
        return true
    }
    deinit { if client != 0 { MIDIClientDispose(client) } }
}

func compactName(_ name: String) -> String {
    name.lowercased().filter { $0.isLetter || $0.isNumber }
}
func roland(_ name: String) -> Bool {
    let id = compactName(name)
    return ["lx706","lx700","lx708","lx705"].contains { id.contains($0) }
}
func nektar(_ name: String) -> Bool {
    let id = compactName(name)
    return id.contains("gx61") || id.contains("impactgx")
}

final class Output {
    var port = MIDIPortRef()
    var endpoint: UInt32 = 0
    func destinations() -> [(UInt32,String)] {
        (0..<MIDIGetNumberOfDestinations()).compactMap {
            let id = MIDIGetDestination($0)
            var name: Unmanaged<CFString>?
            var offline: Int32 = 0
            MIDIObjectGetIntegerProperty(id,kMIDIPropertyOffline,&offline)
            MIDIObjectGetStringProperty(id,kMIDIPropertyDisplayName,&name)
            guard id != 0, offline == 0, let label = name?.takeRetainedValue() as String? else { return nil }
            return (id,label)
        }
    }
    func open(_ client: MIDIClientRef, _ id: UInt32) -> Bool {
        if port == 0 && MIDIOutputPortCreate(client,"Mây • Out" as CFString,&port) != noErr { return false }
        endpoint = id
        return true
    }
    func send(_ n: Int,_ v: Int) -> Bool {
        guard endpoint != 0 else { return false }
        var list = MIDIEventList()
        let status: UInt32 = n < 0 ? 0x20b00000 : v == 0 ? 0x20800000 : 0x20900000
        var word = status | (UInt32(n < 0 ? -n : n) << 8) | UInt32(v)
        return withUnsafeMutablePointer(to:&list) { p in
            let pkt = MIDIEventListInit(p,._1_0)
            _ = MIDIEventListAdd(p,MemoryLayout<MIDIEventList>.size,pkt,0,1,&word)
            return MIDISendEventList(port,endpoint,p) == noErr
        }
    }
}
