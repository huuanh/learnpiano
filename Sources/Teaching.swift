import SwiftUI
import UniformTypeIdentifiers

struct LibraryView:View {
    @ObservedObject var s:Studio
    @State private var scores=false
    @State private var songs=true
    @State private var query=""
    @State private var genre=""
    @State private var trinhTitle=""
    @State private var level=0
    @State private var errorText=""
    @AppStorage("songbook.only61") private var only61=false

    private var filtered:[StudySong] {
        StudySong.all.filter { item in
            item.inGenre(genre,song:trinhTitle) && (level==0 || item.level==level)
            && (!only61 || item.fits61) && item.matches(query)
        }
    }
    private var catalog:some View {
        let list=filtered
        return VStack(spacing:12) {
            HStack(spacing:10) {
                HStack {
                    Image(systemName:"magnifyingglass").foregroundStyle(dim)
                    TextField("Tìm bài, tác giả hoặc phim",text:$query).textFieldStyle(.plain)
                    if !query.isEmpty {
                        Button { query="" } label:{ Image(systemName:"xmark.circle.fill") }
                            .buttonStyle(.plain).help("Xóa tìm kiếm")
                    }
                }.padding(.horizontal,10).frame(height:31).background(.white.opacity(0.08),in:RoundedRectangle(cornerRadius:8))
                Picker("Thể loại",selection:$genre) {
                    Text("Mọi thể loại").tag("")
                    ForEach(SongGenre.allCases,id:\.self) { Text($0.rawValue).tag($0.rawValue) }
                }.labelsHidden().frame(width:132)
                Picker("Độ khó",selection:$level) {
                    Text("Mọi cấp độ").tag(0)
                    ForEach(StudySong.levels.indices,id:\.self) { i in
                        Text("\(i+1) · \(StudySong.levels[i])").tag(i+1)
                    }
                }.labelsHidden().frame(width:144)
                Toggle("Vừa 61 phím",isOn:$only61).help("Chỉ hiện bài trong dải Đô2 đến Đô7 của GX61")
            }
            if genre==SongGenre.trinh.rawValue {
                Picker("Ca khúc",selection:$trinhTitle) {
                    Text("Cả 5 ca khúc").tag("")
                    ForEach(StudySong.trinhTitles,id:\.self){Text($0).tag($0)}
                }.pickerStyle(.menu).frame(maxWidth:.infinity,alignment:.leading)
            }
            if list.isEmpty {
                VStack(spacing:12) {
                    Image(systemName:"music.note.list").font(.title)
                    Text("Không có bài phù hợp").font(.headline)
                    Button("Xóa bộ lọc") { query=""; genre=""; trinhTitle=""; level=0; only61=false }
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:6) {
                        ForEach(StudySong.levels.indices,id:\.self) { i in
                            let items=list.filter{$0.level==i+1}
                            if !items.isEmpty {
                                HStack {
                                    Text("\(i+1)  ·  \(StudySong.levels[i])").font(.headline).foregroundStyle(mint)
                                    Spacer()
                                    Text("\(items.count) bài").font(.caption).foregroundStyle(dim)
                                }.padding(.top,6).padding(.bottom,3)
                                ForEach(items) { song in songRow(song) }
                            }
                        }
                    }.padding(.trailing,12)
                }.id([query,genre,trinhTitle,String(level),String(only61)])
            }
        }
    }
    private func songRow(_ song:StudySong)->some View {
        Button {
            do { s.begin(try song.load()) }
            catch { errorText="Không mở được \(song.title). \(error.localizedDescription)" }
        } label:{
            HStack(spacing:12) {
                VStack(alignment:.leading,spacing:3) {
                    Text(song.title).font(.headline)
                    Text(song.artist + "  ·  " + song.genre.rawValue).font(.system(size:12)).foregroundStyle(dim)
                }.lineLimit(1)
                Spacer()
                if let bar=s.savedBars[song.id] {
                    Label("Ô \(bar)",systemImage:"bookmark.fill").font(.caption).foregroundStyle(mint)
                }
                if !song.fits61 {
                    Text("Ngoài 61 phím").font(.caption).foregroundStyle(peach)
                        .help("Một số nốt nằm ngoài dải Đô2 đến Đô7. Hãy dùng LX706.")
                }
                Text(song.edition).foregroundStyle(dim).font(.system(size:12))
                Image(systemName:"chevron.right").foregroundStyle(mint)
            }.padding(.horizontal,14).frame(height:52).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:10))
        }.buttonStyle(.plain).help(song.tip)
    }
    var body:some View {
        if scores { ScoreShelf(s:s,showing:$scores) }
        else { builtIn }
    }
    private var builtIn:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("Học đàn").font(.title2.bold())
                Spacer()
                Picker("Thư viện",selection:$songs) {
                    Text("Bản nhạc (\(StudySong.all.count))").tag(true)
                    Text("Luyện ngón (\(lessons.count))").tag(false)
                }.pickerStyle(.segmented).labelsHidden().frame(width:320)
                Spacer()
                Button("Đóng") { s.showLibrary=false }.keyboardShortcut(.cancelAction)
            }
            ResumeLessonButton(s:s)
            if songs { catalog.frame(height:s.hasLesson ? 380:430) }
            else { drills.frame(height:430) }
            Divider()
            HStack {
                Button { scores=true } label: { Chip(icon:"doc.richtext",label:"Ảnh và PDF",color:mint) }
                Button { s.openLesson() } label: { Chip(icon:"folder",label:"Mở bài MIDI…",color:mint) }
                Button { s.useTake() } label: { Chip(icon:"waveform",label:"Tập từ bản thu",color:peach) }.disabled(s.take.isEmpty)
            }.buttonStyle(.plain)
            Text("Mây gợi ý tay và ngón cho MIDI và bản thu. Bấm Tay và ngón để kiểm tra hoặc chỉnh từng nốt trước khi xuất video.").font(.caption).foregroundStyle(dim).fixedSize(horizontal:false,vertical:true)
        }.frame(width:680).padding(22).background(panel).foregroundStyle(.white).environment(\.colorScheme,.dark)
        .alert("Bản nhạc",isPresented:Binding(get:{ !errorText.isEmpty },set:{ if !$0 { errorText="" } })) {
            Button("Đóng",role:.cancel) { errorText="" }
        } message:{ Text(errorText) }
    }
    private var drills:some View {
        VStack(alignment:.leading,spacing:5) {
            Text("Ngón 1 là ngón cái, ngón 5 là ngón út. Bấm đủ nốt rồi nối sang bước sau hoặc nhả tay.").foregroundStyle(dim)
            ForEach(lessons.indices,id:\.self) { i in
                let piece=lessons[i]
                Button { s.begin(piece) } label: {
                    HStack(spacing:15) {
                        Text(String(format:"%02d",i+1)).font(.system(size:18,weight:.medium,design:.rounded)).foregroundStyle(mint)
                        VStack(alignment:.leading,spacing:4) {
                            Text(piece.title).font(.headline)
                            Text(piece.tip).foregroundStyle(dim).font(.system(size:12))
                        }
                        Spacer()
                        Text("\(piece.beats(hand:0).count) bước").foregroundStyle(dim)
                        Image(systemName:"chevron.right").foregroundStyle(mint)
                    }.padding(.horizontal,14).frame(height:54).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:10))
                }.buttonStyle(.plain)
            }
        }
    }
}

struct LessonPanel:View {
    @ObservedObject var s:Studio
    var list:Passage { s.passage }
    var message:String {
        if s.listening { return "Quan sát phím sáng rồi thử chơi lại." }
        if s.matched { return "Đúng rồi! Chơi tiếp hoặc nhả tay." }
        if s.current==nil { return "Hoàn thành · \(list.last-list.first+1-s.wrong.count)/\(list.last-list.first+1) bước đúng ngay lần đầu" }
        if !s.active.isEmpty {
            let extra=s.practiceKeys.filter { n in !s.target.contains { list.piece.flexible ? $0%12==n%12 : $0==n } }
            if !extra.isEmpty { return "Nhả phím đỏ  ·  "+extra.sorted().map(noteName).joined(separator:"  ") }
        }
        if let beat=s.current {
            let notes=beat.keys.map { s.doReMi ? syllables[$0%12]+String($0/12-1) : noteName($0) }.joined(separator:"  ·  ")
            return notes+"      "+beat.guidance
        }
        return ""
    }
    private var visible:[Int] {
        let start=max(list.first,min(s.step-2,list.last-6))
        return Array(start...min(start+6,list.last))
    }
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Button { s.showLibrary=true } label: {
                    HStack { Image(systemName:"books.vertical.fill").foregroundStyle(mint); Text(list.piece.title).lineLimit(1); Image(systemName:"chevron.down").font(.caption) }
                }.disabled(s.playing)
                .font(.system(size:22,weight:.semibold,design:.rounded))
                Spacer()
                if list.piece.automatic {
                    Button { s.stop();s.showFingers=true } label: {
                        Label("Tay và ngón",systemImage:s.current?.review==true ? "exclamationmark.circle" : "hand.raised.fill")
                            .foregroundStyle(s.current?.review==true ? peach : mint)
                    }.disabled(s.playing)
                }
                Text(s.laps>0 && list.loop ? "Vòng \(s.laps+1)" : "Bước \(min(list.last,s.step)-list.first+1) / \(list.last-list.first+1)").foregroundStyle(mint).monospacedDigit()
            }
            HStack {
                Menu {CoachControls(s:s)} label:{
                    Label("Trợ tập",systemImage:s.duet ? "pianokeys":"slider.horizontal.3")
                }.menuStyle(.borderlessButton).fixedSize().foregroundStyle(s.duet || s.faster ? peach:mint).disabled(s.playing)
                Button {s.showScorePage=true} label:{Label("Toàn bản",systemImage:"book.pages")}.foregroundStyle(mint)
                Button(s.showStaff ? "Thẻ nốt":"Hai khuông"){s.showStaff.toggle()}.foregroundStyle(mint)
                Spacer()
                if let cue=list.chordCue(at:s.step) {
                    Text(cue).bold().foregroundStyle(peach).lineLimit(1)
                    Spacer()
                }
                Button {s.stop();s.showReport=true} label:{
                    Label(s.report.steps==0 ? "Điểm từng tay":s.report.total.summary,systemImage:"chart.bar.fill")
                }.foregroundStyle(mint).disabled(s.playing)
            }
            if s.showStaff {
                GrandStaff(s:s).frame(height:112)
            } else {
            Text(list.piece.tip).font(.system(size:14)).foregroundStyle(Color(0xe1e6f5)).lineLimit(1).minimumScaleFactor(0.7)
            HStack(spacing:7) {
                ForEach(visible,id:\.self) { i in
                    let now=i==s.step
                    Button { s.jump(i) } label: {
                        VStack(spacing:3) {
                            Text("\(i+1)").font(.system(size:11,weight:.medium))
                            Text(list.beats[i].symbol).font(.system(size:21,weight:.semibold,design:.rounded)).lineLimit(1).minimumScaleFactor(0.48)
                        }.frame(maxWidth:.infinity).frame(height:54)
                            .foregroundStyle(now ? panel : .white)
                            .background(now ? mint : i<s.step ? mint.opacity(0.23) : .white.opacity(0.12),in:RoundedRectangle(cornerRadius:11))
                    }.disabled(s.playing).help("Đến bước \(i+1)")
                }
            }
            }
            HStack {
                Text(message).font(.system(size:17,weight:.medium)).foregroundStyle(s.matched || s.current==nil ? mint : .white).lineLimit(1).minimumScaleFactor(0.65)
                Spacer()
                if s.current==nil { Button("Tập lại") { s.jump(list.first) }.foregroundStyle(peach) }
                else { Button(s.showHints ? "Ẩn gợi ý" : "Hiện gợi ý") { s.showHints.toggle() }.foregroundStyle(peach) }
            }
            HStack(spacing:14) {
                Button { s.jump(list.first) } label: { Image(systemName:"backward.end.fill") }.help("Về đầu đoạn")
                Button { s.jump(s.step-1) } label: { Image(systemName:"chevron.left") }.disabled(s.step<=list.first)
                Slider(value:Binding(get:{Double(min(s.step,list.last))},set:{s.jump(Int($0.rounded()))}),in:Double(list.first)...Double(max(list.first+1,list.last)),step:1).disabled(list.last==list.first).accessibilityLabel("Chọn bước")
                Button { s.jump(s.step+1) } label: { Image(systemName:"chevron.right") }.disabled(s.step>=list.last)
                SectionMenu(s:s).menuStyle(.borderlessButton).fixedSize()
                Button("A  \(list.first+1)") { s.passage.markStart(at:s.step); s.jump(s.step) }.disabled(s.current==nil).help("Đánh dấu đầu đoạn")
                Button("B  \(list.last+1)") { s.passage.markEnd(at:s.step); s.jump(list.first) }.disabled(s.current==nil).help("Đánh dấu cuối đoạn, gồm cả bước này")
                Button("Cả bài") { s.passage.selectSection(nil); s.jump(0) }.foregroundStyle(mint)
            }.disabled(s.playing)
        }.padding(18).frame(width:640).background(Color(0x0c1326).opacity(0.82),in:RoundedRectangle(cornerRadius:21)).padding(.leading,28).padding(.bottom,30)
    }
}

struct LessonBar:View {
    @ObservedObject var s:Studio
    var body:some View {
        Button { s.stop(); s.practice=false } label: { Chip(icon:"pianokeys",label:"Chơi tự do") }
        Button { s.showLibrary=true } label: { Chip(icon:"books.vertical",label:"Bài tập") }.disabled(s.playing)
        Spacer()
        Menu {
            ForEach(0...2,id:\.self) { i in
                Button(["Cả hai tay","Tay trái","Tay phải"][i]) {
                    s.chooseHand(i)
                }.disabled(!s.passage.canFilter(i))
            }
        } label: { Text(["Cả hai tay","Tay trái","Tay phải"][s.passage.hand]+(s.duet ? " + đệm":"")) }.fixedSize().disabled(s.playing)
        Menu {
            ForEach([50,65,75,85,100,125],id:\.self) { n in
                Button("\(n)%") { s.changeSpeed(n) }
            }
        } label: { Text("\(s.speedPercent)%"+(s.faster ? " ↑":"")) }.fixedSize().disabled(s.playing)
        Button { s.toggleLoop() } label: {
            Chip(icon:"repeat",label:s.passage.loop ? "Đang lặp" : "Lặp",color:s.passage.loop ? mint : dim)
        }
        Button { s.playing ? s.stop() : s.listen() } label: {
            Chip(icon:s.playing ? "stop.fill" : "play.fill",label:s.playing ? "Dừng" : "Nghe đoạn",color:mint)
        }.disabled(s.muted)
        Spacer()
        Button { s.stop(); s.showVideo=true } label: { Chip(icon:"video.fill",label:"Xuất video",color:peach) }.disabled(s.playing)
    }
}

struct VideoSheet:View {
    @ObservedObject var s:Studio
    var passage:Passage { s.passage }
    @State private var title:String
    @State private var instruction:String
    @State private var vertical=true
    @State private var solfege:Bool
    @State private var frame:CGImage?
    @State private var editing=false
    @State private var numbers=true
    @State private var fraction=0.0
    @State private var progress=0.0
    @State private var error=""
    @State private var savedURL:URL?
    @State private var task:Task<Void,Never>?
    @State private var speed:Double
    init(s:Studio,passage:Passage) {
        self.s=s
        _title=State(initialValue:String(passage.piece.title.prefix(48)))
        _instruction=State(initialValue:String(passage.piece.tip.prefix(90)))
        _solfege=State(initialValue:s.doReMi)
        _speed=State(initialValue:passage.speed)
    }
    var plan:MoviePlan {
        var lesson=passage
        lesson.speed=speed
        var p=MoviePlan(lesson,title,instruction,vertical,solfege)
        p.numbers=numbers
        p.color=s.color
        p.space=s.space
        p.sound=s.sound
        p.curve=s.videoCurve
        p.bank=s.videoSoundURL
        return p
    }
    @MainActor func preview() {
        do {
            let p=plan
            let drawing=try MovieCanvas(p,background:MovieCanvas.sky(p))
            guard let c=CGContext(data:nil,width:p.width/2,height:p.height/2,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            c.scaleBy(x:0.5,y:0.5)
            drawing.paint(c,at:p.previewTime(fraction))
            frame=c.makeImage()
        } catch { self.error=error.localizedDescription }
    }
    @MainActor func export() {
        let dialog=NSSavePanel()
        dialog.allowedContentTypes=[.mpeg4Movie]
        dialog.nameFieldStringValue=title.replacingOccurrences(of:"/",with:"-")+".mp4"
        guard dialog.runModal() == .OK,let url=dialog.url else { return }
        let p=plan
        do {
            let builder=try MovieExport(p,background:MovieCanvas.sky(p))
            progress=0; error=""; savedURL=nil
            task=Task { @MainActor in
                let job=Task.detached(priority:.userInitiated) {
                    try await builder.run(to:url) { amount in
                        Task { @MainActor in progress=amount }
                    }
                }
                do {
                    try await withTaskCancellationHandler(operation:{try await job.value},onCancel:{job.cancel()})
                    savedURL=url
                } catch is CancellationError { self.error="Đã hủy xuất video." }
                catch { self.error=error.localizedDescription }
                task=nil
            }
        } catch { self.error=error.localizedDescription }
    }
    var body:some View {
        HStack(spacing:25) {
            VStack {
                ZStack {
                    Color.black.opacity(0.36)
                    if let frame { Image(decorative:frame,scale:1).resizable().scaledToFit() }
                }.frame(width:355,height:422).clipShape(RoundedRectangle(cornerRadius:12))
                HStack { Text("Xem trước").font(.caption); Slider(value:$fraction).accessibilityLabel("Vị trí xem trước") }.disabled(task != nil)
            }.frame(width:355)
            VStack(alignment:.leading,spacing:15) {
                Text("Video hướng dẫn").font(.title.bold())
                Text("Bước \(passage.first+1)–\(passage.last+1)   ·   \(sounds[s.sound].0 == "Steinway Grand" ? "Steinway Grand" : s.customName ?? sounds[s.sound].0)").foregroundStyle(mint).lineLimit(1)
                VStack(alignment:.leading,spacing:12) {
                    TextField("Tên bài",text:$title).textFieldStyle(.roundedBorder)
                    TextField("Mẹo chơi hoặc lời hướng dẫn",text:$instruction,axis:.vertical).lineLimit(2...3).textFieldStyle(.roundedBorder)
                    Picker("Khung hình",selection:$vertical) {
                        Text("Dọc  9:16").tag(true); Text("Ngang  16:9").tag(false)
                    }.pickerStyle(.segmented)
                    Picker("Tốc độ",selection:$speed) {
                        ForEach([50,65,75,85,100,125],id:\.self) { n in Text("\(n)%").tag(Double(n)/100) }
                    }
                    HStack {
                        Toggle("Đô, Rê, Mi",isOn:$solfege)
                        Toggle("Số ngón",isOn:$numbers)
                        Spacer()
                        if passage.piece.automatic {
                            Button("Tay và ngón…") { editing=true }
                        }
                    }
                    Text("Cam là tay trái, xanh là tay phải. Video dùng tiếng Mac. Kiểm tra các ngón gợi ý trước khi đăng.").foregroundStyle(dim).fixedSize(horizontal:false,vertical:true)
                    Text("MP4  ·  \(vertical ? "1080 × 1920" : "1920 × 1080")  ·  30 fps  ·  \(Int(ceil(Double(plan.count)/30))) giây").font(.caption).foregroundStyle(dim)
                }.disabled(task != nil)
                if task != nil { ProgressView(value:progress); Text("Đang dựng  \(Int(progress*100))%").foregroundStyle(mint) }
                if let savedURL { Button("Đã lưu · Hiện trong Finder") { NSWorkspace.shared.activateFileViewerSelecting([savedURL]) }.foregroundStyle(mint) }
                if !error.isEmpty { Text(error).foregroundStyle(peach).lineLimit(3) }
                Spacer()
                HStack {
                    Button(task == nil ? "Đóng" : "Hủy xuất") { if let task { task.cancel() } else { s.showVideo=false } }
                    Spacer()
                    Button("Lưu video MP4…") { export() }.buttonStyle(.borderedProminent).disabled(task != nil || title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }
            }.frame(width:340,height:455)
        }.padding(25).background(panel).foregroundStyle(.white).environment(\.colorScheme,.dark)
            .interactiveDismissDisabled(task != nil)
            .sheet(isPresented:$editing,onDismiss:{ preview() }) {
                let p=plan
                let row=p.groupIndex(at:p.previewTime(fraction))
                HandEditor(passage.piece,time:passage.beats[passage.first+row].time) { s.applyFingers($0) }
            }
            .onChange(of:numbers) { preview() }
            .onAppear { preview() }
            .onChange(of:title) { _,v in title=String(v.prefix(48)); preview() }
            .onChange(of:instruction) { _,v in instruction=String(v.prefix(90)).replacingOccurrences(of:"\n",with:" "); preview() }
            .onChange(of:vertical) { preview() }
            .onChange(of:solfege) { preview() }
            .onChange(of:fraction) { preview() }
            .onChange(of:speed) { preview() }
    }
}
