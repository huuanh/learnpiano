import SwiftUI
import UIKit

// UIKit tracks each finger separately, including glissandi and cancelled touches.
final class KeySurface:UIView {
    var change:((Int,Int)->Void)?
    var playable=false
    var span=48...72
    private var held=[ObjectIdentifier:Int]()
    override init(frame:CGRect) {
        super.init(frame:frame)
        isMultipleTouchEnabled=true
        backgroundColor = .clear
    }
    required init?(coder:NSCoder) { fatalError() }
    private func update(_ touches:Set<UITouch>, ending:Bool=false) {
        let keys=Keys(span,bounds.width)
        let before=Set(held.values)
        var velocities=[Int:Int]()
        for touch in touches {
            let id=ObjectIdentifier(touch)
            let p=touch.location(in:self)
            if !playable || ending || !bounds.contains(p) { held.removeValue(forKey:id); continue }
            let key=keys.hit(p,bounds.height) ?? keys.whites[min(keys.whites.count-1,Int(p.x/keys.width))]
            held[id]=key
            let depth=p.y/keys.rect(key,bounds.height).height
            velocities[key]=Int(48+min(1,depth)*65)
        }
        let after=Set(held.values)
        for n in before.subtracting(after) { change?(n,0) }
        for n in after.subtracting(before) { change?(n,velocities[n] ?? 80) }
    }
    override func touchesBegan(_ t:Set<UITouch>,with event:UIEvent?){ update(t) }
    override func touchesMoved(_ t:Set<UITouch>,with event:UIEvent?){ update(t) }
    override func touchesCancelled(_ t:Set<UITouch>,with event:UIEvent?){ update(t,ending:true) }
    override func touchesEnded(_ t:Set<UITouch>,with event:UIEvent?){ update(t,ending:true) }
    override func didMoveToWindow() {
        if window==nil { for n in Set(held.values){change?(n,0)};held.removeAll() }
    }
}

struct Multitouch:UIViewRepresentable {
    let span:ClosedRange<Int>
    let playable:Bool
    let change:(Int,Int)->Void
    func makeUIView(context:Context)->KeySurface { KeySurface() }
    func updateUIView(_ v:KeySurface,context:Context){
        v.change=change;v.span=span;v.playable=playable
    }
}

struct MobileKeyboard:View {
    @ObservedObject var s:Studio
    let span:ClosedRange<Int>
    var body:some View {
        Canvas { c,size in
            let keys=Keys(span,size.width)
            let ordered=keys.whites+span.filter(black)
            let width=keys.width
            for n in ordered {
                let rect=keys.rect(n,size.height)
                let dark=black(n)
                let active=s.active.contains(n) || s.backingKeys.contains(n)
                let hint=s.practice ? s.current?.notes.first(where:{$0.key==n}) : nil
                let hue=(hint?.hand ?? s.handForKey(n)) == .left ? peach : mint
                let down=s.active.contains(n) && !s.carried.contains(n) && s.practice && !s.playing && hint==nil ? Color(0xff7789):hue
                let shape=Path(roundedRect:rect,cornerRadius:min(width/6,6))
                if dark { c.fill(shape.offsetBy(dx:0,dy:4),with:.color(.black.opacity(0.32))) }
                let fill:[Color]
                if active { fill=[down,down.opacity(0.62)] }
                else if dark { fill=[Color(0x070a12),Color(0x282c38),Color(0x0c101b)] }
                else { fill=[Color(0xc5c8d3),Color(0xfafafd),Color(0xe1e3eb)] }
                c.fill(shape,with:.linearGradient(Gradient(colors:fill),startPoint:CGPoint(x:0,y:0),endPoint:CGPoint(x:0,y:rect.maxY)))
                c.fill(Path(roundedRect:CGRect(x:rect.minX+1,y:rect.maxY-6,width:max(1,rect.width-2),height:5),cornerRadius:2),with:.color(.black.opacity(0.16)))
                if let hint {
                    let d=min(30,rect.width-1)
                    let dot=CGRect(x:rect.midX-d/2,y:rect.maxY-10-d,width:d,height:d)
                    c.fill(Path(ellipseIn:dot),with:.color(hue))
                    c.draw(Text(hint.finger.map(String.init) ?? "•").font(.system(size:max(9,d*0.62),weight:.bold)).foregroundStyle(panel),at:CGPoint(x:dot.midX,y:dot.midY))
                } else if !dark && (width>31 || n%12==0) {
                    let label=s.doReMi ? syllables[n%12]+(n%12==0 ? String(n/12-1):"") : (n%12==0 ? noteName(n):names[n%12])
                    c.draw(Text(label).font(.system(size:min(14,width*0.37),weight:.semibold)).foregroundStyle(Color(0x414960)),at:CGPoint(x:rect.midX,y:rect.maxY-23))
                }
            }
        }
        .overlay {Multitouch(span:span,playable:!s.playing){ n,v in s.press(n,v) }}
        .background(Color(0x080a14)).clipShape(RoundedRectangle(cornerRadius:9))
        .overlay(alignment:.top){Rectangle().fill(peach.opacity(0.65)).frame(height:2)}
    }
}
