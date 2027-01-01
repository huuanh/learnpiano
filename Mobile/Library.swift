import QuickLook
import SwiftUI
import UniformTypeIdentifiers

private enum LibraryResult {
    case lesson(Passage)
    case sheets([ScoreFile],ScoreBatch)
}

struct MobileLibrary:View {
    @ObservedObject var s:Studio
    @Environment(\.dismiss) var dismiss
    @State private var query=""
    @State private var genre=""
    @State private var trinhTitle=""
    @State private var level=0
    @State private var page=0
    @State private var importing=false
    @State private var files=[ScoreFile]()
    @State private var exercises=[WorkbookExercise]()
    @State private var printedPage:URL?
    private let workbookFolder=Bundle.main.bundleURL.appending(path:"PianoThayMinh")
    @State private var errorText=""
    @State private var loading:Task<Void,Never>?
    @AppStorage("mobile.fits61") private var only61=false
    var matching:[StudySong] {
        StudySong.all.filter{$0.inGenre(genre,song:trinhTitle) && (level==0 || $0.level==level)
            && (!only61 || $0.fits61) && $0.matches(query)}
    }
    var body:some View {
        NavigationStack {
            VStack(spacing:8){
                ResumeLessonButton(s:s).padding(.horizontal)
                NavigationLink {
                    workbook
                } label:{
                    HStack {
                        Label("Piano thầy Minh",systemImage:"music.note.list")
                        Spacer()
                        Image(systemName:"chevron.right").font(.caption)
                    }.padding(.horizontal).frame(minHeight:44)
                }
                Picker("Nội dung",selection:$page) {
                    Text("Bản nhạc").tag(0)
                    Text("Luyện ngón").tag(1)
                    Text("Ảnh & PDF").tag(2)
                }.pickerStyle(.segmented).padding(.horizontal)
                if page==0 { songs }
                if page==1 {
                    List(lessons.indices,id:\.self){ i in
                        Button { s.begin(lessons[i]) } label: {
                            VStack(alignment:.leading,spacing:6){
                                Text(lessons[i].title).font(.headline)
                                Text(lessons[i].tip).font(.footnote).foregroundStyle(dim)
                            }
                        }
                    }
                }
                if page==2 {
                    List {
                        Button {importing=true}label:{Label("Thêm ảnh hoặc PDF",systemImage:"doc.badge.plus")}
                        ForEach(files){file in
                            NavigationLink { ScoreReview(s:s,item:file) } label:{
                                VStack(alignment:.leading){
                                    Text(file.title)
                                    Text("\(file.format) · \(file.pages) trang").font(.caption).foregroundStyle(dim)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Học đàn").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction){Button("Đóng"){dismiss()}}
                ToolbarItem(placement:.primaryAction){Button("Mở MIDI"){page=0;importing=true}}
            }
            .task {
                let initial=await Task.detached { (try? ScoreLibrary().all()) ?? [] }.value
                if !Task.isCancelled && loading==nil && files.isEmpty { files=initial }
            }
            .fileImporter(isPresented:$importing,allowedContentTypes:page==2 ? [.pdf,.png,.jpeg,.heic]:[.midi],allowsMultipleSelection:page==2){ result in
                do {
                    let urls=try result.get()
                    guard let first=urls.first else { return }
                    let sheets=page==2
                    load {
                        let granted=urls.filter{$0.startAccessingSecurityScopedResource()}
                        defer { for u in granted { u.stopAccessingSecurityScopedResource() } }
                        if sheets {
                            let library=ScoreLibrary()
                            let batch=library.add(urls)
                            return .sheets(try library.all(),batch)
                        }
                        return .lesson(Passage(try Piece.load(first).restored()))
                    }
                } catch {errorText=error.localizedDescription}
            }
            .alert("Thư viện",isPresented:Binding(get:{!errorText.isEmpty},set:{if !$0{errorText=""}})){
                Button("Đóng",role:.cancel){}
            }message:{Text(errorText)}
        }
        .disabled(loading != nil)
        .overlay {
            if loading != nil {
                ProgressView("Đang đọc bản nhạc…").padding(22)
                    .background(.regularMaterial,in:RoundedRectangle(cornerRadius:18))
            }
        }
        .onDisappear { loading?.cancel() }
    }
    private func load(_ work:@escaping @Sendable () throws -> LibraryResult) {
        guard loading==nil else { return }
        loading=Task { @MainActor in
            defer { loading=nil }
            do {
                let result=try await Task.detached(priority:.userInitiated,operation:work).value
                guard !Task.isCancelled else { return }
                switch result {
                case .lesson(let lesson): s.begin(prepared:lesson)
                case .sheets(let updated,let batch):
                    files=updated
                    if !batch.problems.isEmpty || batch.duplicates>0 { errorText=batch.summary }
                }
            } catch { if !Task.isCancelled { errorText=error.localizedDescription } }
        }
    }
    private var workbook:some View {
        let playable=exercises.filter { $0.referenceOnly != true }
        return List {
            Section("\(playable.count) bài tập") {
                ForEach(playable) { exercise in
                    HStack {
                        Button {
                            let folder=workbookFolder
                            load { .lesson(Passage(try exercise.piece(in:folder).restored())) }
                        } label:{
                            VStack(alignment:.leading,spacing:4) {
                                Text(exercise.title).font(.headline)
                                Text(exercise.lesson).font(.caption).foregroundStyle(.secondary)
                                if let bar=s.savedBars[exercise.id] {
                                    Label("Ô \(bar)",systemImage:"bookmark.fill").font(.caption)
                                }
                            }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                        }
                        Button { printedPage=workbookFolder.appending(path:exercise.id+".pdf") } label:{
                            Image(systemName:"doc.richtext").frame(width:44,height:44)
                        }.accessibilityLabel("Xem bản in \(exercise.title)")
                    }.buttonStyle(.borderless)
                }
            }
            Section("Đề tham khảo") {
                ForEach(exercises.filter { $0.referenceOnly == true }) { exam in
                    Button(exam.lesson) { printedPage=workbookFolder.appending(path:exam.id+".pdf") }
                }
            }
        }
        .navigationTitle("Piano thầy Minh")
        .task {
            do { exercises=try WorkbookExercise.catalog(in:workbookFolder) }
            catch { errorText="Không mở được mục lục Piano thầy Minh. \(error.localizedDescription)" }
        }
        .quickLookPreview($printedPage)
    }
    private var songs:some View {
        let filtered=matching
        return VStack(spacing:8) {
            HStack {
                Image(systemName:"magnifyingglass").foregroundStyle(dim)
                TextField("Tên bài, nghệ sĩ hoặc phim",text:$query).autocorrectionDisabled()
                if !query.isEmpty { Button {query=""} label:{Image(systemName:"xmark.circle.fill")} }
            }.padding(10).background(.white.opacity(0.09),in:RoundedRectangle(cornerRadius:12)).padding(.horizontal)
            HStack {
                Menu {
                    Picker("Thể loại",selection:$genre) {
                        Text("Mọi thể loại").tag("")
                        ForEach(SongGenre.allCases,id:\.self){Text($0.rawValue).tag($0.rawValue)}
                    }
                } label:{Label(genre.isEmpty ? "Thể loại":genre,systemImage:"music.note.list")}
                Spacer()
                Menu {
                    Picker("Độ khó",selection:$level){
                        Text("Mọi cấp độ").tag(0)
                        ForEach(1...5,id:\.self){i in Text("\(i) · \(StudySong.levels[i-1])").tag(i)}
                    }
                } label:{Label(level==0 ? "Cấp độ":"Mức \(level)",systemImage:"chart.bar")}
                Spacer()
                Button {only61.toggle()} label:{Label("61 phím",systemImage:only61 ? "checkmark.circle.fill":"circle")}
                    .foregroundStyle(only61 ? mint:dim)
            }.padding(.horizontal).font(.subheadline).lineLimit(1).minimumScaleFactor(0.75).frame(minHeight:36)
            if genre==SongGenre.trinh.rawValue {
                Picker("Ca khúc",selection:$trinhTitle) {
                    Text("Cả 5 ca khúc").tag("")
                    ForEach(StudySong.trinhTitles,id:\.self){Text($0).tag($0)}
                }.pickerStyle(.menu).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal)
            }
            if filtered.isEmpty {
                ContentUnavailableView { Label("Không có bài phù hợp",systemImage:"music.note") } actions:{
                    Button("Xóa bộ lọc"){query="";genre=""; trinhTitle=""; level=0;only61=false}
                }
            } else {
                List {
                    ForEach(1...5,id:\.self) { i in
                        let items=filtered.filter{$0.level==i}
                        if !items.isEmpty {
                            Section {
                                ForEach(items) { item in
                                    Button {
                                        load { .lesson(Passage(try item.load().restored())) }
                                    } label:{
                                        HStack {
                                            VStack(alignment:.leading,spacing:5){
                                                Text(item.title).font(.headline).foregroundStyle(.white)
                                                Text(item.artist).font(.subheadline).foregroundStyle(dim)
                                                Text(item.edition+(item.fits61 ? "":"  ·  Ngoài 61 phím")).font(.caption).foregroundStyle(item.fits61 ? mint:peach)
                                            }
                                            Spacer()
                                            if let bar=s.savedBars[item.id] {
                                                Label("Ô \(bar)",systemImage:"bookmark.fill").font(.caption).foregroundStyle(mint)
                                            }
                                            Image(systemName:"chevron.right").font(.caption)
                                        }.contentShape(Rectangle())
                                    }
                                }
                            } header:{Text("\(i) · \(StudySong.levels[i-1])    ·    \(items.count) bài").foregroundStyle(mint)}
                        }
                    }
                }.scrollDismissesKeyboard(.interactively).id("\(genre)-\(trinhTitle)-\(level)-\(only61)-\(query)")
            }
        }
    }
}

struct ScoreReview:View {
    @ObservedObject var s:Studio
    let item:ScoreFile
    @State private var text=""
    @State private var original:SheetScore?
    @State private var bpm=80
    @State private var clef=ScoreClef.piano
    @State private var issue=""
    @State private var busy=false
    @State private var preview=false
    var body:some View {
        Form {
            Section {
                Button("Xem bản gốc"){preview=true}
                Picker("Khuông nhạc",selection:$clef){
                    ForEach(ScoreClef.allCases,id:\.self){Text($0.label).tag($0)}
                }
                Button(busy ? "Đang đọc…":"Đọc nhanh"){scan()}.disabled(busy)
            }footer:{Text("Dành cho khuông in thẳng, rõ. Hãy soát cao độ, dấu hóa và nhịp trước khi tập. Đọc nhanh đặt mỗi cụm nốt cách nhau một phách.")}
            Section("Kiểm tra nốt") {
                TextEditor(text:$text).autocorrectionDisabled().font(.body.monospaced()).frame(minHeight:140)
                Text("Ví dụ   C4  D4  E4+G4  Đô5").foregroundStyle(dim).font(.caption)
                Stepper("\(bpm) BPM",value:$bpm,in:35...200,step:5)
                if !issue.isEmpty {Text(issue).foregroundStyle(peach)}
                Button("Lưu và tập"){
                    do {
                        let score=try SheetScore.edit(text,bpm:bpm,original:original)
                        let piece=try score.piece(item.title)
                        try ScoreLibrary().save(score,for:item)
                        s.begin(piece)
                    }catch{issue=error.localizedDescription}
                }.disabled(busy || text.isEmpty)
            }
        }.navigationTitle(item.title).navigationBarTitleDisplayMode(.inline)
        .task{if let old=try? ScoreLibrary().saved(item){ original=old;text=old.text;bpm=old.bpm }}
        .quickLookPreview(Binding(get:{preview ? ScoreLibrary().source(item):nil},set:{preview=$0 != nil}))
    }
    private func scan(){
        busy=true;issue=""
        let url=ScoreLibrary().source(item),mode=clef
        Task {
            defer {busy=false}
            do {
                let result=try await Task.detached{try QuickScore.scan(url,clef:mode)}.value
                original=result;text=result.text
            }catch{issue=error.localizedDescription}
        }
    }
}

struct PianoSettings:View {
    @ObservedObject var s:Studio
    @Binding var spanMode:Int
    @Environment(\.dismiss) var dismiss
    var body:some View {
        NavigationStack {
            Form {
                Section("Nguồn MIDI"){
                    Picker("Đàn",selection:Binding(get:{s.input.source},set:{s.choose($0)})){
                        Text("Chỉ cảm ứng").tag(UInt32(0))
                        ForEach(s.devices,id:\.0){device in Text(device.1).tag(device.0)}
                    }
                    Button("Tìm lại thiết bị"){s.scan()}
                    Text(s.device ?? "Kết nối đàn USB MIDI qua cáp truyền dữ liệu.").font(.footnote).foregroundStyle(dim)
                    Picker("Lực phím",selection:$s.touch){
                        Text("Nhẹ").tag(0)
                        Text("Cân bằng").tag(1)
                        Text("Nặng").tag(2)
                    }.pickerStyle(.segmented).disabled(s.calibration != nil)
                }
                Section("Hiệu chỉnh lực phím") {
                    if let hits=s.calibration {
                        let level=["nhẹ","vừa","mạnh"][min(2,hits.count/5)]
                        Text("Đánh \(level) thêm \(5-hits.count%5) lần").bold().foregroundStyle(mint)
                        ProgressView(value:Double(hits.count),total:15)
                        Text("\(hits.count)/15   ·   Lực gần nhất \(hits.last ?? 0)").monospacedDigit()
                        Button("Hủy đo"){s.calibration=nil}
                    } else {
                        Text("Đánh cùng một phím trên đàn MIDI, mỗi mức 5 lần theo hướng dẫn. Mây tự lưu theo từng cổng đàn.")
                            .font(.footnote).foregroundStyle(dim)
                        if let profile=s.profile {
                            Text("Nhẹ \(profile.soft)   ·   Vừa \(profile.middle)   ·   Mạnh \(profile.strong)").monospacedDigit()
                            Button("Đặt lại lực phím"){s.resetTouch()}
                        }
                        if !s.calibrationHint.isEmpty {Text(s.calibrationHint).font(.footnote)}
                        Button(s.profile==nil ? "Đo 15 lần nhấn":"Đo lại") {
                            s.stop()
                            s.calibrationHint=""
                            s.calibration=[]
                        }.disabled(s.device==nil || s.recording || s.playing)
                    }
                }
                Section("Salamander Grand"){
                    Toggle("Phát tiếng đàn",isOn:Binding(get:{!s.muted},set:{s.muted = !$0}))
                    Label("Âm lượng",systemImage:"speaker.wave.2")
                    Slider(value:$s.volume,in:0...1)
                    Text("Độ vang · \(Int(s.space))%")
                    Slider(value:$s.space,in:0...45)
                    Text("Sắc âm")
                    Slider(value:$s.color,in:-1...1)
                    Text("\(s.audio.name) · \(Int(s.audio.rate)) Hz · \(s.audio.frames) mẫu").font(.caption).foregroundStyle(dim)
                    if !s.audioError.isEmpty { Button("Khởi động lại tiếng đàn"){s.resumeMobile()} }
                }
                Section("Bàn phím"){
                    Toggle("Tên nốt Đô Rê Mi",isOn:$s.doReMi)
                    Picker("Quãng tám hiển thị",selection:$spanMode){
                        Text("Tự động").tag(0)
                        ForEach(1...4,id:\.self){Text("\($0)").tag($0)}
                    }
                }
                Section("Bộ mẫu âm thanh"){
                    Link("Salamander Grand Piano V3 · Alexander Holm",destination:URL(string:"https://github.com/sfzinstruments/SalamanderGrandPiano")!)
                    Link("CC BY 3.0",destination:URL(string:"https://creativecommons.org/licenses/by/3.0/")!)
                    Text("Bản MP3 từ Tone Piano. Mây chọn ba lớp lực, cắt khoảng lặng, làm nhỏ dần đuôi âm và nội suy cao độ khi phát.").font(.footnote)
                }
            }.navigationTitle("Âm thanh và MIDI").navigationBarTitleDisplayMode(.inline)
            .toolbar{Button("Xong"){dismiss()}}
        }
    }
}
