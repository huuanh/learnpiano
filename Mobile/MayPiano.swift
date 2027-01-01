import SwiftUI
import AVFoundation

@main struct MayPianoMobile:App {
    @StateObject private var studio=Studio()
    var body:some Scene {
        WindowGroup { PianoRoom(s:studio).preferredColorScheme(.dark).tint(mint) }
    }
}

extension View {
    func glass(_ color:Color = .white)->some View {
        self.font(.subheadline.weight(.semibold)).foregroundStyle(color)
            .padding(.horizontal,14).frame(minHeight:42)
            .background(.white.opacity(0.105),in:Capsule())
    }
}

struct PianoRoom:View {
    @ObservedObject var s:Studio
    @Environment(\.scenePhase) private var phase
    @State private var ready=false
    @State private var settings=false
    @State private var octave=4
    @State private var replaceTake=false
    @State private var problem=""
    @State private var spanMode=0
    @State private var savedTake:URL?

    private func span(_ width:CGFloat)->ClosedRange<Int> {
        let octaves=spanMode==0 ? (width<600 ? 1:width<960 ? 2:3):spanMode
        let n=octaves*12
        if s.practice,let beat=s.current {
            // Keep a stable window per phrase while ensuring wide chords are playable.
            let first=max(s.passage.first,(s.step/8)*8)
            let nearby=s.passage.beats[first...min(s.passage.last,first+7)].flatMap(\.keys)
            let low=nearby.min() ?? 60, high=nearby.max() ?? 72
            let fits=high-low<=max(32,n+7)
            let a=fits ? low:beat.keys.min() ?? 60, b=fits ? high:beat.keys.max() ?? 72
            let floorKey=a-(black(a) ? 1:0)
            let start=max(21,min(108-n,min(floorKey,max(21,((a+b-n+12)/24)*12))))
            return start...min(108,max(start+n,b+(black(b) ? 1:0)))
        }
        let start=max(21,min(108-n,12*(octave+1)))
        return start...(start+n)
    }
    var body:some View {
        GeometryReader { geometry in
            let w=geometry.size.width,h=geometry.size.height
            let small=h<475
            let keys=span(w)
            let keyHeight=max(98,min(400,h*(small ? (s.practice ? 0.34:0.41) : s.practice && h<900 ? 0.28:0.36)))
            ZStack {
                panel.ignoresSafeArea()
                Dusk().ignoresSafeArea().allowsHitTesting(false)
                if small {panel.opacity(0.44).ignoresSafeArea().allowsHitTesting(false)}
                if ready {
                    VStack(spacing:small ? 4:12) {
                        header(w<600)
                        if !s.audioError.isEmpty || !s.midiError.isEmpty {
                            Text(s.audioError+s.midiError).font(.caption).foregroundStyle(peach)
                        }
                        if s.practice {
                            PracticePanel(s:s,compact:small,roomy:h>690)
                        } else {
                            freePlay(small)
                        }
                        keyboardBar(keys)
                        MobileKeyboard(s:s,span:keys)
                            .frame(height:keyHeight)
                    }
                    .background(alignment:.top){
                        if !s.practice {
                            Lights(s:s,span:keys).frame(height:max(60,h-keyHeight-24))
                        }
                    }
                    .padding(.horizontal,w<600 ? 12:22).padding(.vertical,small ? 3:12)
                } else {
                    VStack(spacing:20){
                        Image(systemName:"pianokeys").font(.largeTitle).foregroundStyle(mint)
                        Text("Mây Piano").font(.largeTitle.bold())
                        ProgressView("Đang nạp tiếng đàn…")
                    }
                }
            }.foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .task {
            guard !ready else {return}
            _=await Task.detached(priority:.userInitiated){Instrument.bank}.value
            s.setup()
            if phase == .background {s.suspendMobile()}
            ready=true
            #if DEBUG && targetEnvironment(simulator)
            let args=ProcessInfo.processInfo.arguments
            let scoreID=args.first(where:{$0.hasPrefix("--score=")}).map{String($0.dropFirst(8))} ?? "thang-cuoi"
            if args.contains("--staff"),let piece=try? StudySong.all.first(where:{$0.id==scoreID})?.load() {
                s.begin(piece)
                for beat in s.passage.beats.prefix(5) {
                    for k in beat.keys {s.press(k,85,alreadySent:true,midiTime:beat.time)}
                    for k in beat.keys {s.press(k,0,alreadySent:true,midiTime:beat.time+0.1)}
                }
                if args.contains("--page"){s.showScorePage=true}
                if args.contains("--report") {s.showReport=true}
            }
            if args.contains("--library") {s.showLibrary=true}
            if args.contains("--demo") {s.play(true)}
            if args.contains("--wide") {
                let window=UIApplication.shared.connectedScenes.compactMap{$0 as? UIWindowScene}.first
                window?.requestGeometryUpdate(.iOS(interfaceOrientations:.landscapeRight))
            }
            if args.contains("--check-mobile") {
                await mobileChecks(s)
            }
            #endif
        }
        .onChange(of:phase) { _,p in
            if p == .background {s.suspendMobile()}
            else if p == .active {s.resumeMobile()}
            else {s.stop()}
        }
        .onReceive(NotificationCenter.default.publisher(for:AVAudioSession.interruptionNotification)) { note in
            if let raw=note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
               AVAudioSession.InterruptionType(rawValue:raw) == .began { s.suspendMobile() }
            else if phase == .active {s.resumeMobile()}
        }
        .sheet(isPresented:$s.showLibrary) { MobileLibrary(s:s) }
        .sheet(isPresented:$s.showTakes) { TakeHistory(s:s) }
        .onChange(of:s.showTakes) { _,open in if open {savedTake=nil} }
        .sheet(isPresented:$settings,onDismiss:{
            s.calibration=nil
            if s.practice {s.stop()}
            s.settingsOpen=false
        }) { PianoSettings(s:s,spanMode:$spanMode) }
        .sheet(isPresented:$s.showVideo) { MovieSheet(s:s) }
        .alert("Thu bản mới?",isPresented:$replaceTake) {
            Button("Hủy",role:.cancel){}
            Button("Thu mới",role:.destructive){savedTake=nil;s.record()}
        } message:{Text("Bản đã tự lưu vẫn có trong mục Bản thu trên máy. Nếu máy báo lỗi tự lưu, hãy lưu MIDI trước.")}
        .alert("Mây Piano",isPresented:Binding(get:{!problem.isEmpty},set:{if !$0{problem=""}})){
            Button("Đóng",role:.cancel){}
        } message:{Text(problem)}
    }

    private func header(_ narrow:Bool)->some View {
        HStack(spacing:10) {
            HStack(spacing:8) {
                Image(systemName:"waveform").font(.title2.weight(.bold)).foregroundStyle(mint)
                Text("Mây Piano").font(.system(size:narrow ? 19:23,weight:.bold,design:.rounded))
            }
            Spacer()
            if !narrow {
                Label(s.device ?? "Cảm ứng",systemImage:s.device==nil ? "hand.tap":"cable.connector")
                    .font(.subheadline).foregroundStyle(dim).lineLimit(1)
            }
            Button {s.showLibrary=true} label:{
                Label("Học đàn",systemImage:"books.vertical.fill").glass(mint)
            }.disabled(s.recording)
            Button {
                if s.practice {s.stop()}
                s.settingsOpen=true
                settings=true
            } label:{
                Image(systemName:"slider.horizontal.3").frame(width:44,height:44)
                    .background(.white.opacity(0.1),in:Circle())
            }.accessibilityLabel("Âm thanh và MIDI")
        }.lineLimit(1).minimumScaleFactor(0.75)
    }

    private func freePlay(_ small:Bool)->some View {
        VStack(alignment:.leading,spacing:small ? 2:10) {
            Spacer(minLength:0)
            if !s.archiveMessage.isEmpty {
                Text(s.archiveMessage).font(.caption).foregroundStyle(s.archiveMessage.hasPrefix("Không") ? peach:mint)
            }
            if !small {
                Text(s.device ?? "CHƠI TỰ DO").font(.caption.bold()).tracking(2).foregroundStyle(mint)
                Text(s.active.isEmpty ? "Salamander Grand":chord(s.active))
                    .font(.system(size:36,weight:.semibold,design:.rounded)).lineLimit(1).minimumScaleFactor(0.6)
                Text(s.active.isEmpty ? "Chạm vào phím hoặc kết nối đàn MIDI":s.noteText)
                    .font(.subheadline).lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength:12)
            }
            HStack(spacing:10) {
                Button {
                    if s.playing {s.stop()} else {s.play(s.take.isEmpty)}
                } label: {
                    Label(s.playing ? "Dừng":s.take.isEmpty ? "Nghe mẫu":"Phát lại",systemImage:s.playing ? "stop.fill":"play.fill").glass()
                }.disabled(s.recording)
                Button {
                    if s.recording {s.stop()}
                    else if s.take.isEmpty {s.record()}
                    else {replaceTake=true}
                } label: {
                    Label(s.recording ? "Dừng thu":"Thu",systemImage:s.recording ? "stop.fill":"record.circle").glass(Color(0xffafaf))
                }.disabled(s.playing)
                if !s.playing && !s.recording {
                    Button { s.showTakes=true } label:{
                        Image(systemName:"clock.arrow.circlepath").frame(width:36,height:42)
                    }.accessibilityLabel("Bản thu trên máy")
                }
                if s.playing || s.recording {
                    TimelineView(.periodic(from:.now,by:0.25)) { _ in
                        Text(String(format:"%02d:%02d",Int(s.elapsed)/60,Int(s.elapsed)%60)).font(.caption.monospacedDigit())
                    }
                } else if !s.take.isEmpty {
                    Menu {
                        Button("Tập từ bản thu"){ do {s.begin(try Piece.from(s.take,title:"Bản thu của tôi"))} catch {problem=error.localizedDescription} }
                        Button("Lưu MIDI vào Tệp"){
                            do {
                                let url=URL.documentsDirectory.appending(path:"May-\(Int(Date().timeIntervalSince1970)).mid")
                                try midiFile(s.take,program:0).write(to:url,options:.atomic)
                                savedTake=url
                            } catch {problem=error.localizedDescription}
                        }
                    } label:{ Image(systemName:"ellipsis").glass() }
                    if let url=savedTake {ShareLink(item:url){Image(systemName:"square.and.arrow.up").frame(width:35,height:40)}}
                }
                Spacer(minLength:0)
                if small {Text(s.active.isEmpty ? "Salamander Grand":chord(s.active)).font(.headline)}
            }.lineLimit(1).minimumScaleFactor(0.7)
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
    }

    private func keyboardBar(_ keys:ClosedRange<Int>)->some View {
        HStack(spacing:4) {
            if s.practice {
                Label("Trái",systemImage:"circle.fill").foregroundStyle(peach)
                Label("Phải",systemImage:"circle.fill").foregroundStyle(mint).padding(.leading,8)
            } else {
                Button {octave=max(-1,keys.lowerBound/12-2)} label:{Image(systemName:"minus").frame(width:40,height:40)}
                    .disabled(keys.lowerBound<=21 || !s.active.isEmpty).accessibilityLabel("Hạ quãng tám")
                Text(noteName(keys.lowerBound)+" – "+noteName(keys.upperBound)).monospacedDigit()
                Button {octave=keys.lowerBound/12} label:{Image(systemName:"plus").frame(width:40,height:40)}
                    .disabled(keys.upperBound>=108 || !s.active.isEmpty).accessibilityLabel("Tăng quãng tám")
            }
            Spacer()
            Button {s.stop()} label:{Image(systemName:"speaker.slash").frame(width:40,height:40)}
                .accessibilityLabel("Ngắt tiếng").disabled(s.recording)
            Button {s.sustain(!s.pedal,physical:false)} label:{
                Label("Ngân",systemImage:"pianokeys").glass(s.pedal ? mint:.white)
            }.disabled(s.playing)
        }.font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
    }
}

#if DEBUG && targetEnvironment(simulator)
@MainActor private func mobileChecks(_ studio:Studio) async {
    let folder=URL.documentsDirectory
    func report(_ message:String) {
        try? message.write(to:folder.appending(path:"checks.txt"),atomically:true,encoding:.utf8)
    }
    do {
        report("start "+studio.audioError)
        guard studio.audioError.isEmpty else {return}
        guard lessons.count==8 else {throw StudyError.empty}
        // Keep the clock fixed inside a held note while the full-screen cover opens and closes.
        let heldNotes=(0..<6).map { i in
            Strike(key:60+i,velocity:80,start:Double(i),end:Double(i)+0.9,hand:.right,id:i)
        }
        studio.begin(Piece(title:"Preview navigation",tip:"",notes:heldNotes))
        studio.fixedTime=100
        studio.seekPreview(2)
        studio.togglePreview()
        studio.fixedTime=100.45
        let anchor=studio.started
        for visible in [true,false] {
            studio.showScorePage=visible
            try await Task.sleep(for:.milliseconds(650))
            guard studio.playing,studio.started==anchor,studio.step==2,studio.active==[62] else {
                throw NSError(domain:"Preview interrupted while switching screens",code:1)
            }
        }
        studio.togglePreview()
        studio.fixedTime=110
        for visible in [true,false] {
            studio.showScorePage=visible
            try await Task.sleep(for:.milliseconds(650))
            guard studio.previewPaused,studio.step==2,studio.active.isEmpty else {
                throw NSError(domain:"Paused preview lost its position",code:2)
            }
        }
        studio.togglePreview()
        studio.fixedTime=110.6
        try await Task.sleep(for:.milliseconds(80))
        guard studio.step==3,studio.active==[63] else {
            throw NSError(domain:"Preview resumed at the wrong time",code:3)
        }
        studio.stop()
        studio.fixedTime=nil
        report("PASS preview across both screens, playing and paused")
        var octaves=Passage(lessons[7])
        guard octaves.full.count==108,octaves.notation.bars.count==30 else {throw StudyError.empty}
        octaves.filter(1)
        guard octaves.beats.count==54 else {throw StudyError.empty}
        let calibration=Studio()
        calibration.devices=[(999,"GX61 Simulator Check")]
        calibration.input.source=999
        calibration.begin(lessons[1])
        calibration.calibration=[]
        for velocity in [20,68,110] {
            for _ in 0..<5 {
                calibration.receiveMIDI(60,velocity,clock())
                calibration.receiveMIDI(60,0,clock())
            }
        }
        guard calibration.profile==TouchProfile(soft:20,middle:68,strong:110),
              calibration.step==0,calibration.metrics.steps==0,
              UserDefaults.standard.data(forKey:"touch.v2.gx61simulatorcheck") != nil else {throw StudyError.empty}
        calibration.resetTouch()
        let notes=try await Task.detached {
            try StudySong.all.reduce(0) { total,item in
                let piece=try item.load()
                guard !piece.beats(hand:1).isEmpty,!piece.beats(hand:2).isEmpty else {throw StudyError.empty}
                return total+piece.notes.count
            }
        }.value
        let workbookBars=try await Task.detached {
            let folder=Bundle.main.bundleURL.appending(path:"PianoThayMinh")
            let catalog=try WorkbookExercise.catalog(in:folder)
            let playable=catalog.filter { $0.referenceOnly != true }
            guard playable.count==69,catalog.count==71,Set(catalog.map(\.id)).count==catalog.count,
                  catalog.allSatisfy({FileManager.default.fileExists(atPath:folder.appending(path:$0.id+".pdf").path)})
            else { throw StudyError.empty }
            return try playable.reduce(0) { total,exercise in
                let lesson=Passage(try exercise.piece(in:folder))
                guard lesson.piece.catalogID==exercise.id,!lesson.beats.isEmpty,lesson.clip().duration>0 else {
                    throw StudyError.empty
                }
                return total+lesson.fullNotation.bars.count
            }
        }.value
        guard workbookBars==1909 else {throw StudyError.empty}
        let march=try StudySong.all.first{$0.id=="trinh-noi-vong-tay-lon-piano-5"}!.load()
        var chorus=Passage(march)
        chorus.selectSection(march.sections[1])
        let length=chorus.clip().duration
        chorus.filter(PianoHand.right.rawValue)
        studio.begin(prepared:chorus)
        let preview=MoviePlan(chorus,march.title,march.tip,true,false)
        guard studio.step==chorus.first,chorus.first>0,chorus.last<chorus.beats.count-1,
              abs(preview.clip.duration-preview.lead-length)<0.003,
              preview.clip.groups[0].time>preview.lead else {throw StudyError.empty}
        let song=try StudySong.all.first{$0.id=="thang-cuoi"}!.load()
        studio.begin(prepared:Passage(song.restored()))
        for modal in [\Studio.showFingers,\Studio.showVideo,\Studio.showReport] {
            studio[keyPath:modal]=true
            for k in studio.target { studio.press(k,80,alreadySent:true) }
            for k in studio.target { studio.press(k,0,alreadySent:true) }
            guard studio.step==0 && !studio.matched && studio.wrong.isEmpty else {throw StudyError.empty}
            studio[keyPath:modal]=false
        }
        for beat in studio.passage.beats {
            for k in beat.keys { studio.press(k,84,alreadySent:true,midiTime:beat.time) }
            for k in beat.keys { studio.press(k,0,alreadySent:true,midiTime:beat.time+0.1) }
        }
        guard studio.laps==1,studio.wrong.isEmpty,studio.report.total.pitch=="100%",
              studio.report.total.rhythm=="100%" else {throw StudyError.empty}
        let temp=URL.temporaryDirectory.appending(path:UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:temp)}
        let checkpoint=PracticeStore(folder:temp.appending(path:"Practice"))
        let player=Studio()
        player.usePracticeStore(checkpoint)
        player.begin(lessons[5])
        player.chooseHand(2)
        guard player.displayNotation.bars.contains(where: {bar in
            bar.marks.contains { !$0.rest && $0.hand == .left }
        }) else {throw StudyError.empty}
        for (i,beat) in player.passage.beats.enumerated() {
            guard player.practiceIndex(for:beat.sourceStep)==i,
                  player.displayNotation.stepBar[beat.sourceStep]==player.passage.notation.stepBar[i]
            else {throw StudyError.empty}
        }
        player.setDuet(true)
        player.setFaster(true)
        for t in [1.0,2.0] {
            player.receiveMIDI(25,80,t)
            player.receiveMIDI(25,0,t+0.1)
        }
        guard player.spots.first?.id==0 else {throw StudyError.empty}
        player.drill(0)
        for k in player.target {player.receiveMIDI(k,80,3)}
        guard player.backingKeys==[48],player.matched else {throw StudyError.empty}
        for k in player.target {player.receiveMIDI(k,0,3.2)}
        for beat in player.passage.beats.dropFirst() {
            let time=3+beat.time/0.65
            for k in beat.keys {player.receiveMIDI(k,80,time)}
            for k in beat.keys {player.receiveMIDI(k,0,time+0.1)}
        }
        player.stop()
        player.savePractice(flush:true)
        let reopened=Studio()
        reopened.usePracticeStore(checkpoint)
        guard reopened.duet,reopened.faster,reopened.speedPercent==70,
              reopened.passage.loop,reopened.spots.first?.id==0 else {throw StudyError.empty}
        let legato=Studio()
        legato.begin(lessons[1])
        legato.receiveMIDI(60,80,1)
        legato.receiveMIDI(62,80,1.8)
        guard legato.carried==[60],legato.matched,legato.step==1 else {throw StudyError.empty}
        legato.receiveMIDI(60,0,1.85)
        legato.receiveMIDI(62,0,2.0)
        guard legato.step==2,legato.wrong.isEmpty,legato.metrics.total.extra==0 else {throw StudyError.empty}
        studio.useArchive(TakeArchive(folder:temp))
        studio.record()
        for k in [60,64,67]{studio.press(k,80)}
        try await Task.sleep(for:.milliseconds(200))
        studio.stop()
        let fresh=Studio()
        fresh.useArchive(TakeArchive(folder:temp))
        guard fresh.take==studio.take else {throw StudyError.empty}
        let url=folder.appending(path:"check.mid")
        try midiFile(studio.take,program:0).write(to:url)
        guard try Piece.load(url).notes.count==3 else {throw StudyError.empty}
        studio.take=[]
        studio.begin(song)
        var excerpt=studio.passage
        excerpt.markEnd(at:2)
        var plan=MoviePlan(excerpt,song.title,song.tip,true,false)
        plan.sound=0
        let movie=MovieExport(plan,background:try MovieCanvas.sky(plan))
        report("Songs \(notes) OK, MIDI OK, exporting…")
        try await movie.run(to:folder.appending(path:"check.mp4")){_ in}
        report("PASS \(lessons.count) drills, \(StudySong.all.count) songs, \(notes) notes, 69 workbook exercises (\(workbookBars) bars), 2 reference sheets, preview navigation, calibration, two hands, solo staff selection, solo section timing, restore, trouble, speed, duet, legato, modal isolation, pitch, rhythm, autosave, MIDI, MP4. Audio \(studio.audio.rate) Hz / \(studio.audio.frames)")
    } catch { report("FAILED "+String(describing:error)) }
}
#endif
