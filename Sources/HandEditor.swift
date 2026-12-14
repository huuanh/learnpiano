import SwiftUI

struct HandEditor:View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft:Piece
    @State private var groups:[Beat]
    @State private var index:Int
    @State private var undo:[Markings]=[]
    @State private var reset=false
    let commit:(Piece)->Void

    init(_ piece:Piece,time:Double,commit:@escaping (Piece)->Void) {
        self.commit=commit
        let beats=piece.beats(hand:0)
        _draft=State(initialValue:piece)
        _groups=State(initialValue:beats)
        _index=State(initialValue:beats.lastIndex{ $0.time<=time+0.0001 } ?? 0)
    }
    private var current:Beat { groups[index] }
    private var flagged:[Int] { groups.indices.filter { groups[$0].review } }

    private func set(_ settings:Markings,save:Bool=true) {
        if save { undo.append(draft.markings) }
        var copy=draft
        copy.arrange(settings)
        draft=copy
        groups=copy.beats(hand:0)
    }
    private func change(_ n:Strike,_ action:(inout NoteEdit)->Void) {
        var settings=draft.markings
        var edit=settings.edits[n.id] ?? NoteEdit()
        action(&edit)
        settings.edits[n.id]=edit == NoteEdit() ? nil : edit
        set(settings)
    }
    private func button(_ name:String,_ selected:Bool,_ color:Color,_ action:@escaping ()->Void)->some View {
        Button(action:action) {
            Text(name).font(.system(size:13,weight:.semibold)).padding(.horizontal,10).frame(height:31)
                .foregroundStyle(selected ? panel : .white)
                .background(selected ? color : .white.opacity(0.075),in:RoundedRectangle(cornerRadius:7))
        }.buttonStyle(.plain)
    }
    private func row(_ n:Strike)->some View {
        let edit=draft.markings.edits[n.id]
        let tint=n.hand == .left ? peach : mint
        return HStack(spacing:6) {
            Circle().fill(tint).frame(width:8,height:8)
            Text(noteName(n.key)).font(.system(size:17,weight:.bold,design:.rounded)).frame(width:55,alignment:.leading)
            ForEach(PianoHand.allCases,id:\.rawValue) { hand in
                button(hand.label,n.hand==hand,hand == .left ? peach : mint) {
                    change(n) { $0.hand=hand; $0.finger=nil }
                }
            }
            Spacer()
            ForEach(1...5,id:\.self) { f in
                button(String(f),n.finger==f,tint) { change(n) { $0.finger=f } }
                    .disabled(current.notes.contains { $0.id != n.id && $0.hand==n.hand && draft.markings.edits[$0.id]?.finger==f })
            }
            button("Ẩn",edit?.finger==0,dim) { change(n) { $0.finger=0 } }
            Button { change(n) { $0=NoteEdit() } } label: {
                Image(systemName:"arrow.counterclockwise").frame(width:27)
            }.help("Trả nốt này về gợi ý tự động").disabled(edit==nil).buttonStyle(.plain)
            Text(n.review ? "Xem lại" : edit != nil ? "Đã sửa" : "Gợi ý").foregroundStyle(n.review ? peach : dim).font(.caption).frame(width:65)
        }.padding(.horizontal,12).frame(height:45).background(tint.opacity(0.065),in:RoundedRectangle(cornerRadius:10))
    }
    var keyboard:some View {
        Canvas { c,size in
            let low=max(21,(current.keys.first ?? 48)-5)
            let high=min(108,(current.keys.last ?? 72)+5)
            let keys=Keys((black(low) ? low-1 : low)...(black(high) ? high+1 : high),size.width)
            for key in keys.whites+keys.notes.filter(black) {
                let hit=current.notes.first { $0.key==key }
                let r=keys.rect(key,size.height)
                let tint=hit?.hand == .left ? peach : mint
                let color=hit==nil ? (black(key) ? panel : Color(0xe1e7f1)) : tint
                c.fill(Path(roundedRect:r,cornerRadius:3),with:.color(color))
                if let hit {
                    let label=hit.finger.map(String.init) ?? "–"
                    c.draw(Text(label).font(.system(size:min(20,r.width*0.8),weight:.bold)).foregroundColor(panel),at:CGPoint(x:r.midX,y:r.maxY-17))
                } else if key%12==0 && r.width>20 {
                    c.draw(Text(noteName(key)).font(.caption2).foregroundColor(panel),at:CGPoint(x:r.midX,y:r.maxY-17))
                }
            }
        }.frame(height:94)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text("Tay và ngón").font(.title.bold())
                Spacer()
                if !flagged.isEmpty {
                    Button("Xem lại  ·  \(flagged.count) bước  →") {
                        index=flagged.first(where:{$0>index}) ?? flagged[0]
                    }.foregroundStyle(peach).buttonStyle(.plain)
                }
                Button("Hủy") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Áp dụng") { draft.saveEdits(); commit(draft); dismiss() }.buttonStyle(.borderedProminent)
            }
            Text("MIDI không ghi tay và ngón thực tế. Kiểm tra gợi ý trước khi xuất video.").foregroundStyle(dim)
            HStack {
                Text("Cả bài").foregroundStyle(dim)
                ForEach(0...2,id:\.self) { side in
                    button(["Tự động","Tay trái","Tay phải"][side],(draft.markings.solo?.rawValue ?? 0)==side,side==1 ? peach : mint) {
                        var change=draft.markings
                        change.solo=PianoHand(rawValue:side)
                        set(change)
                    }
                }
                Spacer()
                Button("Hoàn tác") { if let last=undo.popLast() { set(last,save:false) } }.disabled(undo.isEmpty)
                Button("Đặt lại") { reset=true }.disabled(draft.markings==Markings())
            }
            Divider()
            HStack {
                Button { index-=1 } label: { Image(systemName:"chevron.left") }.disabled(index==0)
                Text("Bước \(index+1) / \(groups.count)").monospacedDigit()
                Button { index+=1 } label: { Image(systemName:"chevron.right") }.disabled(index+1==groups.count)
                Slider(value:Binding(get:{Double(index)},set:{ index=min(groups.count-1,Int($0.rounded())) }),in:0...Double(max(1,groups.count-1)),step:1).disabled(groups.count==1)
                Text(String(format:"%.2f s",current.time)).monospacedDigit().foregroundStyle(dim)
            }
            keyboard
            ScrollView {
                VStack(spacing:5) { ForEach(current.ordered,id:\.id) { n in row(n) } }
            }.frame(height:196)
            Text(current.review ? "Xem lại cách chia tay hoặc thế bấm. Nếu khó xác định, chọn Ẩn cho nốt đó." : "Cam là tay trái, xanh là tay phải. Ngón 1 là ngón cái, ngón 5 là ngón út.").foregroundStyle(current.review ? peach : dim)
            Text("Sửa từng nốt được ưu tiên hơn lựa chọn cả bài. Thay đổi lưu trên Mac khi bấm Áp dụng.").font(.caption).foregroundStyle(dim)
        }.frame(width:648).padding(23).foregroundStyle(.white).background(panel).environment(\.colorScheme,.dark)
        .alert("Xóa các chỉnh sửa tay và ngón của bài này?",isPresented:$reset) {
            Button("Hủy",role:.cancel) {}
            Button("Đặt lại",role:.destructive) { set(Markings()) }
        }
    }
}
