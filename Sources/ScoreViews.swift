import SwiftUI
import PDFKit
import UniformTypeIdentifiers

struct ScoreShelf:View {
    @ObservedObject var s:Studio
    @Binding var showing:Bool
    let store=ScoreLibrary()
    @State private var items=[ScoreFile]()
    @State private var query=""
    @State private var notice=""
    @State private var problems=[String]()
    @State private var busy=false
    @State private var selected:ScoreFile?
    @State private var removing:ScoreFile?
    @State private var details=false

    private var visible:[ScoreFile] {
        query.isEmpty ? items : items.filter { $0.title.localizedStandardContains(query) }
    }
    private func reload() {
        do { items=try store.all() }
        catch { notice=error.localizedDescription }
    }
    private func choose() {
        let panel=NSOpenPanel()
        panel.allowedContentTypes=[.pdf,.png,.jpeg,.heic]
        panel.allowsMultipleSelection=true
        panel.message="Chọn một hoặc nhiều bản nhạc. Giữ ⌘ để chọn từng tệp."
        panel.prompt="Thêm vào thư viện"
        guard panel.runModal() == .OK else { return }
        let files=panel.urls, library=store
        busy=true
        Task {
            let result=await Task.detached(priority:.userInitiated) { library.add(files) }.value
            query=""
            reload()
            problems=result.problems
            notice=result.summary
            busy=false
            if result.added.count==1 && result.problems.isEmpty { selected=result.added.first }
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Button { showing=false } label: { Image(systemName:"chevron.left").frame(width:20) }.help("Về bài tập")
                Text("Bản nhạc của tôi").font(.title2.bold())
                Text("\(items.count) bài").foregroundStyle(dim)
                Spacer()
                Button("Đóng") { s.showLibrary=false }.keyboardShortcut(.cancelAction)
            }
            HStack {
                HStack {
                    Image(systemName:"magnifyingglass").foregroundStyle(dim)
                    TextField("Tìm theo tên bài",text:$query).textFieldStyle(.plain)
                    if !query.isEmpty { Button { query="" } label:{ Image(systemName:"xmark.circle.fill") }.buttonStyle(.plain) }
                }.padding(10).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:9))
                Button { choose() } label: { Chip(icon:"plus",label:"Thêm ảnh hoặc PDF…",color:mint) }.buttonStyle(.plain)
            }
            ZStack {
                if visible.isEmpty {
                    VStack(spacing:12) {
                        Image(systemName:"music.note.list").font(.system(size:38)).foregroundStyle(mint)
                        Text(items.isEmpty ? "Thêm bản nhạc đầu tiên" : "Không tìm thấy bài").font(.title3.bold())
                        Text(items.isEmpty ? "Chọn nhiều tệp cùng lúc bằng ⌘ hoặc Shift.\nMỗi PDF nhiều trang được lưu thành một bài." : "Thử tên khác hoặc xóa từ khóa.")
                            .multilineTextAlignment(.center).foregroundStyle(dim)
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing:8) {
                            ForEach(visible) { item in
                                HStack {
                                    Button { selected=item } label: {
                                        HStack(spacing:12) {
                                            Image(systemName:item.format=="PDF" ? "doc.richtext" : "photo").foregroundStyle(mint).font(.title2).frame(width:35)
                                            VStack(alignment:.leading,spacing:4) {
                                                Text(item.title).font(.headline).lineLimit(1)
                                                Text("\(item.format)  ·  \(item.pages) trang").font(.callout).foregroundStyle(dim)
                                            }
                                            Spacer()
                                            Image(systemName:"chevron.right").foregroundStyle(mint)
                                        }.contentShape(Rectangle())
                                    }.buttonStyle(.plain)
                                    Divider().frame(height:24).padding(.horizontal,5)
                                    Button { removing=item } label:{ Image(systemName:"trash").foregroundStyle(dim) }
                                        .buttonStyle(.plain).help("Gỡ bản sao khỏi thư viện")
                                }.padding(.horizontal,15).frame(height:58).background(.white.opacity(0.055),in:RoundedRectangle(cornerRadius:10))
                            }
                        }
                    }
                }
            }.frame(maxWidth:.infinity).frame(height:355)
            HStack {
                if busy { ProgressView().controlSize(.small) }
                Text(busy ? "Đang thêm bản nhạc…" : notice.isEmpty ? "Chọn một bài để xem khuông nhạc hoặc tạo bài tập." : notice).foregroundStyle(mint).lineLimit(2)
                if !problems.isEmpty { Button("Chi tiết") { details=true } }
            }
            Text("PDF, PNG, JPG, HEIC  ·  Mây lưu bản sao trên Mac và bỏ qua tệp trùng nội dung.").font(.caption).foregroundStyle(dim)
        }
        .frame(width:615).padding(24).background(panel).foregroundStyle(.white).environment(\.colorScheme,.dark)
        .disabled(busy).interactiveDismissDisabled(busy)
        .onAppear { reload() }
        .sheet(item:$selected) { item in
            ScoreReader(item:item,store:store) { piece in
                selected=nil
                s.begin(piece)
            }
        }
        .alert("Gỡ “\(removing?.title ?? "")”?",isPresented:Binding(get:{removing != nil},set:{if !$0 { removing=nil }}),presenting:removing) { item in
            Button("Hủy",role:.cancel) {}
            Button("Gỡ bài",role:.destructive) {
                do { try store.trash(item); notice="Đã chuyển bản sao vào Thùng rác."; reload() }
                catch { notice=error.localizedDescription }
            }
        } message:{ _ in Text("Bản sao và nốt đã lưu sẽ vào Thùng rác. Tệp gốc vẫn còn.") }
        .alert("Tệp chưa thêm được",isPresented:$details) { Button("Đóng") {} }
            message:{ Text(problems.prefix(10).joined(separator:"\n")) }
    }
}

private struct PageView:NSViewRepresentable {
    let url:URL
    let view:PDFView
    func makeNSView(context:Context)->PDFView {
        view.backgroundColor = .windowBackgroundColor
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        if url.pathExtension=="pdf" { view.document=PDFDocument(url:url) }
        else if let image=NSImage(contentsOf:url),let page=PDFPage(image:image) {
            let document=PDFDocument()
            document.insert(page,at:0)
            view.document=document
        }
        view.autoScales=true
        return view
    }
    func updateNSView(_ nsView:PDFView,context:Context) {}
}

struct ScoreReader:View {
    let item:ScoreFile
    let store:ScoreLibrary
    let play:(Piece)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var viewer=PDFView()
    @State private var clef=ScoreClef.treble
    private let engine=PrintedMusic.executable
    @State private var detailed=PrintedMusic.executable != nil
    @State private var draft=""
    @State private var saved=""
    @State private var score:SheetScore?
    @State private var bpm=80
    @State private var savedBPM=80
    @State private var status=""
    @State private var failure=false
    @State private var working:Task<Void,Never>?
    @State private var replace=false
    @State private var discard=false
    @State private var reviewing=false
    @State private var playGraces=false
    @State private var savedGraces=false
    private var graceCount:Int { score?.graces?.reduce(0){$0+$1.keys.count} ?? 0 }
    private var missing:[String] { score?.missingBars ?? [] }
    private var review:[String] { score?.reviewBars ?? [] }
    private var reviewPanel:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:10) {
                Text("Đối chiếu với bản gốc").font(.headline)
                if !missing.isEmpty {
                    Text("Có thể thiếu bè").bold().foregroundStyle(peach)
                    Text(missing.joined(separator:", ")).textSelection(.enabled)
                }
                if !review.isEmpty {
                    Text("Đã xử lý lại nhịp, khuông hoặc khóa nhạc").bold()
                    Text(review.joined(separator:", ")).textSelection(.enabled)
                }
                if let groups=score?.graces,!groups.isEmpty {
                    Text("Nốt hoa mỹ theo bước").bold()
                    ForEach(Array(groups.enumerated()),id:\.offset) { _,group in
                        if let i=score?.steps.firstIndex(where:{abs($0.time-group.time)<0.00001}) {
                            Text("Bước \(i+1) · \(group.lane==1 ? "Trên":"Dưới") · \(group.keys.map{noteName($0)}.joined(separator:" "))")
                                .font(.callout)
                        }
                    }
                }
                Text("Số ô nhịp do Audiveris đánh dấu khi đọc, có thể khác số in trên trang.").font(.caption)
            }.frame(maxWidth:.infinity,alignment:.leading).padding()
        }.frame(width:295,height:240)
    }
    private var dirty:Bool { draft != saved || bpm != savedBPM || playGraces != savedGraces }
    private var count:Int { draft.split(whereSeparator:{$0.isWhitespace || $0=="|" || $0==","}).count }
    private func setStatus(_ message:String,_ error:Bool=false) {
        failure=error
        status=message
    }
    private func scan() {
        let url=store.source(item), key=clef
        let program=detailed ? engine : nil
        setStatus(program==nil ? "Đang đọc khuông nhạc…" : "Audiveris đang đọc \(item.pages) trang trên Mac. PDF nghi thiếu bè sẽ được đọc thêm một lượt.")
        let reader=Task.detached(priority:.userInitiated) {
            if let program { return try PrintedMusic.recognize(url,using:program) }
            return try QuickScore.scan(url,clef:key)
        }
        working=Task {
            defer { working=nil }
            do {
                let result=try await withTaskCancellationHandler(operation:{try await reader.value},onCancel:{reader.cancel()})
                try Task.checkCancellation()
                score=result; draft=result.text; playGraces=false
                if let count=result.missingBars?.count,count>0 {
                    setStatus("Có \(count) ô nhịp nghi thiếu bè. Mở Soát ô nhịp để xem danh sách.")
                } else {
                    setStatus("Đã đọc \(result.steps.count) bước. Đối chiếu nốt và dấu hóa trước khi lưu.")
                }
            } catch is CancellationError { setStatus("Đã dừng.") }
            catch { setStatus(error.localizedDescription,true) }
        }
    }
    private func save(_ begin:Bool) {
        do {
            var result=try SheetScore.edit(draft,bpm:bpm,original:score)
            result.playGraces=playGraces && !(result.graces ?? []).isEmpty
            let piece=try result.piece(item.title)
            try store.save(result,for:item)
            score=result; saved=draft; savedBPM=bpm
            playGraces=result.playGraces ?? false; savedGraces=playGraces
            setStatus("Đã lưu \(result.steps.count) bước trên Mac.")
            if begin { play(piece) }
        } catch { setStatus(error.localizedDescription,true) }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Button("Quay lại") { if dirty { discard=true } else { dismiss() } }.disabled(working != nil)
                Text(item.title).font(.title3.bold()).lineLimit(1)
                Spacer()
                Button { viewer.zoomOut(nil) } label:{ Image(systemName:"minus.magnifyingglass") }
                Button("Vừa trang") { viewer.autoScales=true }
                Button { viewer.zoomIn(nil) } label:{ Image(systemName:"plus.magnifyingglass") }
            }
            HStack(spacing:18) {
                PageView(url:store.source(item),view:viewer).frame(width:495,height:485).clipShape(RoundedRectangle(cornerRadius:10))
                VStack(alignment:.leading,spacing:11) {
                    HStack {
                        Text("Tạo bài tập").font(.title2.bold())
                        Spacer()
                        if !missing.isEmpty || !review.isEmpty || graceCount>0 {
                            Button { reviewing=true } label: {
                                Label("Soát ô nhịp",systemImage:"exclamationmark.triangle")
                            }.popover(isPresented:$reviewing) { reviewPanel }
                        }
                    }
                    if engine != nil {
                        Picker("Bộ đọc",selection:$detailed) {
                            Text("Audiveris").tag(true)
                            Text("Đọc nhanh").tag(false)
                        }.pickerStyle(.segmented).labelsHidden().disabled(working != nil)
                    }
                    if !detailed {
                        Picker("Khóa",selection:$clef) {
                            ForEach(ScoreClef.allCases,id:\.rawValue) { Text($0.label).tag($0) }
                        }.disabled(working != nil)
                    }
                    if let working {
                        HStack { ProgressView().controlSize(.small); Button("Dừng đọc") { working.cancel() } }
                    } else {
                        Button { if count>0 { replace=true } else { scan() } } label: {
                            Chip(icon:"viewfinder",label:detailed ? "Nhận dạng bản nhạc" : "Đọc nốt thử nghiệm",color:mint)
                        }.buttonStyle(.plain)
                    }
                    Text(detailed ? "Ưu tiên bản in thẳng và rõ. Kiểm tra nốt, dấu hóa và nhịp trước khi tập. Đoạn lặp chỉ đọc một lượt." : "Dùng bản in thẳng, rõ. Mây tìm nốt có đầu tô đen, mỗi bước một phách. Chưa đọc dấu hóa, dấu lặng hay trường độ.").font(.callout).foregroundStyle(dim).fixedSize(horizontal:false,vertical:true)
                    HStack {
                        Text("Nốt nhạc").font(.headline)
                        Spacer()
                        Text("\(count) bước").foregroundStyle(mint)
                    }
                    TextEditor(text:$draft).font(.system(size:15,design:.monospaced)).scrollContentBackground(.hidden)
                        .padding(8).frame(minHeight:90).background(.white.opacity(0.08),in:RoundedRectangle(cornerRadius:8)).disabled(working != nil)
                    Text("Gõ hoặc sửa nốt như C4 D4 E4 hoặc Đô4 Rê4 Mi4. Dùng C4+E4+G4 cho hợp âm, F#4 cho Fa thăng.").font(.caption).foregroundStyle(dim).fixedSize(horizontal:false,vertical:true)
                    HStack {
                        Stepper("\(bpm) BPM",value:$bpm,in:30...240,step:5)
                        if graceCount>0 {
                            Toggle("Hoa mỹ (\(graceCount))",isOn:$playGraces)
                                .disabled(working != nil || count != score?.steps.count)
                                .help("Thêm nốt hoa mỹ trước nốt chính khi tập và làm video. Xem từng cụm trong Soát ô nhịp.")
                        }
                    }
                    HStack {
                        Button("Lưu") { save(false) }
                        Spacer()
                        Button("Lưu và tập") { save(true) }.buttonStyle(.borderedProminent)
                    }.disabled(working != nil || count==0)
                }.frame(width:310,height:485)
            }
            Text(score != nil && count != score?.steps.count && !failure ? "Số bước đã thay đổi. Nếu lưu, Mây sẽ đặt mỗi bước một phách và bỏ nốt hoa mỹ." : status.isEmpty ? "Bạn có thể nhập nốt bằng tay hoặc thử đọc tự động rồi chỉnh lại." : status)
                .font(.callout).foregroundStyle(failure ? peach : mint).lineLimit(2).frame(height:32,alignment:.top)
        }.padding(22).background(panel).foregroundStyle(.white).environment(\.colorScheme,.dark)
        .interactiveDismissDisabled(dirty || working != nil)
        .onAppear {
            do {
                if let old=try store.saved(item) {
                    playGraces=old.playGraces ?? false; savedGraces=playGraces
                    score=old; draft=old.text; saved=draft; bpm=old.bpm; savedBPM=bpm
                    setStatus("Đã mở bản nốt đã lưu.")
                }
            } catch { setStatus(error.localizedDescription,true) }
        }
        .alert("Đọc lại và thay bản nháp?",isPresented:$replace) {
            Button("Hủy",role:.cancel) {}
            Button("Đọc lại") { scan() }
        } message:{ Text("Bản đã lưu chỉ thay đổi khi bạn bấm Lưu.") }
        .alert("Bỏ các thay đổi chưa lưu?",isPresented:$discard) {
            Button("Ở lại",role:.cancel) {}
            Button("Bỏ thay đổi",role:.destructive) { dismiss() }
        }
    }
}
