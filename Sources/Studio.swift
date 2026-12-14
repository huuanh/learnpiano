import SwiftUI
import AVFoundation
import UniformTypeIdentifiers


let ranges = [36...96,21...108,48...84]
let clock = { ProcessInfo.processInfo.systemUptime }
struct Trail {
    let key: Int
    let start: Double
    var end: Double?
    var side:PianoHand? = nil
}

final class Studio: ObservableObject {
    private var instrument: Instrument?
    let input = Input()
    let output = Output()
    @Published var outs: [(UInt32,String)] = []
    @Published var external = false
    @Published var touch = 1 { didSet { updateTouch() } }
    @Published var profile: TouchProfile? { didSet { updateTouch() } }
    @Published var calibration: [Int]?
    @Published var calibrationHint = ""
    @Published var audio = AudioInfo()
    #if os(macOS)
    var renderFrames: UInt32 { instrument?.lastFrames ?? 0 }
    @Published var bufferMessage = ""
    #endif
    @Published var hasGrand = false
    @Published var color = 0.0 { didSet { instrument?.color = color } }
    private var curve = TouchProfile.table(mode:1,profile:nil)
    var mapped: Int { curve[velocity] }
    #if os(macOS)
    let buffers = BufferControl()
    #endif
    private var configuration: NSObjectProtocol?
    private var pendingRefresh: DispatchWorkItem?
    private var customURL: URL?
    private var profileKey: String { "touch.v2." + compactName(device ?? "mac") }
    private func updateTouch() {
        curve = TouchProfile.table(mode:touch,profile:profile)
        syncRoute()
    }
    func resetTouch() {
        calibration = nil
        calibrationHint = ""
        profile = nil
        touch = 1
        UserDefaults.standard.removeObject(forKey:profileKey)
    }
    func learn(_ value: Int) {
        guard var hits=calibration, value>0 else { return }
        hits.append(value)
        if hits.count<15 { calibration=hits; return }
        calibration = nil
        guard let result=TouchProfile.measure(hits) else {
            calibrationHint = "Ba mức quá gần nhau. Kiểm tra GX61 có đang dùng lực cố định rồi thử lại."
            return
        }
        profile = result
        touch = 1
        UserDefaults.standard.set(try? JSONEncoder().encode(result),forKey:profileKey)
        calibrationHint = "Đã lưu cho nguồn MIDI này."
    }
    #if os(macOS)
    private var manualBuffer = false
    func tuneGX61() {
        guard !manualBuffer else { return }
        let info=AudioInfo.current()
        if let goal=info.gx61Minimum(device), !external, !muted, instrument?.engine.isRunning == true {
            if !buffers.automatic && buffers.request(goal) {
                buffers.watch(info.id) { [weak self] n in
                    self?.bufferMessage="Core Audio báo quá tải. Đã yêu cầu tăng lên \(n) mẫu."
                    self?.refreshBuffer()
                }
                bufferMessage = "GX61 · Tự tăng bộ đệm nếu Core Audio báo quá tải."
            }
        } else if buffers.changed {
            buffers.restore()
            bufferMessage=""
        }
        refreshBuffer()
    }
    private func refreshBuffer() {
        DispatchQueue.main.asyncAfter(deadline:.now()+0.4) { [weak self] in self?.audio=AudioInfo.current() }
    }
    func requestBuffer(_ n: UInt32) {
        manualBuffer=true
        buffers.stopWatching()
        stop()
        if n==0 { buffers.restore() }
        else if !buffers.request(n) {
            bufferMessage="Thiết bị không chấp nhận mức này."
            return
        }
        bufferMessage = "Đang kiểm tra bộ đệm…"
        DispatchQueue.main.asyncAfter(deadline:.now()+0.35) { [weak self] in
            guard let self else { return }
            self.audio = AudioInfo.current()
            self.bufferMessage = n != 0 && self.audio.frames != n ? "Thiết bị đang dùng mức khác. Xem số đo phía trên." : ""
        }
    }
    func shutdown() {
        pendingRefresh?.cancel()
        stop()
        input.configure(nil)
        if let configuration { NotificationCenter.default.removeObserver(configuration) }
        configuration = nil
        instrument?.engine.stop()
        buffers.restore()
    }
    #else
    func tuneGX61() { audio = AudioInfo.current() }
    func suspendMobile() {
        pendingRefresh?.cancel()
        stop()
        input.configure(nil)
        if let configuration { NotificationCenter.default.removeObserver(configuration) }
        configuration=nil
        instrument?.engine.stop()
        instrument=nil
    }
    func resumeMobile() {
        guard initialized, instrument?.engine.isRunning != true else { return }
        startAudio()
        syncRoute()
        scan()
    }
    #endif
    private func startAudio() {
        let previous = instrument?.selected
        if let configuration { NotificationCenter.default.removeObserver(configuration) }
        instrument?.engine.stop()
        instrument = nil
        audio = AudioInfo.current()
        let synth = Instrument()
        do {
            try synth.start()
            audio = AudioInfo.current()
            instrument = synth
            hasGrand = synth.hasGrand
            sound = synth.selected
            if let previous, previous != sound && (previous != 3 || hasGrand) {
                try synth.select(previous,custom:customURL)
                sound = previous
            }
            updateVolume()
            synth.space = space
            synth.color = color
            audioError = ""
            configuration = NotificationCenter.default.addObserver(forName:.AVAudioEngineConfigurationChange,object:synth.engine,queue:.main) { [weak self] _ in
                guard let self else { return }
                self.pendingRefresh?.cancel()
                let work=DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    let next=AudioInfo.current()
                    if self.instrument?.engine.isRunning != true || self.audio.rate != next.rate || self.audio.id != next.id {
                        self.stop()
                        self.input.configure(nil)
                        self.startAudio()
                        self.syncRoute()
                        self.tuneGX61()
                    } else { self.audio=next }
                }
                self.pendingRefresh=work
                DispatchQueue.main.asyncAfter(deadline:.now()+0.25,execute:work)
            }
        } catch { audioError = "Không khởi động được tiếng đàn. Kiểm tra đầu ra rồi mở lại ứng dụng." }
    }
    @Published var customName: String?
    var route: String {
        if external { return outs.first(where: { $0.0 == output.endpoint })?.1 ?? "MIDI Out" }
        return muted ? "Chỉ xem MIDI" : (customName ?? sounds[sound].0)
    }
    private func deferTune() { DispatchQueue.main.async { [weak self] in self?.tuneGX61() } }
    func direct(_ id: UInt32) {
        stop()
        input.configure(nil)
        defer { syncRoute() }
        if external || id != 0 { deferTune() }
        external = false
        output.endpoint = 0
        midiError = ""
        if id != 0 {
            guard nektar(device ?? ""), outs.contains(where: { $0.0 == id }),
                  output.open(input.client,id) else { midiError = "Không mở được MIDI Out."; return }
            external = true
        }
        muted = false
    }
    @Published var devices: [(UInt32,String)] = []
    @Published var midiError = ""
    @Published var audioError = ""
    @Published var sound = 0
    @Published var volume = 0.65 { didSet { updateVolume() } }
    @Published var muted = false { didSet { updateVolume(); syncRoute(); if oldValue != muted { tuneGX61() } } }
    @Published var space = 9.0 { didSet { instrument?.space = space } }
    @Published var range = 0
    @Published var showKeys = true
    @Published var doReMi = false
    @Published var active = Set<Int>()
    @Published var traces: [Trail] = []
    @Published var velocity = 0
    @Published var pedal = false
    @Published var practice = false
    @Published var passage = Passage(lessons[0])
    @Published var wrong = Set<Int>()
    @Published var laps = 0
    @Published var listening = false
    @Published var showVideo = false
    @Published var showFingers=false
    @Published var showLibrary = false
    @Published var showHints = true
    var current:Beat? { (passage.first...passage.last).contains(step) ? passage.beats[step] : nil }
    var videoSoundURL:URL? { customURL }
    var videoCurve:[Int] { curve }
    func begin(_ piece:Piece) {
        stop()
        passage=Passage(piece.restored())
        practice=true
        showLibrary=false
        step=0
        laps=0
        wrong=[]
        let low=piece.notes.map(\.key).min() ?? 60
        let high=piece.notes.map(\.key).max() ?? 60
        if !ranges[range].contains(low) || !ranges[range].contains(high) { range=1 }
    }
    func applyFingers(_ piece:Piece) {
        let id=(current ?? passage.beats[passage.first]).notes.first!.id
        passage.edited(piece)
        let rows=passage.beats
        step=min(passage.last,max(passage.first,rows.firstIndex { $0.notes.last!.id>=id } ?? passage.last))
        matched=false
        wrong=[]
        laps=0
    }
    func handForKey(_ key:Int) -> PianoHand {
        if practice {
            if let hand=current?.notes.first(where:{$0.key==key})?.hand { return hand }
            if let hand=traces.last(where:{ $0.key==key && $0.end==nil })?.side { return hand }
        }
        return key<60 ? .left : .right
    }
    #if os(macOS)
    func openLesson() {
        let dialog=NSOpenPanel()
        dialog.allowedContentTypes=[UTType(filenameExtension:"mid")!]
        guard dialog.runModal() == .OK,let url=dialog.url else { return }
        do { begin(try Piece.load(url)) }
        catch { NSAlert(error:error).runModal() }
    }
    func useTake() {
        do { begin(try Piece.from(take,title:"Bài của tôi")) }
        catch { NSAlert(error:error).runModal() }
    }
    #endif
    func jump(_ index:Int) {
        stop()
        step=min(passage.last,max(passage.first,index))
        wrong=[]
        laps=0
    }
    func evaluate(_ n:Int,_ v:Int) {
        guard n>=0, current != nil, calibration==nil else { return }
        if active.isEmpty {
            if matched {
                step+=1
                if step>passage.last {
                    laps+=1
                    if passage.loop { step=passage.first; wrong=[] }
                }
            }
            matched=false
            return
        }
        let expected=Set(target.map{ passage.piece.flexible ? $0%12 : $0 })
        let held=Set(active.map{ passage.piece.flexible ? $0%12 : $0 })
        if !held.isSubset(of:expected) && v>0 { wrong.insert(step) }
        if held==expected { matched=true }
        else if v>0 { matched=false }
    }
    func listen() {
        stop()
        let clip=passage.clip()
        let base=passage.first
        step=base
        listening=true
        playEvents(clip.events) { [weak self] elapsed in
            guard let self else { return }
            while self.step<self.passage.last && elapsed>=clip.groups[self.step-base+1].time { self.step+=1 }
        }
    }
    @Published var step = 0
    @Published var matched = false
    @Published var recording = false
    @Published var playing = false
    @Published var demo = false
    @Published var take = [Event]()
    @Published var replace = false
    @Published var saved = false
    var fixedTime: Double?
    var started = 0.0
    var elapsed: Double { recording || playing ? clock()-started : (take.last?.time ?? 0) }
    var target: [Int] { practice ? current?.keys ?? [] : [] }
    var device: String? { devices.first { $0.0 == input.source }?.1 }
    var noteText: String {
        active.sorted().map { doReMi ? syllables[$0%12] : noteName($0) }.joined(separator:"  ·  ")
    }
    private var timer: Timer?
    private var keyMonitor: Any?
    private var blur: NSObjectProtocol?
    private var manual = false
    private var physicalPedal = false
    private var spacePedal = false

    private var initialized = false
    private var clearTraces: Timer?
    func setup() {
        guard !initialized else { return }
        initialized = true
        startAudio()
        input.refresh = { [weak self] in self?.scan() }
        input.receive = { [weak self] n,v,time in
            if n == -2 { self?.stop() }
            else {
                if n == -1 { self?.physicalPedal = v >= 64 }
                if n>=0 && v>0 { self?.learn(v) }
                self?.press(n,v,alreadySent:true,midiTime:time)
            }
        }
        if input.start() { scan() } else { midiError = "Không mở được Core MIDI." }
    #if os(macOS)
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching:[.keyDown,.keyUp]) { [weak self] e in
            guard let self, !self.showVideo, !self.showFingers, !self.showLibrary, NSApp.keyWindow?.sheetParent == nil, !(NSApp.keyWindow is NSPanel),
                  NSApp.keyWindow == NSApp.mainWindow,
                  e.modifierFlags.intersection([.command,.control,.option]).isEmpty || e.type == .keyUp
            else { return e }
            let down = e.type == .keyDown
            if e.keyCode == 53 { self.stop(); return nil }
            if e.keyCode == 49 {
                if !e.isARepeat { self.sustain(down,physical:false) }
                return nil
            }
            if let ch = e.charactersIgnoringModifiers?.lowercased().first, let i = keymap.firstIndex(of:ch) {
                if !e.isARepeat { self.press(60+i,down ? 84 : 0) }
                return nil
            }
            return e
        }
        blur = NotificationCenter.default.addObserver(forName:NSApplication.didResignActiveNotification,object:nil,queue:.main) { [weak self] _ in
            if let self, !self.playing { self.stop() }
        }
    #endif
    }
    func scan() {
        outs = output.destinations()
        if external && !outs.contains(where: { $0.0 == output.endpoint }) {
            direct(0)
            muted = true
            midiError = "Mất kết nối MIDI Out. Chọn lại nơi phát."
        }
        let list = input.devices().sorted {
            func rank(_ name:String)->Int {
                compactName(name)=="impactgx61midi1" ? 0 : nektar(name) ? 1 : 2
            }
            return rank($0.1)<rank($1.1)
        }
        devices = list
        if !list.contains(where: { $0.0 == input.source }) && !manual {
            choose(list.first?.0 ?? 0, automatic:true)
        }
    }
    func choose(_ id: UInt32, automatic: Bool = false) {
        let changing = id != input.source
        if changing {
            direct(0)
            let label = devices.first { $0.0 == id }?.1 ?? ""
            range = roland(label) ? 1 : 0
            muted = roland(label)
            touch = 1
        }
        manual = !automatic && id == 0
        midiError = input.connect(id) ? "" : "Không nối được cổng này. Thử chọn lại."
        if changing {
            calibration = nil
            calibrationHint = ""
            profile = UserDefaults.standard.data(forKey:profileKey).flatMap { try? JSONDecoder().decode(TouchProfile.self,from:$0) }
        }
        syncRoute()
        if changing { tuneGX61() }
        objectWillChange.send()
    }
    func updateVolume() { instrument?.volume = muted ? 0 : volume }
    #if os(macOS)
    func loadBank() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ["sf2","dls"].compactMap { UTType(filenameExtension:$0) }
        if panel.runModal() == .OK, let url = panel.url { select(0,custom:url) }
    }
    #endif
    func select(_ index: Int,custom: URL? = nil) {
        direct(0)
        guard let instrument else { return }
        input.configure(nil)
        defer { syncRoute() }
        do {
            try instrument.select(index,custom:custom)
            customURL = custom
            customName = custom?.deletingPathExtension().lastPathComponent
            sound = index
            audioError = ""
        }
        catch { audioError = "Không nạp được bộ tiếng này." }
    }
    func sustain(_ on: Bool, physical: Bool) {
        if playing { return }
        if physical { physicalPedal = on } else { spacePedal = on }
        let new = physicalPedal || spacePedal
        if new != pedal { press(-1,new ? 127 : 0) }
    }
    func syncRoute() {
        guard !playing, input.source != 0 else { input.configure(nil); return }
        let out = external ? output : nil
        let synth = muted ? nil : instrument
        let curve = self.curve
        input.configure { [weak self] n,v in
            let value = n >= 0 ? curve[v] : v
            if let out {
                if !out.send(n == -1 ? -64 : n,value) {
                    DispatchQueue.main.async { [weak self] in self?.midiError = "Không gửi được MIDI. Kiểm tra cổng ra." }
                }
            }
            else { synth?.play(n,value) }
        }
    }
    func routeNote(_ n: Int,_ v: Int) {
        let velocity = n >= 0 ? curve[v] : v
        if external {
            if !output.send(n == -1 ? -64 : n,velocity) { midiError = "Không gửi được MIDI. Kiểm tra cổng ra." }
        } else if !muted { instrument?.play(n,velocity) }
    }
    func press(_ n: Int,_ v: Int, fromTrack: Bool = false, alreadySent: Bool = false, midiTime:Double? = nil) {
        if playing && !fromTrack { return }
        let now = fixedTime ?? clock()
        if n == -1 { pedal = v >= 64 }
        else {
            if v == 0 && !active.contains(n) { return }
            if let i = traces.lastIndex(where: { $0.key == n && $0.end == nil }) {
                traces[i].end = now
                if v != 0 && !alreadySent { routeNote(n,0) }
            }
            if v > 0 {
                active.insert(n)
                velocity = v
                traces.removeAll { ($0.end ?? now) < now-5 }
                traces.append(Trail(key:n,start:now,side:practice ? handForKey(n) : nil))
            } else { active.remove(n) }
        }
        if !alreadySent { routeNote(n,v) }
        if v == 0 && active.isEmpty {
            clearTraces?.invalidate()
            clearTraces = Timer.scheduledTimer(withTimeInterval:4.1,repeats:false) { [weak self] _ in
                if let self, self.active.isEmpty { self.traces = [] }
            }
        }
        if recording {
            let at=min(now,midiTime ?? now)
            take.append(Event(time:max(take.last?.time ?? 0,at-started),key:n,value:v))
        }
        if practice && !fromTrack && !showFingers && !showVideo && !showLibrary { evaluate(n,v) }
    }
    func stop() {
        input.configure(nil)
        timer?.invalidate()
        timer = nil
        for n in active { press(n,0,fromTrack:true) }
        if pedal { press(-1,0,fromTrack:true) }
        matched = false
        spacePedal = false
        physicalPedal = false
        recording = false
        playing = false
        if listening { step=passage.first; listening=false }
        demo = false
        if external { _ = output.send(-64,0); _ = output.send(-123,0) }
        instrument?.silence()
        syncRoute()
    }
    func record() {
        stop()
        take = []
        saved = false
        started = clock()
        recording = true
    }
    func play(_ example: Bool) {
        stop()
        let events = example ? demoSong() : take
        guard !events.isEmpty else { return }
        demo = example
        playEvents(events)
    }
    private func playEvents(_ events:[Event], update: ((Double)->Void)? = nil) {
        playing = true
        syncRoute()
        started = clock()
        var next = 0
        let t = Timer(timeInterval:0.006,repeats:true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            let dt = self.elapsed
            update?(dt)
            while next < events.count, events[next].time <= dt {
                let e = events[next]
                self.press(e.key,e.value,fromTrack:true)
                next += 1
            }
            if next == events.count {
                t.invalidate()
                self.timer = nil
                if self.listening {
                    self.step=self.passage.first
                    self.listening=false
                    if self.passage.loop { self.listen(); return }
                }
                self.playing = false
                self.demo = false
                self.syncRoute()
            }
        }
        timer = t
        RunLoop.main.add(t,forMode:.common)
    }
    #if os(macOS)
    func save() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "May Piano.mid"
        panel.allowedContentTypes = [UTType(filenameExtension:"mid")!]
        if panel.runModal() == .OK, let url = panel.url {
            do { try midiFile(take,program:sounds[sound].1).write(to:url,options:.atomic); saved = true }
            catch { NSAlert(error:error).runModal() }
        }
    }
    #endif

}
