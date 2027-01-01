import Foundation

private func checkPreviewTransport() {
    let studio = Studio()
    let notes = (0..<4).map { i in
        Strike(key:60+i, velocity:80, start:Double(i), end:Double(i)+0.75, hand:.right, id:i)
    }
    studio.begin(Piece(title:"Nghe thử", tip:"", notes:notes))
    func tick(_ time:Double) {
        studio.fixedTime = time
        RunLoop.main.run(until: Date(timeIntervalSinceNow:0.025))
    }
    #if os(macOS)
    studio.seekPreview(2)
    studio.fixedTime = 5
    studio.handleSpace(down:true, repeating:false)
    tick(5.6)
    studio.handleSpace(down:false, repeating:false)
    precondition(studio.playing && studio.step == 2)
    studio.handleSpace(down:true, repeating:false)
    studio.handleSpace(down:true, repeating:true)
    studio.handleSpace(down:false, repeating:false)
    tick(8)
    precondition(studio.previewPaused && studio.step == 2 && studio.active.isEmpty)
    studio.handleSpace(down:true, repeating:false)
    studio.handleSpace(down:false, repeating:false)
    precondition(studio.playing && studio.active == [62])
    tick(8.41)
    precondition(studio.step == 3 && studio.active == [63])
    studio.editPreviewSlider(true)
    studio.seekPreview(0)
    tick(10)
    precondition(studio.listening && !studio.playing && studio.step == 0 && studio.active.isEmpty)
    studio.seekPreview(2)
    studio.editPreviewSlider(false)
    precondition(studio.playing && studio.step == 2 && studio.active == [62])
    tick(11.1)
    precondition(studio.step == 3 && studio.active == [63])
    studio.togglePreview()
    studio.editPreviewSlider(true)
    studio.seekPreview(1)
    studio.editPreviewSlider(false)
    precondition(studio.previewPaused && studio.step == 1 && studio.active.isEmpty)
    studio.togglePreview()
    studio.editPreviewSlider(true)
    studio.stop()
    studio.editPreviewSlider(false)
    precondition(!studio.listening && !studio.playing && studio.step == 2)
    studio.practice = false
    studio.handleSpace(down:true, repeating:false)
    precondition(studio.pedal && !studio.listening)
    studio.handleSpace(down:false, repeating:false)
    precondition(!studio.pedal)
    studio.practice = true
    #endif
    studio.seekPreview(1)
    studio.fixedTime = 10
    studio.togglePreview()
    precondition(studio.playing && studio.step == 1 && studio.active == [61])
    tick(10.5)
    studio.changeSpeed(50)
    tick(11.2)
    precondition(studio.step == 1 && studio.active.isEmpty)
    studio.togglePreview()
    tick(20)
    precondition(studio.previewPaused && studio.step == 1 && studio.active.isEmpty)
    studio.togglePreview()
    tick(20.4)
    precondition(studio.step == 2 && studio.active == [62])
    studio.togglePreview()
    precondition(studio.previewPaused && studio.active.isEmpty)
    studio.togglePreview()
    precondition(studio.active == [62])
    studio.seekPreview(3)
    precondition(studio.playing && studio.active == [63])
    studio.togglePreview()
    studio.seekPreview(0)
    studio.changeSpeed(125)
    precondition(studio.previewPaused && studio.step == 0 && studio.active.isEmpty)
    studio.togglePreview()
    tick(23.8)
    precondition(!studio.playing && !studio.listening && studio.step == 1 && studio.active.isEmpty)
    studio.toggleLoop()
    studio.seekPreview(3)
    studio.togglePreview()
    tick(24.5)
    precondition(studio.playing && studio.step == 0 && studio.active == [60])
    studio.stop()
    precondition(studio.step == 3 && !studio.listening && studio.active.isEmpty)
    var sheet = try! SheetScore.edit("C4 D4 E4 F4", bpm:80).piece("Tempo")
    studio.begin(sheet)
    precondition(studio.previewBPM == 80)
    sheet.written?.openingBPM = nil
    precondition(abs(sheet.openingBPM - 80) < 0.001)
    studio.fixedTime = 30
    studio.togglePreview()
    tick(30.375)
    studio.changePreviewBPM(200)
    precondition(studio.previewBPM == 200 && studio.speedPercent == 100)
    tick(30.51)
    precondition(studio.step == 0)
    tick(30.54)
    precondition(studio.step == 1)
    studio.togglePreview()
    studio.changePreviewBPM(81)
    tick(36)
    precondition(studio.previewBPM == 81 && studio.previewPaused && studio.step == 1)
    studio.togglePreview()
    tick(36.72)
    precondition(studio.step == 2)
    studio.stop()
    print("PASS • preview seek, pause, resume, 80–200 BPM, loop and practice position")
}

func checkFollowing() {
    checkPreviewTransport()
    // Four arpeggio attacks between consecutive player cues, as in the GX61 probe.
    func exercise(_ interval:Double,_ bass:[[Int]])->Passage {
        var notes=[Strike]()
        for i in 0..<10 {
            for (j,keys) in bass.enumerated() {
                let t=Double(i*bass.count+j)*interval
                for k in keys+(j==0 ? [60+i]:[]) {
                    notes.append(Strike(key:k,velocity:72,start:t,end:t+interval*0.9,
                                        hand:k<60 ? .left:.right,id:notes.count))
                }
            }
        }
        var p=Passage(Piece(title:"Timing",tip:"",notes:notes))
        p.filter(2)
        precondition(p.beats.count==10)
        return p
    }
    let p=exercise(0.15,[[48],[55],[52],[55]])
    var backing=PracticeBacking()
    func attacks(_ plan:Passage,_ step:Int,_ now:Double,_ length:Double)->[Int] {
        backing.cue(plan,step:step,now:now)
        var notes=[Int]()
        for dt in stride(from:0.0,to:length,by:0.006) {
            notes+=backing.advance(to:now+dt,player:[]).filter{$0.value>0}.map(\.key)
        }
        return notes
    }
    precondition(attacks(p,0,0,0.26)==[48,55])
    precondition(attacks(p,1,0.26,0.26)==[48,55,52,55])
    precondition(attacks(p,2,0.52,1.2)==[48,55,52,55])
    precondition(attacks(p,3,1.72,1.2)==[48,55,52,55])
    precondition(attacks(p,4,2.92,0.46)==[48,55])
    precondition(backing.advance(to:3.49,player:[]).contains{$0.key==52 && $0.value>0})
    _=backing.advance(to:5,player:[])
    precondition(!backing.busy)
    precondition(attacks(p,5,5.5,0.61)==[48,55,52,55])
    // Preserve low bass and simultaneous chord tones over neighbouring fills.
    let dense=exercise(0.10,[[45],[56],[40],[56],[48,52],[55]])
    backing=PracticeBacking()
    precondition(attacks(dense,0,0,0.6)==[45,56,40,56,48,52,55])
    precondition(attacks(dense,1,0.24,0.24)==[45,40,48,52])
    precondition(!backing.busy)
    // A delayed callback must still use MIDI timestamps for tempo.
    backing=PracticeBacking()
    backing.cue(p,step:0,now:20,attack:10)
    backing.cue(p,step:1,now:21,attack:10.26)
    precondition(backing.advance(to:21.07,player:[]).contains{$0.key==55 && $0.value>0})

    let s=Studio()
    s.begin(prepared:p)
    s.setDuet(true)
    s.receiveMIDI(60,80,1)
    s.receiveMIDI(61,80,1.6)
    precondition(s.step==1 && s.matched && s.active==[60,61] && s.practiceKeys==[61])
    s.receiveMIDI(62,80,2.2)
    s.receiveMIDI(61,0,2.22)
    s.receiveMIDI(62,0,2.3)
    precondition(s.step==3 && s.active==[60] && s.practiceKeys.isEmpty)
    s.receiveMIDI(60,0,2.4)
    precondition(s.step==3 && s.report.steps==3 && s.report.total.extra==0 && s.report.total.onTime==2)
    s.receiveMIDI(63,80,2.8)
    s.receiveMIDI(70,80,2.9)
    precondition(!s.matched && s.step==3 && s.wrong==[3])
    s.receiveMIDI(-2,123,3)
    precondition(s.carried.isEmpty && s.active.isEmpty && s.backingKeys.isEmpty)
    // A held common note cannot replace a new attack on a repeated chord tone.
    s.begin(lessons[5])
    s.chooseHand(2)
    for k in [60,64,67] {s.receiveMIDI(k,80,0)}
    s.receiveMIDI(62,80,2)
    s.receiveMIDI(71,80,2)
    precondition(s.step==1 && !s.matched && s.carried.contains(67))
    s.receiveMIDI(67,0,2.01)
    s.receiveMIDI(67,80,2.02)
    precondition(s.matched)
    s.stop()
    precondition(s.carried.isEmpty)
    print("PASS • variable tempo, pause, priority bass/chords, MIDI clock, legato and repeated chord tones")
}

// Exercise the Studio paths used by the library and the practice controls.
func checkPracticeUpdates() throws {
    let folder=FileManager.default.temporaryDirectory.appending(path:UUID().uuidString)
    defer {try? FileManager.default.removeItem(at:folder)}
    let s=Studio()
    var notes=[Strike]()
    for i in 0..<5 {
        for (j,n) in [48,55,52,55].enumerated() {
            let at=Double(i*4+j)*0.15
            notes.append(Strike(key:n,velocity:80,start:at,end:at+0.13,hand:.left,id:notes.count))
            if j==0 {notes.append(Strike(key:60+i,velocity:82,start:at,end:at+0.33,hand:.right,id:notes.count))}
        }
    }
    let piece=Piece(title:"A–B",tip:"",notes:notes)
    var p=Passage(piece)
    p.filter(2)
    p.markEnd(at:3)
    p.loop=true
    s.begin(prepared:p)
    s.setDuet(true)
    for i in 0..<12 {
        let t=10+Double(i)*0.28
        s.fixedTime=t
        s.receiveMIDI(60+i%4,80,t)
        var hits=0,prev=Set<Int>()
        for j in 0..<46 {
            s.advanceBacking(at:t+Double(j)*0.006)
            hits+=s.backingKeys.subtracting(prev).count
            prev=s.backingKeys
        }
        precondition(hits==(i==0 ? 2:4))
        s.receiveMIDI(60+i%4,0,t+0.1)
    }
    precondition(s.laps==3 && s.wrong.isEmpty)
    s.fixedTime=22
    s.receiveMIDI(60,80,22)
    s.advanceBacking(at:22.08)
    precondition(s.backingKeys==[48]) // pause resets pace
    s.changeSpeed(85)
    s.receiveMIDI(60,0,22.1)
    precondition(s.step==1 && s.metrics.steps==1 && s.metrics.total.hit==1)
    s.receiveMIDI(61,80,22.7)
    s.showLibrary=true
    s.receiveMIDI(61,0,22.8)
    s.receiveMIDI(81,80,23)
    s.showLibrary=false
    s.receiveMIDI(81,0,23.1)
    precondition(s.step==2 && !s.matched && s.active.isEmpty && s.backingKeys.isEmpty)
    s.receiveMIDI(62,80,24)
    s.receiveMIDI(62,0,24.1)
    precondition(s.step==3 && s.report.steps==3 && s.wrong.isEmpty && s.report.total.extra==0)
    s.listen()
    precondition(s.listening && s.step==0)
    s.stop()
    precondition(s.step==3 && s.report.steps==3 && s.laps==3)
    s.fixedTime=nil
    s.begin(lessons[5])
    s.chooseHand(2)
    s.setDuet(true)
    for key in [60,64] {s.receiveMIDI(key,80,30)}
    s.changeSpeed(65)
    s.receiveMIDI(67,80,30.1)
    precondition(s.backingKeys==[48] && s.backingVelocity(80)==60)
    s.setBackingLevel(0)
    precondition(s.backingKeys.isEmpty && s.backingVelocity(80)==0)
    for key in [60,64,67] {s.receiveMIDI(key,0,30.2)}
    precondition(s.step==1 && s.metrics.total.hit==3)
    s.setBackingLevel(40)
    precondition(s.backingVelocity(80)==32 && s.backingVelocity(0)==0)
    s.stop()
    print("PASS • 3 fast A–B laps, pause, changing tempo mid-chord, opening library, preview and independent backing level")

    let root=URL(fileURLWithPath:CommandLine.arguments.contains("--bundled") ? "May Piano.app/Contents/Resources/Songbook":"Songbook")
    let catalog=StudySong.catalog(in:root)
    let a=try catalog.first{$0.id=="trinh-cat-bui-piano-1"}!.load(in:root)
    let b=try catalog.first{$0.id=="trinh-cat-bui-piano-5"}!.load(in:root)
    let state=Studio()
    state.usePracticeStore(PracticeStore(folder:folder))
    state.begin(a)
    state.chooseHand(2)
    state.setDuet(true)
    state.setBackingLevel(40)
    state.changeSpeed(85)
    state.passage.markStart(at:2)
    state.passage.markEnd(at:8)
    state.jump(5)
    let range=state.passage.selection
    for t in [1.0,2.0] {state.receiveMIDI(21,80,t);state.receiveMIDI(21,0,t+0.1)}
    let trouble=state.trouble
    state.begin(b) // switch before debounce fires
    precondition(state.step==0 && state.backingLevel==75 && state.trouble.isEmpty)
    state.chooseHand(1)
    state.setBackingLevel(60)
    state.jump(12)
    state.showLibrary=true
    precondition(state.savedBars.count==2)
    state.begin(a)
    precondition(state.step==5 && state.passage.hand==2 && state.passage.selection==range)
    precondition(state.duet && state.speedPercent==85 && state.backingLevel==40 && state.trouble==trouble)
    state.listen()
    state.stop()
    state.savePractice(flush:true)
    let next=Studio()
    next.usePracticeStore(PracticeStore(folder:folder))
    precondition(next.step==5 && next.backingLevel==40)
    next.begin(prepared:Passage(b))
    precondition(next.step==12 && next.passage.hand==1 && next.backingLevel==60 && next.trouble.isEmpty)
    next.savePractice(flush:true)
    print("PASS • Cát bụi levels 1 and 5, instant switch, saved bars, A–B, hand, trouble, backing level and relaunch")
}
