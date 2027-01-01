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
        savePractice(flush:true)
        input.configure(nil)
        if let configuration { NotificationCenter.default.removeObserver(configuration) }
        configuration = nil
        instrument?.engine.stop()
        buffers.restore()
    }
    #else
    private var suspended = false
    func tuneGX61() { audio = AudioInfo.current() }
    func suspendMobile() {
        suspended = true
        pendingRefresh?.cancel()
        stop()
        savePractice(flush:true)
        input.configure(nil)
        if let configuration { NotificationCenter.default.removeObserver(configuration) }
        configuration=nil
        instrument?.engine.stop()
        instrument=nil
    }
    func resumeMobile() {
        suspended = false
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
    @Published var muted = false { didSet {
        updateVolume()
        syncRoute()
        if oldValue != muted {
            silenceBacking()
            if muted { instrument?.silence() }
            else if pedal && !external { instrument?.play(-1,127) }
            tuneGX61()
        }
    } }
    @Published var space = 9.0 { didSet { instrument?.space = space } }
    @Published var range = 0
    @Published var showKeys = true
    @Published var doReMi = false
    @Published var active = Set<Int>()
    @Published var traces: [Trail] = []
    @Published var velocity = 0
    @Published var pedal = false
    @Published private(set) var hasLesson=false
    @Published private(set) var practiceError=""
    @Published private(set) var faster=false
    @Published private(set) var duet=false
    @Published private(set) var backingLevel=75
    @Published private(set) var savedBars=[String:Int]()
    func setBackingLevel(_ value:Int) {
        backingLevel=min(100,max(0,value))
        if backingLevel==0 {silenceBacking()}
        schedulePracticeSave()
    }
    func backingVelocity(_ raw:Int)->Int {
        Int(mpVolume(Int32(raw),Int32(backingLevel)))
    }
    @Published private(set) var backingKeys=Set<Int>()
    @Published private(set) var trouble=[Int:PracticeTrouble]()
    private var practiceStore:PracticeStore?
    private var revision=UUID()
    private var saveTimer:Timer?
    private var backing=PracticeBacking()
    private var backingTimer:Timer?
    private var soundedStep:Int?

    func usePracticeStore(_ store:PracticeStore) {
        if let (lesson,index,point)=store.read() {
            loadLesson(lesson,index:index,point:point)
            practice=point.active
        }
        practiceStore=store
    }
    private func schedulePracticeSave() {
        guard practiceStore != nil,hasLesson,saveTimer==nil,!listening else {return}
        let task=Timer(timeInterval:0.8,repeats:false) { [weak self] _ in
            self?.saveTimer=nil
            self?.savePractice()
        }
        saveTimer=task
        RunLoop.main.add(task,forMode:.common)
    }
    func savePractice(flush:Bool=false) {
        guard let store=practiceStore,hasLesson else {return}
        saveTimer?.invalidate()
        saveTimer=nil
        if !listening {
            let p=passage
            let index=(p.first...p.last).contains(step) ? step:p.first
            let point=PracticePoint(revision:revision,selection:p.selection,
                sourceStep:p.beats[index].sourceStep,hand:p.hand,percent:speedPercent,
                loop:p.loop,faster:faster,duet:duet,active:practice,trouble:trouble,
                backingLevel:backingLevel,bar:p.notation.stepBar[index]+1,catalogID:p.piece.catalogID,previewBPM:selectedPreviewBPM)
            store.write(p.piece,point) { [weak self] in self?.practiceError="Không lưu được tiến độ trên máy." }
        }
        if flush {store.flush()}
    }
    func resumeLesson() {
        guard hasLesson else {return}
        stop()
        practice=true
        showLibrary=false
        if current==nil {jump(passage.first)}
    }
    var speedPercent:Int {Int((passage.speed*100).rounded())}
    func setFaster(_ enabled:Bool) {
        faster=enabled
        if enabled {
            if speedPercent>=100 {changeSpeed(65)}
            passage.loop=true
            jump(passage.first)
        }
        schedulePracticeSave()
    }
    func toggleLoop() {
        passage.loop.toggle()
        if !passage.loop {faster=false}
    }
    private func rewardLap() {
        guard faster,passage.loop else {return}
        let next=metrics.reward(length:passage.last-passage.first+1,percent:speedPercent,clean:wrong.isEmpty)
        if next != speedPercent {passage.speed=Double(next)/100}
    }
    var spots:[PracticeSpot] {
        let side=passage.hand
        return trouble.compactMap { key,mistakes -> PracticeSpot? in
            guard key%3==side, mistakes.total>=2 else {return nil}
            return PracticeSpot(id:key/3,mistakes:mistakes)
        }.sorted {
            $0.mistakes.total==$1.mistakes.total ? $0.id<$1.id : $0.mistakes.total>$1.mistakes.total
        }
    }
    func clearTrouble() {
        trouble=trouble.filter{$0.key%3 != passage.hand}
        schedulePracticeSave()
    }
    func drill(_ bar:Int) {
        guard passage.selectBar(bar) else {return}
        passage.loop=true
        showReport=false
        jump(passage.first)
    }
    func chooseHand(_ side:Int) {
        guard passage.canFilter(side) else {return}
        passage.filter(side)
        jump(passage.first)
    }
    var canDuet:Bool {
        passage.hand != 0 && passage.canFilter(3-passage.hand)
    }
    var hasIntro:Bool {
        duet && step==passage.first && passage.beats[step].sourceStep>passage.selection.lowerBound
    }
    func setDuet(_ enabled:Bool) {
        silenceBacking()
        duet=enabled && canDuet
        schedulePracticeSave()
    }
    private func silenceBacking(keepTempo:Bool=false) {
        backingTimer?.invalidate()
        backingTimer=nil
        for key in backingKeys where !active.contains(key) {routeNote(key,0)}
        if keepTempo {backing.stopNotes()} else {backing=PracticeBacking()}
        if !backingKeys.isEmpty {backingKeys=[]}
        soundedStep=nil
    }
    func advanceBacking(at now:Double) {
        let events=backing.advance(to:now,player:active)
        for event in events {routeNote(event.key,backingVelocity(event.value))}
        if !events.isEmpty {backingKeys=backing.sounding}
        if !backing.busy {
            backingTimer?.invalidate()
            backingTimer=nil
        }
    }
    func playIntro() {
        guard hasIntro,!playing,!muted else {return}
        silenceBacking()
        cueBacking(intro:true)
    }
    private func cueBacking(intro:Bool=false) {
        guard duet,backingLevel>0,!muted,!recording,!playing,soundedStep != step else {return}
        if !intro {
            if step==passage.first && (soundedStep != nil || laps>0) {silenceBacking(keepTempo:passage.loop && laps>0)}
            soundedStep=step
        }
        let now=fixedTime ?? clock()
        backing.cue(passage,step:step,now:now,intro:intro,attack:metrics.firstAttack)
        advanceBacking(at:now)
        guard backing.busy,backingTimer==nil else {return}
        let timer=Timer(timeInterval:0.006,repeats:true) { [weak self] timer in
            guard let self else {timer.invalidate();return}
            self.advanceBacking(at:clock())
        }
        backingTimer=timer
        RunLoop.main.add(timer,forMode:.common)
    }

    @Published var practice = false {didSet {schedulePracticeSave()}}
    @Published var passage = Passage(lessons[0]) {didSet {schedulePracticeSave()}}
    @Published var wrong = Set<Int>()
    @Published var showReport=false
    @Published var showStaff=true
    @Published var showScorePage=false
    @Published private(set) var metrics=PracticeMetrics()
    private var lastLap:PracticeMetrics?
    var report:PracticeMetrics { metrics.steps==0 ? lastLap ?? metrics : metrics }
    private func resetMetrics() {
        metrics=PracticeMetrics()
        lastLap=nil
    }
    func changeSpeed(_ percent:Int) {
        guard (1...125).contains(percent) else {return}
        silenceBacking()
        anchorPreviewClock()
        passage.speed=Double(percent)/100
        metrics.resetTiming()
    }
    static let previewTempoRange = 20...300
    @Published private var selectedPreviewBPM:Int?
    private var previewRate:Double {
        selectedPreviewBPM.map { Double($0) / passage.piece.openingBPM } ?? passage.speed
    }
    var previewBPM:Int {
        selectedPreviewBPM ?? Int((passage.piece.openingBPM * passage.speed).rounded())
    }
    func changePreviewBPM(_ bpm:Int) {
        guard Self.previewTempoRange.contains(bpm), bpm != selectedPreviewBPM else { return }
        anchorPreviewClock()
        selectedPreviewBPM = bpm
        schedulePracticeSave()
    }
    private func anchorPreviewClock() {
        if listening && playing {
            let now = fixedTime ?? clock()
            previewOffset = previewPosition(at: now)
            started = now
        }
    }
    @Published var laps = 0
    private var previewReturn:Int?
    private var previewClip:Clip?
    // Seconds in the score at its original tempo, independent of playback speed.
    private var previewOffset = 0.0
    private(set) var resumeAfterScrub = false
    var previewPaused:Bool { listening && !playing && !resumeAfterScrub }
    private func previewPosition(at now:Double) -> Double {
        previewOffset + (playing ? max(0, now - started) * previewRate : 0)
    }
    @Published var listening = false
    @Published var showVideo = false
    @Published var showFingers=false
    @Published var showLibrary = false {
        didSet {
            guard oldValue != showLibrary else {return}
            if showLibrary {
                if practice,matched,let beat=current {finishStep(beat)}
                stop()
                savePractice()
                savedBars=practiceStore?.catalogBars() ?? [:]
            } else if !active.isEmpty || pedal {stop()}
        }
    }
    @Published var showHints = true
    var current:Beat? { (passage.first...passage.last).contains(step) ? passage.beats[step] : nil }
    var videoSoundURL:URL? { customURL }
    var videoCurve:[Int] { curve }
    func begin(_ piece:Piece) {
        begin(prepared:Passage(piece.restored()))
    }
    func begin(prepared lesson:Passage) {
        stop()
        savePractice()
        if lesson.hand==0,lesson.selection==lesson.full.indices,
           let (saved,index,point)=practiceStore?.read(for:lesson) {
            loadLesson(saved,index:index,point:point)
        } else {loadLesson(lesson,index:lesson.first,point:nil)}
    }
    private func loadLesson(_ lesson:Passage,index:Int,point:PracticePoint?) {
        resetMetrics()
        revision=UUID()
        trouble=point?.trouble ?? [:]
        backingLevel=min(100,max(0,point?.backingLevel ?? 75))
        duet=point?.duet==true && lesson.hand != 0 && lesson.canFilter(3-lesson.hand)
        faster=point?.faster==true && lesson.loop
        hasLesson=true
        practiceError=""
        passage=lesson
        selectedPreviewBPM = point?.previewBPM.flatMap { Self.previewTempoRange.contains($0) ? $0 : nil }
        practice=true
        showLibrary=false
        step=index
        laps=0
        wrong=[]
        if lesson.piece.notes.contains(where:{ !ranges[range].contains($0.key) }) { range=1 }
    }
    func applyFingers(_ piece:Piece) {
        resetMetrics()
        let id=(current ?? passage.beats[passage.first]).notes.first!.id
        silenceBacking()
        revision=UUID()
        passage.edited(piece)
        if !canDuet {duet=false}
        let rows=passage.beats
        step=min(passage.last,max(passage.first,rows.firstIndex { $0.notes.last!.id>=id } ?? passage.last))
        matched=false
        wrong=[]
        laps=0
    }
    func handForKey(_ key:Int) -> PianoHand {
        if practice {
            if backingKeys.contains(key) && !active.contains(key) {return passage.hand==1 ? .right : .left}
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
        resetMetrics()
        if duet && !canDuet {duet=false}
        step=min(passage.last,max(passage.first,index))
        wrong=[]
        laps=0
    }
    // A correctly played note can still be audible when the next step
    // starts. Only a fresh attack may satisfy that next step.
    private(set) var carried=Set<Int>()
    var practiceKeys:Set<Int> {active.subtracting(carried)}
    private func finishStep(_ beat:Beat) {
        guard metrics.hasStrikes else {matched=false;return}
        let mistake=metrics.finish(beat,matched:matched,speed:passage.speed,flexible:passage.piece.flexible)
        let barKey=passage.notation.stepBar[step]*3+passage.hand
        if mistake.pitch {
            wrong.insert(step)
            trouble[barKey,default:PracticeTrouble()].pitch+=1
            schedulePracticeSave()
        } else if mistake.timing {
            trouble[barKey,default:PracticeTrouble()].timing+=1
            schedulePracticeSave()
        }
        if !matched {silenceBacking()}
        if matched {
            step+=1
            if step>passage.last {
                laps+=1
                if passage.loop {
                    rewardLap()
                    soundedStep=nil
                    lastLap=metrics
                    metrics=PracticeMetrics()
                    step=passage.first; wrong=[]
                }
            }
        }
        matched=false
    }
    func evaluate(_ n:Int,_ v:Int,at time:Double) {
        guard n>=0,let beat=current,calibration==nil else {return}
        let next=step==passage.last && passage.loop ? passage.first : step+1
        let following=matched && next<=passage.last ? passage.beats[next].notes.map{$0.coreNote()} : []
        let expected=beat.notes.map{$0.coreNote()}
        let keys=practiceKeys.map{Int32($0)}
        let decision=mpDecide(expected,Int32(expected.count),following,Int32(following.count),
                              keys,Int32(keys.count),Int32(n),v>0,matched,passage.piece.flexible)
        if decision.legato {
            carried=active.subtracting([n])
            finishStep(beat)
        }
        if decision.finish {finishStep(beat);return}
        if v>0 {
            metrics.attack(n,at:time)
            if decision.extra {wrong.insert(step)}
            matched=decision.matched
            if matched {cueBacking()}
        }
    }
    func listen(from index:Int? = nil) {
        stop()
        previewReturn = step
        var unscaled = passage
        unscaled.speed = 1
        let clip = unscaled.clip()
        previewClip = clip
        listening = true
        step = index.flatMap { (passage.first...passage.last).contains($0) ? $0 : nil } ?? passage.first
        previewOffset = step == passage.first ? 0 : clip.groups[step - passage.first].time
        playPreview(clip)
    }
    func togglePreview() {
        guard !resumeAfterScrub else { return }
        guard let clip = previewClip else { listen(from: step); return }
        if playing {
            let offset = previewPosition(at: fixedTime ?? clock())
            if offset >= clip.duration && !passage.loop { stop(); return }
            previewOffset = clip.duration > 0 ? offset.truncatingRemainder(dividingBy: clip.duration) : 0
            silencePreview()
            step = passage.first + (clip.groups.lastIndex { $0.time <= previewOffset } ?? 0)
        } else {
            playPreview(clip)
        }
    }
    func editPreviewSlider(_ editing:Bool) {
        guard let clip = previewClip else { return }
        if editing {
            guard playing else { return }
            resumeAfterScrub = true
            silencePreview()
            previewOffset = clip.groups[step - passage.first].time
        } else if resumeAfterScrub {
            resumeAfterScrub = false
            playPreview(clip)
        }
    }
    func seekPreview(_ index:Int) {
        guard let clip = previewClip else { jump(index); return }
        let wasPlaying = playing
        if wasPlaying { silencePreview() }
        step = min(passage.last, max(passage.first, index))
        previewOffset = clip.groups[step - passage.first].time
        if wasPlaying { playPreview(clip) }
    }
    private func silencePreview() {
        timer?.invalidate()
        timer = nil
        for key in active { press(key, 0, fromTrack: true) }
        if pedal { press(-1, 0, fromTrack: true) }
        playing = false
    }
    private func playPreview(_ clip:Clip) {
        let base = passage.first
        playEvents(clip.events, from: previewOffset, loopDuration: clip.duration) { [weak self] elapsed in
            guard let self else { return }
            while self.step < self.passage.last && elapsed >= clip.groups[self.step - base + 1].time {
                self.step += 1
            }
        }
    }
    private func endPreview() {
        guard listening else {return}
        step=previewReturn ?? passage.first
        previewReturn=nil
        resumeAfterScrub=false
        previewClip=nil
        previewOffset=0
        listening=false
        schedulePracticeSave()
    }
    @Published var step = 0 {didSet {schedulePracticeSave()}}
    @Published var matched = false
    @Published var recording = false
    @Published var playing = false
    @Published var demo = false
    @Published var take = [Event]()
    @Published var archiveMessage=""
    @Published var showTakes=false
    private(set) var archive:TakeArchive?
    private var takeFile:URL?
    private var checkpoint:Timer?
    func useArchive(_ store:TakeArchive) {
        archive=store
        do {
            for entry in try store.entries() {
                if let events=try? store.read(entry) {
                    take=events
                    takeFile=entry.id
                    archiveMessage="Đã mở bản thu gần nhất"
                    return
                }
                archiveMessage="Một bản thu bị lỗi. Hãy kiểm tra lịch sử."
            }
        } catch { archiveMessage="Không đọc được thư mục bản thu." }
    }
    func openTake(_ entry:TakeArchive.Entry) throws {
        guard let archive,!recording else {return}
        let events=try archive.read(entry)
        stop()
        take=events
        takeFile=entry.id
        saved=false
        archiveMessage="Đã mở bản thu"
    }
    func deleteTake(_ entry:TakeArchive.Entry) throws {
        guard let archive,!recording else {return}
        try archive.remove(entry)
        if takeFile==entry.id { take=[];takeFile=nil;saved=false;archiveMessage="" }
    }
    private func saveTake(final:Bool) {
        checkpoint?.invalidate()
        checkpoint=nil
        guard let archive,let file=takeFile,take.contains(where:{$0.key>=0 && $0.value>0}) else {return}
        if final {archiveMessage="Đã tự lưu trên máy"}
        archive.write(take,to:file,final:final) { [weak self] in
            guard self?.takeFile==file else {return}
            self?.archiveMessage="Không tự lưu được. Hãy lưu MIDI trước khi thoát."
        }
    }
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

    #if os(macOS)
    func handleSpace(down:Bool, repeating:Bool) {
        guard !repeating else { return }
        if practice {
            if down && (listening || !muted || external) { togglePreview() }
        } else {
            sustain(down, physical:false)
        }
    }
    #endif

    private var initialized = false
    private var clearTraces: Timer?
    func setup() {
        guard !initialized else { return }
        initialized = true
        useArchive(TakeArchive())
        if !CommandLine.arguments.contains("--check-mobile") {
            usePracticeStore(PracticeStore())
        }
        startAudio()
        input.refresh = { [weak self] in self?.scan() }
        input.receive = { [weak self] n,v,time in self?.receiveMIDI(n,v,time) }
        if input.start() { scan() } else { midiError = "Không mở được Core MIDI." }
    #if os(macOS)
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching:[.keyDown,.keyUp]) { [weak self] e in
            guard let self, !self.showVideo, !self.showFingers, !self.showLibrary, !self.showTakes, !self.showReport,
                  let window = NSApp.keyWindow, window.attachedSheet == nil,
                  e.modifierFlags.intersection([.command,.control,.option]).isEmpty || e.type == .keyUp
            else { return e }
            let inStudio = window == NSApp.mainWindow && window.sheetParent == nil && !(window is NSPanel)
            let inScore = self.showScorePage && e.keyCode == 49 && window.sheetParent != nil
            guard inStudio || inScore else { return e }
            let down = e.type == .keyDown
            if down, let editor = e.window?.firstResponder as? NSTextView, editor.isEditable { return e }
            if e.keyCode == 53 { if down { self.stop() }; return nil }
            if e.keyCode == 49 {
                if self.practice && e.modifierFlags.contains(.shift) { return e }
                self.handleSpace(down:down, repeating:e.isARepeat)
                return nil
            }
            if let ch = e.charactersIgnoringModifiers?.lowercased().first, let i = keymap.firstIndex(of:ch) {
                if !e.isARepeat { self.press(60+i,down ? 84 : 0) }
                return nil
            }
            return e
        }
        blur = NotificationCenter.default.addObserver(forName:NSApplication.didResignActiveNotification,object:nil,queue:.main) { [weak self] _ in
            if let self, !self.playing && !self.listening { self.stop() }
        }
    #endif
    }
    func receiveMIDI(_ n:Int,_ v:Int,_ time:Double) {
        if n == -2 {
            silenceBacking()
            // CC120/123 silence notes. They are not transport stop commands.
            for key in active { press(key,0,fromTrack:true,alreadySent:true,midiTime:time) }
            if pedal { press(-1,0,fromTrack:true,alreadySent:true,midiTime:time) }
            physicalPedal=false
            spacePedal=false
            metrics.pause()
            matched=false
            return
        }
        if n == -1 {
            physicalPedal = v >= 64
            if spacePedal { return }
        }
        press(n,v,alreadySent:true,midiTime:time)
        if n>=0 && v>0 { learn(v) }
    }
    func scan() {
        #if os(iOS)
        guard !suspended else { return }
        #endif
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
        if playing || listening { return }
        var sent=false
        if physical { physicalPedal = on }
        else {
            spacePedal = on
            sent=input.setManualSustain(on)
        }
        let new = physicalPedal || spacePedal
        if new != pedal { press(-1,new ? 127 : 0,alreadySent:sent) }
    }
    func syncRoute() {
        #if os(iOS)
        guard !suspended else { input.configure(nil); return }
        #endif
        guard !playing, !listening, input.source != 0 else { input.configure(nil); return }
        let out = external ? output : nil
        let synth = muted ? nil : instrument
        let curve = self.curve
        input.configure { [weak self] n,v in
            if n == -2 {
                if let out {
                    _ = out.send(-64,0)
                    _ = out.send(v == 120 ? -120 : -123,0)
                } else { synth?.silence() }
                return
            }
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
        if (playing || listening) && !fromTrack { return }
        let now = fixedTime ?? clock()
        carried.remove(n)
        if v>0 && backingKeys.contains(n) {
            backing.release(n)
            backingKeys.remove(n)
            if !alreadySent {routeNote(n,0)}
        }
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
            if let archive {
                if takeFile==nil && n>=0 && v>0 {
                    takeFile=archive.newFile()
                    saveTake(final:false)
                } else if takeFile != nil && checkpoint==nil {
                    let timer=Timer(timeInterval:1,repeats:false) { [weak self] _ in
                        self?.saveTake(final:false)
                    }
                    checkpoint=timer
                    RunLoop.main.add(timer,forMode:.common)
                }
            }
        }
        if practice && !fromTrack && !showFingers && !showVideo && !showLibrary && !showReport && !settingsOpen {
            evaluate(n,v,at:midiTime ?? now)
        }
    }
    var settingsOpen=false
    func stop() {
        silenceBacking()
        metrics.pause()
        calibration=nil
        input.configure(nil)
        timer?.invalidate()
        timer = nil
        for n in active { press(n,0,fromTrack:true) }
        if pedal { press(-1,0,fromTrack:true) }
        matched = false
        spacePedal = false
        physicalPedal = false
        if recording {saveTake(final:true)}
        recording = false
        playing = false
        endPreview()
        demo = false
        if external { _ = output.send(-64,0); _ = output.send(-123,0) }
        instrument?.silence()
        syncRoute()
    }
    func record() {
        stop()
        take = []
        takeFile=nil
        archiveMessage=""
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
    private func playEvents(_ events:[Event], from offset:Double=0, loopDuration:Double=0, update: ((Double)->Void)? = nil) {
        playing = true
        syncRoute()
        started = listening ? (fixedTime ?? clock()) : clock()
        var next = 0
        if offset > 0 {
            // Restore held keys and pedal resonance when entering in the middle of a note.
            var held = [Int:Int](), ringing = [Int:Int]()
            var pedalDown = false
            while next < events.count && events[next].time <= offset {
                let e = events[next]
                if e.key == -1 {
                    pedalDown = e.value >= 64
                    if !pedalDown { ringing.removeAll() }
                } else if e.value > 0 {
                    held[e.key] = e.value
                    ringing.removeValue(forKey: e.key)
                } else if let velocity = held.removeValue(forKey: e.key), pedalDown {
                    ringing[e.key] = velocity
                }
                next += 1
            }
            if pedalDown { press(-1, 127, fromTrack: true) }
            for (key, velocity) in ringing {
                press(key, velocity, fromTrack: true)
                press(key, 0, fromTrack: true)
            }
            for (key, velocity) in held { press(key, velocity, fromTrack: true) }
        }
        let t = Timer(timeInterval:0.006,repeats:true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            func deliver(_ dt:Double) {
                update?(dt)
                while next < events.count, events[next].time <= dt {
                    let e = events[next]
                    self.press(e.key,e.value,fromTrack:true)
                    next += 1
                }
            }
            let now = self.fixedTime ?? clock()
            let dt = self.listening ? self.previewPosition(at: now) : self.elapsed
            deliver(dt)
            // The last note-off can precede B by an entire rest.
            if next == events.count && self.listening && dt<loopDuration {return}
            if next == events.count && self.listening && self.passage.loop && loopDuration>0 {
                // Reuse this timer and the prepared clip. Keep the original beat
                // grid even when a timer tick arrives late or the UI was busy.
                self.previewOffset = dt.truncatingRemainder(dividingBy: loopDuration)
                self.started = now
                self.step=self.passage.first
                next=0
                deliver(dt.truncatingRemainder(dividingBy:loopDuration))
                return
            }
            if next == events.count {
                t.invalidate()
                self.timer = nil
                self.endPreview()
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
