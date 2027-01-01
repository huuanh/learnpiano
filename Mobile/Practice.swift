import SwiftUI
import AVFoundation

struct MobilePreviewTransport:View {
    @ObservedObject var s:Studio
    @State private var tempoText=""
    @State private var invalidTempo=false
    @State private var dragging=false
    @FocusState private var editingTempo:Bool

    private func finishTempo() {
        if !tempoText.isEmpty {
            if let bpm=Int(tempoText),Studio.previewTempoRange.contains(bpm) { s.changePreviewBPM(bpm) }
            else { invalidTempo=true }
        }
        tempoText=""
    }
    var body:some View {
        let playing=s.playing || s.resumeAfterScrub
        HStack(spacing:5) {
            Button { s.togglePreview() } label:{
                Image(systemName:playing ? "pause.fill":"play.fill").frame(width:36,height:44)
            }.accessibilityLabel(playing ? "Tạm dừng":s.previewPaused ? "Phát tiếp":"Nghe thử")
            Slider(value:Binding(get:{Double(min(s.step,s.passage.last))},set:{s.seekPreview(Int($0.rounded()))}),
                   in:Double(s.passage.first)...Double(max(s.passage.first+1,s.passage.last)),step:1,
                   onEditingChanged:{ editing in
                       dragging=editing
                       s.editPreviewSlider(editing)
                   })
                .disabled(s.passage.first==s.passage.last).accessibilityLabel("Vị trí nghe thử")
            TextField("Tempo",text:$tempoText,prompt:Text(String(s.previewBPM)).foregroundStyle(.primary))
                .keyboardType(.numbersAndPunctuation).submitLabel(.done).focused($editingTempo)
                .textFieldStyle(.roundedBorder).multilineTextAlignment(.center).monospacedDigit()
                .frame(width:48).accessibilityLabel("Nhập tempo nghe thử")
                .onSubmit { editingTempo=false }
                .onChange(of:editingTempo) { _,focused in if !focused { finishTempo() } }
            Text("BPM").font(.caption).fixedSize()
        }
        .onDisappear { if dragging { dragging=false; s.editPreviewSlider(false) } }
        .alert("Nhập tempo từ 20 đến 300 BPM",isPresented:$invalidTempo){Button("Đóng",role:.cancel){}}
    }
}

struct PracticePanel:View {
    @ObservedObject var s:Studio
    let compact:Bool
    let roomy:Bool
    @State private var tip=false
    var p:Passage {s.passage}
    private var controls:some View {
        HStack(spacing:12) {
            Button {s.stop()} label:{
                Image(systemName:"stop.fill").frame(width:41,height:41)
            }.accessibilityLabel("Dừng nghe thử").disabled(!s.listening)
            Menu {
                ForEach(0..<3){i in
                    Button(["Hai tay","Tay trái","Tay phải"][i]){s.chooseHand(i)}
                        .disabled(!p.canFilter(i))
                }
            } label:{Text(["Hai tay","Tay trái","Tay phải"][p.hand]+(s.duet ? " + đệm":"")).glass()}.disabled(s.playing)
            Menu {
                ForEach([50,65,75,85,100,125],id:\.self){ n in Button("\(n)%"){s.changeSpeed(n)} }
            } label:{Text("\(s.speedPercent)%"+(s.faster ? " ↑":"")).frame(height:42)}.disabled(s.playing)
            Button{s.toggleLoop()}label:{
                Image(systemName:"repeat").frame(width:35,height:40).foregroundStyle(p.loop ? mint:dim)
            }.accessibilityLabel("Lặp đoạn")
            Spacer(minLength:0)
            Menu {
                Button(s.showStaff ? "Hiện thẻ nốt":"Hiện hai khuông"){s.showStaff.toggle()}
                CoachControls(s:s)
                Button("Hướng dẫn tập"){tip=true}
                SectionMenu(s:s)
                Button("Đặt đầu đoạn A"){s.passage.markStart(at:s.step);s.jump(s.step)}.disabled(s.current==nil)
                Button("Đặt cuối đoạn B"){s.passage.markEnd(at:s.step);s.jump(p.first)}.disabled(s.current==nil)
                Button("Khôi phục cả bài"){s.passage.selectSection(nil);s.jump(0)}
                Button("Tay và ngón"){
                    s.stop()
                    if s.current==nil { s.jump(p.last) }
                    s.showFingers=true
                }.disabled(!p.piece.automatic)
                Button("Xuất video hướng dẫn"){s.stop();s.showVideo=true}
                Button("Chơi tự do"){s.stop();s.practice=false}
            }label:{Image(systemName:"ellipsis.circle").font(.title2).frame(width:40,height:40)}.disabled(s.playing)
        }.font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.65)
    }
    private var status:String {
        guard let beat=s.current else {return "Hoàn thành • \(p.last-p.first+1-s.wrong.count)/\(p.last-p.first+1) bước đúng"}
        if s.matched{return "Đúng rồi! Chơi tiếp hoặc nhả tay."}
        if !s.playing && !s.practiceKeys.isSubset(of:Set(beat.keys)) && !p.piece.flexible{return "Nhả phím màu đỏ"}
        return beat.ordered.map { note in
            (s.doReMi ? syllables[note.key%12]+String(note.key/12-1) : noteName(note.key)) +
            (note.finger.map{" · \($0)"} ?? "")
        }.joined(separator:"    ")
    }
    private var position:some View {
        HStack(spacing:4) {
            Text("\(min(s.step,p.last)-p.first+1)/\(p.last-p.first+1)").monospacedDigit().font(.caption).foregroundStyle(dim)
            Button {s.seekPreview(s.step-1)}label:{Image(systemName:"chevron.left").frame(width:32,height:40)}.disabled(s.step<=p.first)
            MobilePreviewTransport(s:s)
            Button {s.seekPreview(s.step+1)}label:{Image(systemName:"chevron.right").frame(width:32,height:40)}.disabled(s.step>=p.last)
            Button {s.seekPreview(p.first)}label:{Image(systemName:"arrow.counterclockwise").frame(width:38,height:40)}
        }
    }
    private var roadmap:some View {
        GeometryReader { g in
            let count=max(3,min(8,Int(g.size.width/91)))
            HStack(spacing:7) {
                ForEach(0..<count,id:\.self){offset in
                    let i=s.step+offset
                    if i<=p.last {
                        let beat=p.beats[i]
                        Button {s.jump(i)} label:{
                            VStack(alignment:.leading,spacing:5){
                                Text(i==s.step ? "Đang tập":"\(i+1)").font(.caption2.bold()).foregroundStyle(i==s.step ? mint:dim)
                                ForEach([PianoHand.right,.left],id:\.self){hand in
                                    let group=beat.ordered.filter{$0.hand==hand}
                                    Text(group.isEmpty ? "–":group.map{ s.doReMi ? syllables[$0.key%12]:noteName($0.key)}.joined(separator:" "))
                                        .foregroundStyle(group.isEmpty ? Color.white.opacity(0.25):hand == .left ? peach:mint)
                                        .font(.system(.callout,design:.rounded,weight:.semibold))
                                        .lineLimit(1).minimumScaleFactor(0.5)
                                }
                            }.padding(.horizontal,9).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
                            .background(i==s.step ? mint.opacity(0.15):Color.white.opacity(0.07),in:RoundedRectangle(cornerRadius:13))
                            .overlay{if i==s.step {RoundedRectangle(cornerRadius:13).stroke(mint.opacity(0.65))}}
                        }.disabled(s.playing)
                    }
                }
            }
        }.frame(height:84)
    }
    private var heading:some View {
        HStack(spacing:6) {
            Button{s.stop();s.practice=false}label:{Image(systemName:"xmark").frame(width:26,height:36)}
                .accessibilityLabel("Chơi tự do")
            Text(p.piece.title).font(.headline).minimumScaleFactor(0.75)
            if let cue=p.chordCue(at:s.step) {
                Text(cue).font(.subheadline.bold()).foregroundStyle(peach).minimumScaleFactor(0.65)
            }
            Spacer(minLength:0)
            Button(s.showStaff ? "Thẻ nốt":"Khuông"){s.showStaff.toggle()}
                .frame(minWidth:56,minHeight:36).background(.white.opacity(0.10),in:Capsule())
            Button {s.showScorePage=true} label:{
                Label("Toàn bản",systemImage:"book").frame(minHeight:36).padding(.horizontal,8)
                    .background(mint.opacity(0.14),in:Capsule())
            }.foregroundStyle(mint)
        }.font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.8)
    }
    var body:some View {
        Group {
            if compact {
                HStack(spacing:14){
                    VStack(spacing:0){
                        heading
                        if s.showStaff {GrandStaff(s:s)}
                        else if s.current != nil {roadmap}
                        else {Text(status).bold().lineLimit(1).minimumScaleFactor(0.5)}
                    }
                    VStack(spacing:0){controls;position}.frame(maxWidth:320)
                }
            } else {
                VStack(alignment:.leading,spacing:roomy ? 6:3){
                    heading
                    if roomy {
                        Text(p.piece.tip).font(.footnote).foregroundStyle(dim).lineLimit(roomy ? 3:2)
                        .fixedSize(horizontal:false,vertical:true).onTapGesture{tip=true}
                    }
                    Spacer(minLength:0)
                    Text(status).font(.system(size:roomy ? 30:22,weight:.bold,design:.rounded)).minimumScaleFactor(0.6).lineLimit(2)
                    if roomy || !s.showStaff,let b=s.current {Text(b.guidance).foregroundStyle(mint).font(.subheadline.weight(.semibold))}
                    Spacer(minLength:0)
                    if s.showStaff {GrandStaff(s:s).frame(minHeight:84,idealHeight:roomy ? 170:125,maxHeight:225).layoutPriority(1)}
                    else if s.current != nil {roadmap}
                    if !s.playing {
                        Button {s.stop();s.showReport=true} label:{
                            HStack {
                                Text(s.report.steps==0 ? "Điểm từng tay":s.report.total.summary)
                                Image(systemName:"chart.bar.fill")
                            }.font(.subheadline.bold()).foregroundStyle(mint)
                        }
                    }
                    position
                    controls
                }.padding(14).background(Color(0x0c1327).opacity(0.76),in:RoundedRectangle(cornerRadius:22))
            }
        }.frame(maxHeight:.infinity)
        .fullScreenCover(isPresented:$s.showScorePage){ScorePage(s:s)}
        .sheet(isPresented:$s.showReport,onDismiss:{s.stop()}){PracticeReport(s:s)}
        .sheet(isPresented:$s.showFingers){FingerSheet(s:s)}
        .alert(p.piece.title,isPresented:$tip){Button("Đóng",role:.cancel){}} message:{Text(p.piece.tip)}
    }
}

struct FingerSheet:View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var s:Studio
    var body:some View {
        NavigationStack {
            List {
                Section("Bước \(s.step+1)") {
                    ForEach(s.current?.ordered ?? [],id:\.id){ note in
                        VStack(alignment:.leading){
                            Text(noteName(note.key)).bold()
                            Picker("Tay",selection:Binding(get:{note.hand},set:{hand in edit(note){ $0.hand=hand }})){
                                Text("Trái").tag(PianoHand.left)
                                Text("Phải").tag(PianoHand.right)
                            }.pickerStyle(.segmented)
                            Picker("Ngón",selection:Binding(get:{note.finger ?? 0},set:{finger in edit(note){$0.finger=finger}})){
                                Text("Ẩn").tag(0)
                                ForEach(1...5,id:\.self){Text("\($0)").tag($0)}
                            }.pickerStyle(.segmented)
                            Button("Gợi ý tự động"){edit(note){$0=NoteEdit()}}.font(.caption)
                        }.buttonStyle(.borderless)
                    }
                }
                HStack {
                    Button("Trước"){s.jump(s.step-1)}.disabled(s.step<=s.passage.first)
                    Spacer()
                    Button("Tiếp"){s.jump(s.step+1)}.disabled(s.step>=s.passage.last)
                }.buttonStyle(.borderless)
            }.navigationTitle("Tay và ngón").toolbar{Button("Xong"){dismiss()}}
        }
    }
    func edit(_ note:Strike,_ block:(inout NoteEdit)->Void){
        var piece=s.passage.piece
        var marks=piece.markings
        var edit=marks.edits[note.id] ?? NoteEdit()
        block(&edit)
        marks.edits[note.id]=edit==NoteEdit() ? nil:edit
        piece.arrange(marks);piece.saveEdits();s.applyFingers(piece)
    }
}

struct MovieSheet:View {
    @ObservedObject var s:Studio
    @Environment(\.dismiss) var dismiss
    @State private var vertical=true
    @State private var progress=0.0
    @State private var result:URL?
    @State private var message=""
    @State private var work:Task<Void,Never>?
    var body:some View {
        NavigationStack {
            Form {
                Text(s.passage.piece.title).font(.headline)
                Text("Video sử dụng tay đã chọn, đoạn A–B và tốc độ hiện tại.").font(.footnote).foregroundStyle(dim)
                Picker("Khung hình",selection:$vertical) {
                    Text("Dọc 9:16").tag(true)
                    Text("Ngang 16:9").tag(false)
                }.pickerStyle(.segmented).disabled(work != nil).onChange(of:vertical){_,_ in result=nil}
                if work != nil {
                    ProgressView(value:progress)
                    Text("Giữ ứng dụng mở trong lúc xuất video.").font(.footnote)
                    Button("Hủy xuất"){work?.cancel()}
                } else if let result {
                    ShareLink(item:result){Label("Chia sẻ video",systemImage:"square.and.arrow.up")}
                } else {
                    Button("Xuất MP4 có tiếng đàn"){render()}
                    if !message.isEmpty { Text(message) }
                }
            }.navigationTitle("Video hướng dẫn").toolbar{Button("Đóng"){work?.cancel();dismiss()}}
        }.onDisappear{work?.cancel()}
    }
    private func render(){
        message="";progress=0
        work=Task { @MainActor in
            defer {work=nil}
            do {
                var plan=MoviePlan(s.passage,s.passage.piece.title,s.passage.piece.tip,vertical,s.doReMi)
                plan.sound=0;plan.color=s.color;plan.space=s.space;plan.curve=s.videoCurve
                let exporter=MovieExport(plan,background:try MovieCanvas.sky(plan))
                let url=URL.temporaryDirectory.appending(path:"May-Piano-\(UUID().uuidString).mp4")
                try await exporter.run(to:url){ value in Task { @MainActor in progress=value } }
                result=url
            } catch {if !Task.isCancelled{message=error.localizedDescription}}
        }
    }
}
