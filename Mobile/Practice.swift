import SwiftUI
import AVFoundation

struct PracticePanel:View {
    @ObservedObject var s:Studio
    let compact:Bool
    let roomy:Bool
    var export:()->Void
    @State private var fingers=false
    @State private var tip=false
    var p:Passage {s.passage}
    private var controls:some View {
        HStack(spacing:12) {
            Button {if s.playing{s.stop()}else{s.listen()}} label:{
                Image(systemName:s.playing ? "stop.fill":"play.fill").frame(width:41,height:41)
                    .foregroundStyle(panel).background(mint,in:Circle())
            }.accessibilityLabel(s.playing ? "Dừng":"Nghe đoạn")
            Menu {
                ForEach(0..<3){i in
                    Button(["Hai tay","Tay trái","Tay phải"][i]){s.passage.filter(i);s.jump(0)}
                        .disabled(i != 0 && !p.piece.notes.contains{$0.hand.rawValue==i})
                }
            } label:{Text(["Hai tay","Tay trái","Tay phải"][p.hand]).glass()}.disabled(s.playing)
            Menu {
                ForEach([50,65,75,85,100,125],id:\.self){ n in Button("\(n)%"){s.passage.speed=Double(n)/100} }
            } label:{Text("\(Int(p.speed*100))%").frame(height:42)}.disabled(s.playing)
            Button{s.passage.loop.toggle()}label:{
                Image(systemName:"repeat").frame(width:35,height:40).foregroundStyle(p.loop ? mint:dim)
            }.accessibilityLabel("Lặp đoạn")
            Spacer(minLength:0)
            Menu {
                Button("Hướng dẫn tập"){tip=true}
                Button("Đặt đầu đoạn A"){s.passage.first=s.step;s.jump(s.step)}.disabled(s.current==nil)
                Button("Đặt cuối đoạn B"){s.passage.last=s.step;s.jump(p.first)}.disabled(s.current==nil)
                Button("Khôi phục cả bài"){s.passage.first=0;s.passage.last=p.beats.count-1;s.jump(0)}
                Button("Tay và ngón"){fingers=true}.disabled(!p.piece.automatic)
                Button("Xuất video hướng dẫn"){export()}
                Button("Chơi tự do"){s.stop();s.practice=false}
            }label:{Image(systemName:"ellipsis.circle").font(.title2).frame(width:40,height:40)}.disabled(s.playing)
        }.font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.65)
    }
    private var status:String {
        guard let beat=s.current else {return "Hoàn thành • \(p.last-p.first+1-s.wrong.count)/\(p.last-p.first+1) bước đúng"}
        if s.matched{return "Đúng rồi! Nhả tay để tiếp tục"}
        if !s.playing && !s.active.isSubset(of:Set(beat.keys)) && !p.piece.flexible{return "Nhả phím màu đỏ"}
        return beat.ordered.map { note in
            (s.doReMi ? syllables[note.key%12]+String(note.key/12-1) : noteName(note.key)) +
            (note.finger.map{" · \($0)"} ?? "")
        }.joined(separator:"    ")
    }
    private var position:some View {
        HStack {
            Button {s.jump(s.step-1)}label:{Image(systemName:"chevron.left").frame(width:32,height:40)}.disabled(s.step<=p.first)
            Slider(value:Binding(get:{Double(min(s.step,p.last))},set:{s.jump(Int($0))}),
                   in:Double(p.first)...Double(max(p.first+1,p.last)),step:1).disabled(p.first==p.last)
            Button {s.jump(s.step+1)}label:{Image(systemName:"chevron.right").frame(width:32,height:40)}.disabled(s.step>=p.last)
            Button {s.jump(p.first)}label:{Image(systemName:"arrow.counterclockwise").frame(width:38,height:40)}
        }.disabled(s.playing)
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
        HStack{
            Button{s.stop();s.practice=false}label:{Image(systemName:"xmark").frame(width:28,height:36)}
                .accessibilityLabel("Chơi tự do")
            Text(p.piece.title).font(.headline).lineLimit(1)
            Spacer()
            Text("\(min(s.step+1,p.last+1))/\(p.last+1)").monospacedDigit().font(.caption)
        }
    }
    var body:some View {
        Group {
            if compact {
                HStack(spacing:28){
                    VStack(spacing:0){heading;Text(status).bold().lineLimit(1).minimumScaleFactor(0.5)}
                    VStack(spacing:0){controls;position}.frame(maxWidth:430)
                }
            } else {
                VStack(alignment:.leading,spacing:8){
                    heading
                    Text(p.piece.tip).font(.footnote).foregroundStyle(dim).lineLimit(roomy ? 3:2)
                        .fixedSize(horizontal:false,vertical:true).onTapGesture{tip=true}
                    Spacer(minLength:0)
                    Text(status).font(.system(size:roomy ? 30:22,weight:.bold,design:.rounded)).minimumScaleFactor(0.6).lineLimit(2)
                    if let b=s.current {Text(b.guidance).foregroundStyle(mint).font(.subheadline.weight(.semibold))}
                    Spacer(minLength:0)
                    if roomy && s.current != nil {roadmap}
                    position
                    controls
                }.padding(14).background(Color(0x0c1327).opacity(0.76),in:RoundedRectangle(cornerRadius:22))
            }
        }.frame(maxHeight:.infinity)
        .sheet(isPresented:$fingers){FingerSheet(s:s)}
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
