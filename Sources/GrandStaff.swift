import SwiftUI

private typealias Mark = Notation.Mark
private typealias Bar = Notation.Bar

private func position(_ key:Int,_ hand:PianoHand,_ sharps:Bool)->Int {
    let steps=sharps ? [0,0,1,1,2,3,3,4,4,5,5,6]:[0,0,1,2,2,3,3,4,5,5,6,6]
    let degree=7*(key/12-1)+steps[key%12]
    return (hand == .right ? 38:26)-degree
}

private struct MeasureLayout {
    let bar:Bar
    let left:CGFloat
    let right:CGFloat
    let points:[Int:CGFloat]
    init(_ bar:Bar,_ left:CGFloat,_ width:CGFloat) {
        self.bar=bar; self.left=left; right=left+width
        // Compress long sustains slightly, leaving room for close attacks.
        var offsets=[Int:CGFloat](),cursor:CGFloat=0
        for (i,t) in bar.columns.enumerated() {
            offsets[t]=cursor
            let next=i+1<bar.columns.count ? bar.columns[i+1]:bar.length
            cursor+=sqrt(CGFloat(max(6,next-t))/96)+0.45
        }
        let inset=min(22,width*0.25)
        let space=max(1,width-inset-6)
        points=offsets.mapValues{left+inset+space*$0/max(cursor,0.01)}
    }
    func x(_ tick:Int)->CGFloat {points[tick] ?? (left+right)/2}
}

private struct SystemLayout {
    let measures:[MeasureLayout]
    let u:CGFloat,top:CGFloat,bass:CGFloat
    let width:CGFloat,height:CGFloat
    let gutter:CGFloat
    let signature:Bool
    init(_ bars:ArraySlice<Bar>,_ size:CGSize,signature:Bool) {
        self.signature=signature
        width=size.width;height=size.height
        var upper = -3, lower=11, middleHigh=9, middleLow = -1
        for bar in bars {
            for mark in bar.marks {
                for k in mark.keys {
                    let pos=position(k,mark.hand,bar.sharps)
                    if mark.hand == .right {
                        upper=min(upper,pos-3)
                        middleHigh=max(middleHigh,pos+2)
                    } else {
                        middleLow=min(middleLow,pos-2)
                        lower=max(lower,pos+3)
                    }
                }
            }
        }
        let shift=max(17,middleHigh-middleLow+4)
        let total=CGFloat(shift+lower-upper)
        let nominal=bars.reduce(0.0){$0+$1.width}
        let space=max(1,min(6.2,size.height/total,size.width/(13.4+nominal/6.2)))
        u=space
        top=(size.height-total*space)/2-CGFloat(upper)*space
        bass=top+CGFloat(shift)*space
        gutter=signature ? max(44,space*13.4):max(30,space*8.2)
        var result=[MeasureLayout]()
        var x=gutter
        for bar in bars {
            let w=max(1,(size.width-gutter-5)*bar.width/max(1,nominal))
            result.append(MeasureLayout(bar,x,w)); x+=w
        }
        measures=result
    }
    func hit(_ x:CGFloat,notation:Notation)->Int? {
        guard let m=measures.first(where:{x >= $0.left && x <= $0.right}) else {return nil}
        return m.bar.steps.min{abs(m.x(notation.stepTick[$0])-x)<abs(m.x(notation.stepTick[$1])-x)}
    }
}

private struct Engraver {
    var c:GraphicsContext
    let layout:SystemLayout
    let score:Notation
    let step:Int
    let active:Set<Int>
    let hand:Int
    let paper:Bool
    var u:CGFloat { layout.u }
    var ink:Color {paper ? Color(0x1c2230):Color(0xf2f5ff)}
    var rule:Color {ink.opacity(paper ? 0.68:0.50)}
    func shade(_ hand:PianoHand)->Color {
        if paper {return hand == .right ? Color(0x007b73):Color(0xab471e)}
        return hand == .right ? mint:peach
    }
    func base(_ side:PianoHand)->CGFloat {side == .right ? layout.top:layout.bass}
    func height(_ k:Int,_ side:PianoHand,_ bar:Bar)->CGFloat {base(side)+u*CGFloat(position(k,side,bar.sharps))}
    func hue(_ m:Mark)->Color {
        if m.rest {return ink.opacity(0.84)}
        if hand != 0 && m.hand.rawValue != hand {
            return paper ? ink:shade(m.hand).opacity(0.62)
        }
        if m.step==step {return shade(m.hand)}
        if paper {return ink}
        return shade(m.hand).opacity((m.step ?? step)<step ? 0.6:1)
    }
    func line(_ x:CGFloat,_ y:CGFloat,_ b:CGFloat,_ v:CGFloat,_ color:Color,_ w:CGFloat=1) {
        var p=Path();p.move(to:CGPoint(x:x,y:y));p.addLine(to:CGPoint(x:b,y:v))
        c.stroke(p,with:.color(color),lineWidth:w)
    }
    func text(_ label:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:Color,bold:Bool=false) {
        let font=Font.system(size:size,weight:bold ? .bold:.regular,design:bold ? .serif:.default)
        c.draw(Text(label).font(font).foregroundStyle(color),at:CGPoint(x:x,y:y))
    }
    func dot(_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat,_ color:Color) {
        c.fill(Path(ellipseIn:CGRect(x:x-radius,y:y-radius,width:radius*2,height:radius*2)),with:.color(color))
    }
    func render() {
        guard let first=layout.measures.first else {return}
        let y=layout.top,b=layout.bass
        let edge=paper ? 1.5*u:3
        line(edge,y,edge,b+8*u,ink)
        if paper {
            let mid=(y+b+8*u)/2
            for sign:CGFloat in [-1,1] {
                let end=sign<0 ? y:b+8*u
                var path=Path()
                path.move(to:CGPoint(x:edge-0.15*u,y:end))
                path.addCurve(to:CGPoint(x:0,y:mid),control1:CGPoint(x:-1.75*u,y:end-sign*3*u),
                              control2:CGPoint(x:2.7*u,y:mid+sign*3*u))
                path.addCurve(to:CGPoint(x:edge-0.15*u,y:end),control1:CGPoint(x:1.2*u,y:mid+sign*3*u),
                              control2:CGPoint(x:-1.5*u,y:end-sign*3*u))
                c.fill(path,with:.color(ink))
            }
        }
        for hand in PianoHand.allCases {
            let origin=base(hand)
            for n in 0...4 {
                let yy=origin+CGFloat(2*n)*u
                line(edge,yy,layout.width-4,yy,rule,max(0.65,0.17*u))
            }
            let high=hand == .right
            text(high ? "𝄞":"𝄢",edge+3.42*u,origin+u*(high ? 4.55:4.12),u*10.6,ink)
            guard layout.signature else {continue}
            let meter=first.bar.meter
            text(String(meter.count),layout.gutter*0.83,origin+1.94*u,u*4.75,ink,bold:true)
            text(String(meter.unit),layout.gutter*0.83,origin+5.97*u,u*4.75,ink,bold:true)
        }
        for m in layout.measures {
            let bar=m.bar
            if score.stepBar.indices.contains(step),score.stepBar[step]==bar.index {
                let x=m.x(score.stepTick[step])
                let rect=CGRect(x:x-2.75*u,y:y-1.9*u,width:5.5*u,height:b-y+11.8*u)
                c.fill(Path(roundedRect:rect,cornerRadius:u),with:.color(shade(.right).opacity(0.14)))
                line(x-1.7*u,y-1.4*u,x+1.7*u,y-1.4*u,shade(.right),max(1,u*0.44))
            }
            let last=bar.index+1==score.bars.count
            line(m.right,y,m.right,b+8*u,ink,last ? 0.85*u:0.26*u)
            if last {line(m.right-1.25*u,y,m.right-1.25*u,b+8*u,ink,0.22*u)}
            if layout.height>95 {
                let pickup=score.bars[0].length<Int(score.bars[0].meter.length*96)
                let number=bar.index+(pickup ? 0:1)
                if number>0 { text(String(number),m.left+3,y-1.85*u,max(8,2.1*u),ink.opacity(0.70)) }
            }
            for hand in PianoHand.allCases {staff(m,hand)}
        }
    }
    func staff(_ m:MeasureLayout,_ hand:PianoHand) {
        let marks=m.bar.marks.filter{$0.hand==hand}
        var altered=[Int:String]()
        var batch=[Mark]()
        func finish() {
            if !batch.isEmpty {stems(batch,m);batch.removeAll(keepingCapacity:true)}
        }
        for mark in marks {
            if mark.rest {
                finish()
                rest(mark,m)
                continue
            }
            let x=m.x(mark.tick)
            var prior=100, displaced=false
            var usedSigns=[Int]()
            for k in mark.keys.sorted() {
                let pos=position(k,hand,m.bar.sharps),y=height(k,hand,m.bar)
                displaced = prior-pos<=1 && !displaced
                prior=pos
                let cx=x+(displaced ? 2.05*u:0)
                let color=mark.step==step && active.contains(k) && !paper ? Color.white:hue(mark)
                if pos<=(-2) || pos>=10 {
                    for k in stride(from:pos<0 ? -2:10,through:pos,by:pos<0 ? -2:2) {
                        let yy=base(hand)+CGFloat(k)*u
                        line(cx-1.9*u,yy,cx+1.9*u,yy,ink,0.23*u)
                    }
                }
                let sign=black(k) ? (m.bar.sharps || names[k%12].contains("♯") ? "♯":"♭") : "♮"
                if !mark.tieIn && (altered[pos] ?? "♮") != sign {
                    let col=usedSigns.firstIndex{abs(pos-$0)>4} ?? usedSigns.count
                    if col==usedSigns.count {usedSigns.append(pos)} else {usedSigns[col]=pos}
                    text(sign,x-u*(2.55+1.8*CGFloat(col)),y-u*0.33,3.95*u,color)
                    altered[pos]=sign
                }
                var marker=c
                marker.translateBy(x:cx,y:y)
                let hollow=mark.value.base>=192
                marker.rotate(by:.degrees(mark.value.base==384 ? 10:-19))
                let radius=(mark.value.base==384 ? 1.51:1.22)*u
                let head=Path(ellipseIn:CGRect(x:-radius,y:-0.95*u,width:radius*2,height:1.9*u))
                marker.fill(head,with:.color(color))
                if hollow {
                    let opening=Path(ellipseIn:CGRect(x:-radius*0.7,y:-0.49*u,width:radius*1.4,height:0.98*u))
                    marker.fill(opening,with:.color(paper ? Color(0xfffdf6):Color(0x171f34)))
                }
                for d in 0..<mark.value.dots {
                    dot(cx+(2.2+CGFloat(d)*1.3)*u,y-(pos%2==0 ? u:0),u*0.34,color)
                }
                if mark.tieOut {
                    let end=mark.end==m.bar.length ? m.right:m.x(mark.end)-1.1*u
                    tie(cx+u,end,y,color)
                }
                if mark.tieIn && mark.tick==0 {tie(m.left+1,cx-u,y,color)}
            }
            if mark.value.flags==0 || mark.voice != 0 {
                finish()
                if mark.value.base<384 {stems([mark],m)}
            } else {
                if let p=batch.last,p.end != mark.tick || p.tick/m.bar.meter.group != mark.tick/m.bar.meter.group ||
                    p.value.triplet != mark.value.triplet {finish()}
                batch.append(mark)
            }
        }
        finish()
    }
    func tie(_ a:CGFloat,_ b:CGFloat,_ y:CGFloat,_ tint:Color) {
        guard b>a else {return}
        var p=Path();p.move(to:CGPoint(x:a,y:y+u))
        p.addQuadCurve(to:CGPoint(x:b,y:y+u),control:CGPoint(x:(a+b)/2,y:y+u*3.1))
        c.stroke(p,with:.color(tint),lineWidth:0.3*u)
    }
    func rest(_ mark:Mark,_ m:MeasureLayout) {
        let x=mark.fullRest ? (m.left+m.right)/2:m.x(mark.tick)
        let y=base(mark.hand)+4*u
        let color=hue(mark)
        let v=mark.value
        if v.base>=192 {
            let top=v.base==384 ? y-2*u:y-u
            c.fill(Path(CGRect(x:x-1.45*u,y:top,width:2.9*u,height:u)),with:.color(color))
        } else if v.base==96 {
            func pt(_ a:CGFloat,_ b:CGFloat)->CGPoint {CGPoint(x:x+a*u,y:y+b*u)}
            var p=Path()
            p.move(to:pt(-0.9,-3.18))
            p.addLine(to:pt(1.05,-1.0))
            p.addQuadCurve(to:pt(0.15,0.45),control:pt(-0.17,-0.14))
            p.addLine(to:pt(1.1,1.69))
            p.addCurve(to:pt(0.2,3.13),control1:pt(-0.68,1.08),control2:pt(-0.83,1.98))
            p.addCurve(to:pt(0.39,1.11),control1:pt(-2,2.1),control2:pt(-1.62,0.38))
            p.addLine(to:pt(-1.04,-0.46))
            p.addQuadCurve(to:pt(-0.1,-1.9),control:pt(0.23,-1.45))
            p.closeSubpath()
            c.fill(p,with:.color(color))
        } else {
            let top=y-u*CGFloat(v.flags)
            line(x+u,top-0.5*u,x-0.7*u,top+CGFloat(v.flags*2+1)*u,color,0.36*u)
            for n in 0..<v.flags {
                let yy=top+CGFloat(n*2)*u,xx=x+u-CGFloat(n)*u*0.55
                dot(xx-1.8*u,yy,u*0.62,color)
                var p=Path();p.move(to:CGPoint(x:xx-1.7*u,y:yy+0.44*u))
                p.addQuadCurve(to:CGPoint(x:xx,y:yy-0.35*u),control:CGPoint(x:xx-u,y:yy+u))
                c.stroke(p,with:.color(color),lineWidth:u*0.34)
            }
        }
        for n in 0..<v.dots {dot(x+u*(2.35+CGFloat(n)*1.2),y-u,u*0.35,color)}
    }
    func stems(_ marks:[Mark],_ m:MeasureLayout) {
        guard let first=marks.first,let last=marks.last else {return}
        let keys=marks.flatMap(\.keys)
        let pos=keys.map{position($0,first.hand,m.bar.sharps)}
        let up=first.voice != 0 ? first.voice>0 : (pos.min()!+pos.max()!>=8)
        let sign:CGFloat=up ? 1:-1
        let baseY=base(first.hand)
        let beamY=baseY+u*CGFloat(up ? min(4,pos.min()!-6):max(4,pos.max()!+6))
        func stemX(_ a:Mark)->CGFloat {m.x(a.tick)+sign*1.08*u}
        for (i,v) in marks.enumerated() {
            let x=stemX(v)
            let y=height(up ? v.keys.min()!:v.keys.max()!,first.hand,m.bar)
            let color=hue(v)
            line(x,y,x,beamY,color,0.27*u)
            for f in 0..<v.value.flags {
                let yy=beamY+sign*CGFloat(f)*1.52*u
                if marks.count==1 {
                    var p=Path()
                    p.move(to:CGPoint(x:x,y:yy))
                    p.addCurve(to:CGPoint(x:x+1.45*u,y:yy+sign*4.5*u),
                        control1:CGPoint(x:x+0.18*u,y:yy+sign*1.9*u),
                        control2:CGPoint(x:x+3.1*u,y:yy+sign*1.4*u))
                    c.stroke(p,with:.color(color),lineWidth:0.66*u)
                } else if i+1<marks.count && marks[i+1].value.flags>f {
                    line(x,yy,stemX(marks[i+1]),yy,color,0.92*u)
                } else if i==0 || marks[i-1].value.flags<=f {
                    line(x,yy,x+(i==0 ? 2.1:-2.1)*u,yy,color,0.92*u)
                }
            }
        }
        if first.value.triplet {
            text("3",(stemX(first)+stemX(last))/2,beamY-2*sign*u,u*3,ink,bold:true)
        }
    }
}

private extension Notation {
    func lines(width:CGFloat)->[Range<Int>] {
        var result=[Range<Int>]()
        var start=0,used:CGFloat=0
        for bar in bars {
            if bar.index>start && (used+bar.width>width-70 || bar.meter != bars[start].meter) {
                result.append(start..<bar.index)
                start=bar.index
                used=0
            }
            used+=bar.width
        }
        if start<bars.count {result.append(start..<bars.count)}
        return result
    }
    func barIndex(_ step:Int)->Int {
        stepBar.indices.contains(step) ? stepBar[step]:max(0,bars.count-1)
    }
}

struct ResumeLessonButton:View {
    @ObservedObject var s:Studio
    var body:some View {
        if s.hasLesson {
            Button {s.resumeLesson()} label:{
                HStack {
                    Image(systemName:"play.circle.fill")
                    Text("Tập tiếp · "+s.passage.piece.title).lineLimit(1)
                    Spacer()
                    let index=s.current==nil ? s.passage.first:s.step
                    Text("Ô \(s.passage.notation.stepBar[index]+1) · \(s.speedPercent)%").monospacedDigit()
                }.font(.subheadline.bold()).foregroundStyle(mint)
                    .padding(9).background(mint.opacity(0.09),in:RoundedRectangle(cornerRadius:10))
            }.buttonStyle(.plain)
        }
    }
}

struct CoachControls:View {
    @ObservedObject var s:Studio
    var body:some View {
        Menu {
            ForEach(1...2,id:\.self) { hand in
                Button(hand==1 ? "Tôi chơi trái · Mây đệm phải":"Tôi chơi phải · Mây đệm trái") {
                    if s.passage.hand != hand { s.chooseHand(hand) }
                    s.setDuet(true)
                }.disabled(!s.passage.canFilter(1) || !s.passage.canFilter(2) || s.muted)
            }
            if s.hasIntro {Button("Nghe đệm lấy đà"){s.playIntro()}.disabled(s.backingLevel==0)}
            Button("Tắt đệm"){s.setDuet(false)}.disabled(!s.duet)
            if s.muted {Text("Bật tiếng đàn để dùng tự đệm.")}
            else if !s.passage.canFilter(1) || !s.passage.canFilter(2) {Text("Đoạn này chỉ có một tay.")}
        } label:{
            Label(s.duet ? (s.passage.hand==1 ? "Đang đệm phải":"Đang đệm trái"):"Tự đệm",systemImage:"pianokeys")
        }
        Menu {
            Picker("Âm lượng đệm",selection:Binding(get:{s.backingLevel},set:{s.setBackingLevel($0)})) {
                ForEach([0,15,25,40,50,60,75,90,100],id:\.self) { level in
                    Text(level==0 ? "Tắt tiếng đệm" : "\(level)%").tag(level)
                }
            }.pickerStyle(.inline)
        } label:{
            Label("Âm lượng đệm · \(s.backingLevel)%",systemImage:s.backingLevel==0 ? "speaker.slash":"speaker.wave.2")
        }
        #if os(macOS)
        Menu("Tốc độ tập · \(s.speedPercent)%") {
            ForEach([50,65,75,85,100,125],id:\.self) { percent in
                Button("\(percent)%") { s.changeSpeed(percent) }
            }
        }
        #endif
        Toggle(isOn:Binding(get:{s.faster},set:{s.setFaster($0)})) {
            Label(!s.faster && s.speedPercent>=100 ? "Tăng dần từ 65%":"Tăng 5% mỗi vòng đạt",systemImage:"speedometer")
        }
        let spots=s.spots
        if let top=spots.first {
            Button {s.drill(top.id)} label:{Label("Tập ô \(top.id+1) · \(top.mistakes.total) lỗi",systemImage:"repeat")}
        }
        Button {s.stop();s.showReport=true} label:{
            Label("Kết quả và ô hay sai",systemImage:"chart.bar.fill")
        }
    }
}

struct SectionMenu:View {
    @ObservedObject var s:Studio

    private func select(_ section:SongSection?) {
        s.passage.selectSection(section)
        s.jump(s.passage.first)
    }
    var body:some View {
        if !s.passage.piece.sections.isEmpty {
            Menu {
                Button("Cả bài"){select(nil)}
                ForEach(s.passage.piece.sections) { section in
                    Button("\(section.name) · ô \(section.id+1)"){select(section)}
                        .disabled(!s.passage.canSelect(section))
                }
            } label:{
                Label("Tập từng đoạn",systemImage:"list.number")
            }.disabled(s.playing)
        }
    }
}

// A mobile score shows the accompaniment too. Practice indices refer only to
// the selected hand, so map in both directions at the display boundary.
extension Studio {
    #if os(iOS)
    var displayNotation:Notation {passage.fullNotation}
    var displayStep:Int {current?.sourceStep ?? passage.full.count}
    func practiceIndex(for source:Int)->Int? {
        let bar=displayNotation.barIndex(source)
        return (passage.first...passage.last)
            .filter {displayNotation.barIndex(passage.beats[$0].sourceStep)==bar}
            .min {abs(passage.beats[$0].sourceStep-source)<abs(passage.beats[$1].sourceStep-source)}
    }
    #else
    var displayNotation:Notation {passage.notation}
    var displayStep:Int {step}
    func practiceIndex(for source:Int)->Int? {
        (passage.first...passage.last).contains(source) ? source:nil
    }
    #endif
}

struct GrandStaff:View {
    @ObservedObject var s:Studio
    var line:Range<Int>?
    var paper=false
    var body:some View {
        GeometryReader { g in
            let score=s.displayNotation
            let focus=score.barIndex(s.displayStep)
            let range=line ?? score.lines(width:g.size.width).first{$0.contains(focus)} ?? (focus..<(focus+1))
            let start=range.lowerBound
            let signature = !paper || start==0 || score.bars[start-1].meter != score.bars[start].meter
            let labels=s.passage.piece.chords
            let margin:CGFloat = labels.isEmpty || !paper ? 0:19
            let layout=SystemLayout(score.bars[range],CGSize(width:g.size.width,height:max(1,g.size.height-margin)),
                                    signature:signature)
            // Rasterize the entire paper row, including the space after the active bar.
            Canvas(opaque:paper) { c,size in
                if paper {
                    c.fill(Path(CGRect(origin:.zero,size:size)),with:.color(Color(0xfffdf6)))
                }
                if margin>0 {
                    for m in layout.measures where labels.indices.contains(m.bar.index) {
                        let label=Text(labels[m.bar.index]).font(.system(size:13,weight:.semibold))
                            .foregroundStyle(Color(0x1c2230))
                        c.draw(label,at:CGPoint(x:m.left+4,y:margin/2),anchor:.leading)
                    }
                    c.translateBy(x:0,y:margin)
                }
                Engraver(c:c,layout:layout,score:score,step:s.displayStep,active:s.practiceKeys,hand:s.passage.hand,paper:paper).render()
            }
            .contentShape(Rectangle())
            .onTapGesture { point in
                guard !s.playing || s.listening,let source=layout.hit(point.x,notation:score),
                      let step=s.practiceIndex(for:source) else {return}
                s.seekPreview(step)
            }
        }
        .accessibilityElement(children:.ignore)
        .accessibilityLabel("Hai khuông nhạc, bước \(s.step+1), \(s.current?.keys.map(noteName).joined(separator:", ") ?? "xong")")
    }
}

#if os(macOS)
struct PreviewPlayButton:View {
    @ObservedObject var s:Studio
    var body:some View {
        let playing = s.playing || s.resumeAfterScrub
        let title = playing ? "Tạm dừng" : s.previewPaused ? "Phát tiếp" : "Nghe thử"
        Button { s.togglePreview() } label: {
            Image(systemName:playing ? "pause.fill" : "play.fill")
                .frame(width:28,height:24).contentShape(Rectangle())
        }.accessibilityLabel(title).help("\(title) (phím cách)").disabled(!s.listening && s.muted && !s.external)
    }
}
struct PreviewStopButton:View {
    @ObservedObject var s:Studio
    var body:some View {
        Button { s.stop() } label: { Image(systemName:"stop.fill") }
            .accessibilityLabel("Dừng nghe thử").help("Dừng và trở về bước tập").disabled(!s.listening)
    }
}
struct PreviewSeekSlider:NSViewRepresentable {
    @ObservedObject var s:Studio

    final class Control:NSSlider {
        weak var studio:Studio?
        private var dragging=false

        @objc func seek() {
            studio?.seekPreview(Int(doubleValue.rounded()))
        }
        private func track(_ event:NSEvent) {
            guard let cell=cell as? NSSliderCell else { return }
            let x=convert(event.locationInWindow,from:nil).x
            let bar=cell.barRect(flipped:isFlipped)
            let radius=cell.knobRect(flipped:isFlipped).width/2
            var fraction=max(0,min(1,(x-bar.minX-radius)/max(1,bar.width-2*radius)))
            if userInterfaceLayoutDirection == .rightToLeft { fraction=1-fraction }
            let value=(minValue+fraction*(maxValue-minValue)).rounded()
            if doubleValue != value { doubleValue=value; seek() }
        }
        override func mouseDown(with event:NSEvent) {
            guard isEnabled else { return }
            dragging=true
            studio?.editPreviewSlider(true)
            track(event)
        }
        override func mouseDragged(with event:NSEvent) {
            if dragging { track(event) }
        }
        override func mouseUp(with event:NSEvent) {
            guard dragging else { return }
            track(event)
            finishDrag()
        }
        func finishDrag() {
            guard dragging else { return }
            dragging=false
            studio?.editPreviewSlider(false)
        }
    }
    func makeNSView(context:Context)->Control {
        let slider=Control()
        slider.studio=s
        slider.target=slider
        slider.action=#selector(Control.seek)
        slider.setAccessibilityLabel("Vị trí nghe và tập")
        slider.setContentHuggingPriority(.defaultLow,for:.horizontal)
        return slider
    }
    static func dismantleNSView(_ slider:Control,coordinator:()) {
        slider.finishDrag()
    }
    func updateNSView(_ slider:Control,context:Context) {
        slider.minValue=Double(s.passage.first)
        slider.maxValue=Double(max(s.passage.first+1,s.passage.last))
        slider.doubleValue=Double(min(s.step,s.passage.last))
        slider.isEnabled=s.passage.first<s.passage.last
    }
}

struct PreviewSpeed:View {
    @ObservedObject var s:Studio
    @State private var entry = ""
    @State private var invalidEntry = false
    @FocusState private var editing:Bool

    private func clearEntry() {
        entry = ""
        invalidEntry = false
    }
    private func setTempo(_ bpm:Int) {
        s.changePreviewBPM(bpm)
        clearEntry()
        editing = false
    }
    private func submitTempo() {
        let text = entry.trimmingCharacters(in:.whitespacesAndNewlines)
        if text.isEmpty { clearEntry(); editing = false; return }
        guard let bpm = Int(text), Studio.previewTempoRange.contains(bpm) else {
            invalidEntry = true
            return
        }
        setTempo(bpm)
    }
    var body:some View {
        let range = Studio.previewTempoRange
        let tempo = Binding(get: { s.previewBPM }, set: setTempo)
        VStack(alignment:.trailing, spacing:2) {
            HStack(spacing:5) {
                TextField("Tempo nghe thử", text:$entry,
                          prompt:Text("\(s.previewBPM)").foregroundColor(editing ? .secondary : .primary))
                    .textFieldStyle(.roundedBorder).frame(width:48).multilineTextAlignment(.trailing)
                    .monospacedDigit().focused($editing)
                    .accessibilityLabel("Nhập tempo nghe thử").accessibilityValue(entry.isEmpty ? "\(s.previewBPM)" : entry)
                    .help("Nhập từ \(range.lowerBound) đến \(range.upperBound) BPM rồi nhấn Enter.")
                    .onSubmit { submitTempo() }
                    .onExitCommand { clearEntry(); editing = false }
                    .onChange(of:entry) { invalidEntry = false }
                    .onChange(of:editing) { if !editing { clearEntry() } }
                Text("BPM").fixedSize()
                Stepper("Chỉnh từng BPM", value:tempo, in:range).labelsHidden()
            }
            if invalidEntry {
                Text("Nhập số nguyên từ \(range.lowerBound) đến \(range.upperBound) BPM.")
                    .font(.caption).foregroundStyle(.red)
            }
        }
    }
}
#endif

// The continuous view includes measures with no attacks, even with a hand filtered.
struct ScorePage:View {
    @ObservedObject var s:Studio
    @Environment(\.dismiss) private var dismiss
    @State private var scale=1.0
    var body:some View {
        VStack(spacing:0) {
            HStack(spacing:14) {
                Text(s.passage.piece.title).font(.headline).lineLimit(1)
                Spacer()
                #if os(macOS)
                PreviewStopButton(s:s)
                PreviewPlayButton(s:s)
                PreviewSeekSlider(s:s).frame(minWidth:180,maxWidth:360)
                PreviewSpeed(s:s)
                #else
                Button {s.stop()} label:{
                    Image(systemName:"stop.fill").frame(width:32,height:40)
                }.accessibilityLabel("Dừng nghe thử").disabled(!s.listening)
                #endif
                Button {scale=scale==1 ? 1.4:1} label:{
                    Image(systemName:scale==1 ? "plus.magnifyingglass":"minus.magnifyingglass").frame(width:32,height:40)
                }.accessibilityLabel("Đổi cỡ khuông")
                Button("Xong"){dismiss()}
            }.padding(.horizontal,18).padding(.vertical,7)
            #if os(iOS)
            MobilePreviewTransport(s:s).padding(.horizontal,18)
            #endif
            let score=s.displayNotation
            if score.estimated {
                Text("Nhịp và trường độ ước lượng · Kiểm tra với bản gốc")
                    .font(.caption).padding(.bottom,8)
            }
            GeometryReader { g in
                let width=max(250,g.size.width-36)
                let lines=score.lines(width:width/scale)
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing:14) {
                            ForEach(lines,id:\.self) { row in
                                let needed=score.bars[row].reduce(76.0){$0+$1.width}*scale
                                let h=184*scale + (s.passage.piece.chords.isEmpty ? 0:19)
                                if needed>width+6 {
                                    ScrollView(.horizontal) {
                                        GrandStaff(s:s,line:row,paper:true).frame(width:needed,height:h)
                                    }.id(row)
                                } else {
                                    GrandStaff(s:s,line:row,paper:true).frame(width:width,height:h).id(row)
                                }
                            }
                        }.padding(18)
                    }
                    .onChange(of:lines.first(where:{$0.contains(score.barIndex(s.displayStep))}),initial:true) { old,new in
                        guard let new,old != nil || new.lowerBound>0 else {return}
                        proxy.scrollTo(new,anchor:.center)
                    }
                }
            }
        }
        .foregroundStyle(Color(0x1c2230)).background(Color(0xfffdf6)).buttonStyle(.plain)
        .preferredColorScheme(.light)
        #if os(macOS)
        .frame(width:870,height:620)
        #endif
    }
}

struct PracticeReport:View {
    @ObservedObject var s:Studio
    private func results(_ title:String,_ data:PracticeTotals,_ color:Color)->some View {
        VStack(alignment:.leading,spacing:6) {
            Text(title).font(.headline).foregroundStyle(color)
            Text(data.summary).font(.title3.bold()).monospacedDigit()
            Text("Đúng \(data.hit)/\(data.expected) nốt   ·   Thừa \(data.extra)")
            if data.timed>0 {
                Text("Đúng nhịp \(data.onTime)/\(data.timed)   ·   Sớm \(data.early)   ·   Trễ \(data.late)")
            }
        }.font(.subheadline).frame(maxWidth:.infinity,alignment:.leading)
            .padding(14).background(color.opacity(0.08),in:RoundedRectangle(cornerRadius:14))
    }
    var body:some View {
        VStack(spacing:16) {
            HStack {
                Text("Kết quả luyện tập").font(.title2.bold())
                Spacer()
                Button("Đóng"){s.showReport=false}
            }
            ScrollView {
                VStack(alignment:.leading,spacing:12) {
                    Text("\(s.passage.piece.title)  ·  \(s.report.steps) bước")
                    if !s.practiceError.isEmpty {Text(s.practiceError).foregroundStyle(peach)}
                    let spots=s.spots
                    HStack {
                        Text("Ô hay sai · "+["Hai tay","Tay trái","Tay phải"][s.passage.hand]).font(.headline)
                        Spacer()
                        if !spots.isEmpty {Button("Xóa thống kê lỗi"){s.clearTrouble()}.font(.caption).foregroundStyle(dim)}
                    }
                    if spots.isEmpty {
                        Text("Ô có từ hai lần sai nốt hoặc lệch nhịp sẽ hiện ở đây.").foregroundStyle(dim)
                    } else {
                        ForEach(spots.prefix(5)) { spot in
                            Button {s.drill(spot.id)} label:{
                                HStack {
                                    Text("Ô \(spot.id+1)").bold()
                                    Text("\(spot.mistakes.pitch) sai nốt · \(spot.mistakes.timing) lệch nhịp").font(.caption)
                                    Spacer()
                                    Label("Tập lặp",systemImage:"repeat").font(.caption.bold())
                                }.padding(10).background(peach.opacity(0.1),in:RoundedRectangle(cornerRadius:10))
                            }.buttonStyle(.plain).foregroundStyle(peach)
                        }
                    }
                    Text("Tăng tốc khi chơi hết vòng đúng nốt ngay lần đầu và đạt ít nhất 90% nhịp. Mỗi vòng đạt tăng 5 điểm phần trăm, tối đa 100%.")
                    Text("Tự đệm theo tốc độ bạn chơi. Bạn có thể nối ngón giữa các bước. Khi chơi quá nhanh, Mây ưu tiên bass và hợp âm. Nếu có phần mở đầu, chọn Nghe đệm lấy đà trong Tự đệm.")
                    results("Tổng cộng",s.report.total,.white)
                    ForEach(PianoHand.allCases,id:\.self) { hand in
                        if let data=s.report.hands[hand] {
                            results(hand == .left ? "Tay trái":"Tay phải",data,hand == .left ? peach:mint)
                        }
                    }
                    Text("Điểm nốt tính theo lần thử đầu của mỗi bước, có trừ nốt thừa. Nốt thừa được tính cho tay có nốt gần nhất trong bản tập.")
                    Text("Bước đầu lấy mốc thời gian. Các bước tiếp theo so với khoảng cách từ bước trước theo tốc độ đã chọn, cho phép lệch 20% (60–180 ms). Dấu – nghĩa là chưa đủ dữ liệu.")
                    Text("Khuông khóa Sol cho tay phải, khóa Fa cho tay trái. Chạm vào nốt để bắt đầu lượt mới từ bước đó.")
                }.font(.subheadline)
            }
        }.padding(20).background(panel).foregroundStyle(.white)
        #if os(macOS)
        .frame(width:470,height:570)
        #endif
    }
}
