import AVFoundation
import CoreAudio
import CryptoKit

final class GrandBank {
    static let root = "/Library/Application Support/Logic/"
    static let exs = root+"Sampler Instruments/01 Acoustic Pianos/Steinway Grand Piano 2.exs"
    static let caf = root+"EXS Factory Samples/01 Acoustic Pianos/Steinway Piano_consolidated.caf"
    static let installed: Bool = {
        guard let map = try? Data(contentsOf:URL(fileURLWithPath:exs)),
              SHA256.hash(data:map).map({String(format:"%02x",$0)}).joined() == "e6454f40d81f72306bfa70f5dc420ad8209eeb8d2be39ac524ea5078acfb38d0",
              let file = try? AVAudioFile(forReading:URL(fileURLWithPath:caf)) else { return false }
        return file.length == 45988864 && file.fileFormat.sampleRate == 44100 && file.fileFormat.channelCount == 2
    }()
    let ref: OpaquePointer
    init?(rate:Double) {
        guard Self.installed, let ptr = grandOpen(Self.exs,Self.caf,rate) else { return nil }
        ref = ptr
    }
    deinit { grandClose(ref) }
}

struct AudioInfo {
    var id: AudioDeviceID = 0
    var name = "Đầu ra mặc định"
    var rate = 0.0
    var frames: UInt32 = 0
    var wireless = false
    var options: [UInt32] = []
    static func read<T>(_ id: AudioObjectID,_ property: AudioObjectPropertySelector,_ initial:T) -> T {
        var address = AudioObjectPropertyAddress(mSelector:property,mScope:kAudioObjectPropertyScopeGlobal,mElement:kAudioObjectPropertyElementMain)
        var value = initial
        var length = UInt32(MemoryLayout<T>.size)
        let status = withUnsafeMutablePointer(to:&value) {
            AudioObjectGetPropertyData(id,&address,0,nil,&length,$0)
        }
        return status == noErr ? value : initial
    }
    static func current() -> AudioInfo {
        let id = read(AudioObjectID(kAudioObjectSystemObject),kAudioHardwarePropertyDefaultOutputDevice,UInt32(0))
        guard id != 0 else { return AudioInfo() }
        let name = read(id,kAudioObjectPropertyName,Optional<Unmanaged<CFString>>.none)?.takeRetainedValue() as String?
        let transport = read(id,kAudioDevicePropertyTransportType,UInt32(0))
        let wireless = [kAudioDeviceTransportTypeBluetooth,kAudioDeviceTransportTypeBluetoothLE,kAudioDeviceTransportTypeAirPlay].contains(transport)
        let range = read(id,kAudioDevicePropertyBufferFrameSizeRange,AudioValueRange(mMinimum:0,mMaximum:0))
        let sizes: [UInt32] = [15,16,24,32,64,128,256]
        return AudioInfo(id:id,name:name ?? "Đầu ra mặc định",rate:read(id,kAudioDevicePropertyNominalSampleRate,0.0),
                         frames:read(id,kAudioDevicePropertyBufferFrameSize,UInt32(0)),wireless:wireless,
                         options:sizes.filter { !wireless && Double($0) >= range.mMinimum && Double($0) <= range.mMaximum })
    }
    func gx61Minimum(_ source: String?) -> UInt32? {
        // Measured on this wired headphone path only. Never assume another
        // interface, sample rate or wireless route has the same timing budget.
        guard compactName(source ?? "") == "impactgx61midi1",
              name == "External Headphones", !wireless, rate == 48000,
              options.contains(15) else { return nil }
        return 15
    }
    var description: String {
        guard rate>0,frames>0 else { return "Chưa đọc được bộ đệm" }
        return String(format:"%.1f kHz  ·  %u mẫu  ·  %.2f ms / bộ đệm",rate/1000,frames,Double(frames)*1000/rate)
    }
}

// Different clients can report different frame sizes on the same device.
// Apply the measured GX61 preset or an explicit selection for this session.
final class BufferControl {
    private var original: (AudioDeviceID,UInt32,UInt32)?
    var changed: Bool { original != nil }
    private func write(_ id:AudioDeviceID,_ size:UInt32) -> Bool {
        var a = AudioObjectPropertyAddress(mSelector:kAudioDevicePropertyBufferFrameSize,mScope:kAudioObjectPropertyScopeGlobal,mElement:kAudioObjectPropertyElementMain)
        var value = size
        return AudioObjectSetPropertyData(id,&a,0,nil,4,&value) == noErr
    }
    func request(_ size:UInt32) -> Bool {
        let info = AudioInfo.current()
        guard info.frames>0,info.options.contains(size) else { return false }
        if let (id,_,expected) = original {
            if id != info.id { restore() }
            else if expected != info.frames { original=nil }
        }
        guard write(info.id,size) else { return false }
        original = (info.id,original?.1 ?? info.frames,size)
        return true
    }
    var automatic = false
    private var overloadListener: AudioObjectPropertyListenerBlock?
    private var observed: AudioDeviceID = 0
    private var address=AudioObjectPropertyAddress(mSelector:kAudioDeviceProcessorOverload,mScope:kAudioObjectPropertyScopeGlobal,mElement:kAudioObjectPropertyElementMain)
    private var lastSwitch: TimeInterval = 0
    func watch(_ device: AudioDeviceID, onChange: @escaping (UInt32)->Void) {
        stopWatching()
        lastSwitch=ProcessInfo.processInfo.systemUptime
        let handler: AudioObjectPropertyListenerBlock = { [weak self] _,_ in
            guard let self, self.automatic, self.observed==device,
                  ProcessInfo.processInfo.systemUptime-self.lastSwitch>1.0,
                  let (id,_,previous)=self.original, id==device else { return }
            let info=AudioInfo.current()
            guard info.id==id,info.frames==previous,
                  let next=info.options.first(where: { $0>previous && $0>=24 }) else { return }
            self.lastSwitch=ProcessInfo.processInfo.systemUptime
            if self.request(next) { onChange(next) }
        }
        if AudioObjectAddPropertyListenerBlock(device,&address,.main,handler)==noErr {
            observed=device
            overloadListener=handler
            automatic=true
        }
    }
    func stopWatching() {
        automatic=false
        if let listener=overloadListener {
            AudioObjectRemovePropertyListenerBlock(observed,&address,.main,listener)
            overloadListener=nil
        }
        observed=0
    }
    func restore() {
        stopWatching()
        guard let (id,before,set) = original else { return }
        if AudioInfo.read(id,kAudioDevicePropertyBufferFrameSize,UInt32(0)) == set { _ = write(id,before) }
        original = nil
    }
}

let sounds: [(String,UInt8)] = [("Grand Piano",0),("Bright Piano",1),("Electric Piano",4),("Steinway Grand",0)]
final class Instrument {
    let engine = AVAudioEngine()
    private let sampler = AVAudioUnitSampler()
    private let mixer = AVAudioMixerNode()
    private let reverb = AVAudioUnitReverb()
    private let tone = AVAudioUnitEQ(numberOfBands:2)
    private var grand: GrandBank?
    private(set) var selected = 0
    var lastFrames: UInt32 { grand.map { grandLastFrames($0.ref) } ?? 0 }
    var hasGrand: Bool { grand != nil }
    var volume = 0.65 { didSet { engine.mainMixerNode.outputVolume = Float(volume) } }
    var space = 9.0 { didSet { reverb.wetDryMix = Float(space); reverb.bypass = space == 0 } }
    var color = 0.0 { didSet {
        tone.bands[0].gain = -Float(color)*0.34
        tone.bands[1].gain = Float(color)
        tone.bypass = color == 0
    } }
    func start(offline: Bool = false, rate:Double = 44100) throws {
        let hz = offline ? rate : engine.outputNode.outputFormat(forBus:0).sampleRate
        guard hz>0,let format = AVAudioFormat(standardFormatWithSampleRate:hz,channels:2) else { throw CocoaError(.fileReadUnknown) }
        if offline { try engine.enableManualRenderingMode(.offline,format:format,maximumFrameCount:512) }
        for node in [sampler,mixer,tone,reverb] as [AVAudioNode] { engine.attach(node) }
        engine.connect(sampler,to:mixer,format:format)
        if let bank = GrandBank(rate:hz) {
            grand = bank
            let source = AVAudioSourceNode(format:format) { [bank] _,_,count,list in
                grandRender(bank.ref,list,count)
            }
            engine.attach(source)
            engine.connect(source,to:mixer,format:format)
            selected = 3
        } else { try select(0) }
        engine.connect(mixer,to:tone,format:format)
        engine.connect(tone,to:reverb,format:format)
        engine.connect(reverb,to:engine.mainMixerNode,format:format)
        tone.bands[0].filterType = .lowShelf
        tone.bands[0].frequency = 220
        tone.bands[1].filterType = .highShelf
        tone.bands[1].frequency = 2500
        for band in tone.bands { band.bypass = false }
        tone.bypass = true
        reverb.loadFactoryPreset(.mediumHall)
        reverb.wetDryMix = Float(space)
        engine.mainMixerNode.outputVolume = Float(volume)
        engine.prepare()
        try engine.start()
    }
    func select(_ i: Int, custom: URL? = nil) throws {
        silence()
        if i == 3 {
            guard hasGrand else { throw CocoaError(.fileNoSuchFile) }
        } else {
            let bank = custom ?? URL(fileURLWithPath:"/System/Library/Components/CoreAudio.component/Contents/Resources/gs_instruments.dls")
            try sampler.loadSoundBankInstrument(at:bank,program:sounds[i].1,bankMSB:UInt8(kAUSampler_DefaultMelodicBankMSB),bankLSB:0)
        }
        selected = i
    }
    func play(_ n: Int,_ v: Int) {
        if selected == 3,let grand { grandEvent(grand.ref,Int32(n),Int32(v)) }
        else if n == -1 { sampler.sendController(64,withValue:UInt8(v),onChannel:0) }
        else if v == 0 { sampler.stopNote(UInt8(n),onChannel:0) }
        else { sampler.startNote(UInt8(n),withVelocity:UInt8(v),onChannel:0) }
    }
    func silence() {
        if let grand { grandEvent(grand.ref,-2,0) }
        for cc: UInt8 in [64,123,120] { sampler.sendController(cc,withValue:0,onChannel:0) }
    }
}
