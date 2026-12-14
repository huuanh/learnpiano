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
    @State private var movie=false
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
            let keyHeight=max(98,min(400,h*(small ? 0.41 : s.practice && h<900 ? 0.31:0.36)))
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
                            PracticePanel(s:s,compact:small,roomy:h>690,export:{movie=true})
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
        .sheet(isPresented:$settings) { PianoSettings(s:s,spanMode:$spanMode) }
        .sheet(isPresented:$movie) { MovieSheet(s:s) }
        .alert("Thu bản mới?",isPresented:$replaceTake) {
            Button("Hủy",role:.cancel){}
            Button("Thu mới",role:.destructive){savedTake=nil;s.record()}
        } message:{Text("Bản thu trước trong phiên này sẽ được thay thế. Hãy lưu MIDI trước nếu cần.")}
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
            Button {s.stop();s.showLibrary=true} label:{
                Label("Học đàn",systemImage:"books.vertical.fill").glass(mint)
            }.disabled(s.recording)
            Button {settings=true} label:{
                Image(systemName:"slider.horizontal.3").frame(width:44,height:44)
                    .background(.white.opacity(0.1),in:Circle())
            }.accessibilityLabel("Âm thanh và MIDI")
        }.lineLimit(1).minimumScaleFactor(0.75)
    }

    private func freePlay(_ small:Bool)->some View {
        VStack(alignment:.leading,spacing:small ? 2:10) {
            Spacer(minLength:0)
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
        let notes=try await Task.detached {
            try StudySong.all.reduce(0) { total,item in
                let piece=try item.load()
                guard !piece.beats(hand:1).isEmpty,!piece.beats(hand:2).isEmpty else {throw StudyError.empty}
                return total+piece.notes.count
            }
        }.value
        let song=try StudySong.all.first{$0.id=="thang-cuoi"}!.load()
        studio.begin(song)
        for beat in studio.passage.beats {
            for k in beat.keys { studio.press(k,84,alreadySent:true) }
            for k in beat.keys { studio.press(k,0,alreadySent:true) }
        }
        guard studio.laps==1,studio.wrong.isEmpty else {throw StudyError.empty}
        studio.record()
        for k in [60,64,67]{studio.press(k,80)}
        try await Task.sleep(for:.milliseconds(200))
        studio.stop()
        let url=folder.appending(path:"check.mid")
        try midiFile(studio.take,program:0).write(to:url)
        guard try Piece.load(url).notes.count==3 else {throw StudyError.empty}
        studio.take=[]
        studio.begin(song)
        var excerpt=studio.passage
        excerpt.last=2
        var plan=MoviePlan(excerpt,song.title,song.tip,true,false)
        plan.sound=0
        let movie=MovieExport(plan,background:try MovieCanvas.sky(plan))
        report("Songs \(notes) OK, MIDI OK, exporting…")
        try await movie.run(to:folder.appending(path:"check.mp4")){_ in}
        report("PASS \(StudySong.all.count) songs, \(notes) notes, two hands, practice, MIDI, MP4. Audio \(studio.audio.rate) Hz / \(studio.audio.frames)")
    } catch { report("FAILED "+String(describing:error)) }
}
#endif
