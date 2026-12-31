import SwiftUI

extension Color {
    init(_ hex: Int) {
        self.init(red: Double(hex >> 16)/255,green: Double(hex >> 8 & 255)/255,blue: Double(hex & 255)/255)
    }
}
let mint = Color(0x96eddc)
let peach = Color(0xffbd90)
let dim = Color(0xadb5ca)
let panel = Color(0x141826)

struct Dusk: View {
    var body: some View {
        Canvas { c, size in
            let w = size.width, h = size.height
            var seed: UInt64 = 88
            func rand() -> Double {
                seed = seed &* 6364136223846793005 &+ 1
                return Double(seed >> 32)/4294967296
            }
            let sky = Path(CGRect(origin:.zero,size:size))
            let sun = CGPoint(x:w*0.786,y:h*0.436)
            c.fill(sky,with:.linearGradient(Gradient(colors:[Color(0x151c38),Color(0x43517b),Color(0xc48796),Color(0x524e76)]),startPoint:.zero,endPoint:CGPoint(x:0,y:h)))
            c.fill(sky,with:.radialGradient(Gradient(colors:[Color(0xffc69e),Color(0xffafa1).opacity(0.52),.clear]),center:sun,startRadius:0,endRadius:w*0.32))
            for _ in 0..<230 {
                let x = rand()*w, y = rand()*h*0.52
                let r = rand()*1.6+0.35
                c.fill(Path(ellipseIn:CGRect(x:x,y:y,width:r,height:r)),with:.color(.white.opacity(rand()*0.7)))
            }
            let r = min(w*0.034,h*0.106)
            for i in [1.65,1.32,1.0] {
                let s = r*i
                c.fill(Path(ellipseIn:CGRect(x:sun.x-s,y:sun.y-s,width:2*s,height:2*s)),with:.color(Color(0xfff1cd).opacity(i == 1 ? 0.98 : 0.105)))
            }
            for _ in 0..<52 {
                let x = w*rand(), y = (0.33+0.28*rand())*h
                let length = w*rand()*0.14
                c.fill(Path(ellipseIn:CGRect(x:x,y:y,width:length,height:rand()*3.0)),with:.color(Color(0xffd6c3).opacity(0.04+0.17*rand())))
            }
            for i in 0..<5 {
                let t = Double(i)
                let x = w*(0.62+t*0.021), y = h*(0.32+sin(t*1.5)*0.034-t*0.013)
                let a = 4+rand()*5
                var p = Path()
                p.move(to:CGPoint(x:x-a,y:y-3))
                p.addQuadCurve(to:CGPoint(x:x,y:y),control:CGPoint(x:x-2,y:y-4))
                p.addQuadCurve(to:CGPoint(x:x+a,y:y-5),control:CGPoint(x:x+3,y:y-6))
                c.stroke(p,with:.color(Color(0x28273f).opacity(0.68)),lineWidth:1.15)
            }
            for layer in 0..<5 {
                let z = Double(layer)
                var forest = Path()
                var ridge = Path()
                ridge.move(to:CGPoint(x:0,y:h))
                var noise = 0.0
                for i in 0...Int(w/2)+1 {
                    let x = Double(i)*2, t = x/w
                    noise = noise*0.89 + (rand()-0.5)*3.5
                    let swell = 0.08*sin(9*t+2*z)+0.028*sin(22*t+4*z)+0.013*cos(60*t-z)
                    let y = h*(0.57+0.084*z+swell + 0.084*cos((t-0.75)*6)) + noise
                    ridge.addLine(to:CGPoint(x:x,y:y))
                    if layer >= 3 && rand() < 0.34 {
                        let a = (0.15+rand())*(layer == 3 ? 9 : 40)
                        for k in 0..<4 {
                            let b = Double(k)
                            forest.move(to:CGPoint(x:x,y:y-a+b*a*0.19))
                            forest.addLine(to:CGPoint(x:x+a*(0.10+b*0.03),y:y+a*(b*0.21-0.54)))
                            forest.addLine(to:CGPoint(x:x-a*(0.10+b*0.03),y:y+a*(b*0.21-0.54)))
                            forest.closeSubpath()
                        }

                    }
                }
                ridge.addLine(to:CGPoint(x:w,y:h))
                ridge.closeSubpath()
                ridge.addPath(forest)
                let top = [0x856782,0x555477,0x363b5e,0x232944,0x141a2e][layer]
                c.fill(ridge,with:.linearGradient(Gradient(colors:[Color(top),Color(top).opacity(0.82)]),startPoint:.zero,endPoint:CGPoint(x:0,y:h)))
            }
            c.fill(sky,with:.linearGradient(Gradient(colors:[Color(0x101529).opacity(0.82),.clear]),startPoint:.zero,endPoint:CGPoint(x:w*0.58,y:0)))
            c.fill(sky,with:.linearGradient(Gradient(colors:[.clear,Color(0x0e1322)]),startPoint:CGPoint(x:0,y:h*0.62),endPoint:CGPoint(x:0,y:h)))
        }.clipped()
    }
}

struct Keys {
    let notes: ClosedRange<Int>
    let width: CGFloat
    let whites: [Int]
    init(_ bounds: ClosedRange<Int>,_ width: CGFloat) {
        notes = bounds
        whites = notes.filter { !black($0) }
        self.width = width / Double(whites.count)
    }
    func x(_ n: Int) -> Double {
        (Double(whites.prefix(while: { $0 < n }).count)+(black(n) ? 0 : 0.5))*width
    }
    func rect(_ n: Int,_ height: Double) -> CGRect {
        let w = black(n) ? width*0.60 : width-1.25
        return CGRect(x:x(n)-w/2,y:0,width:w,height:black(n) ? height*0.61 : height)
    }
    func hit(_ location: CGPoint,_ height: Double) -> Int? {
        if let n = notes.first(where: { black($0) && rect($0,height).contains(location) }) { return n }
        return whites.first(where: { rect($0,height).contains(location) })
    }
}

struct Lights: View {
    @ObservedObject var s: Studio
    var span:ClosedRange<Int>? = nil
    var body: some View {
        TimelineView(.animation(minimumInterval:1/40,paused:s.traces.isEmpty || s.fixedTime != nil)) { _ in
            Canvas { c, size in
                let h = size.height, keys = Keys(span ?? ranges[s.range],size.width)
                let now = s.fixedTime ?? clock()
                for t in s.traces where keys.notes.contains(t.key) {
                    let age = now - (t.end ?? now)
                    if age > 4 { continue }
                    let x = keys.x(t.key), y = h*(1-age/4)
                    let len = min(h*1.1,max(9,((t.end ?? now)-t.start)*h/4))
                    let width = keys.width*(black(t.key) ? 0.36 : 0.54)
                    let tint = (t.side ?? (t.key<60 ? .left : .right)) == .left ? peach : mint
                    let rect = CGRect(x:x-width/2,y:y-len,width:width,height:len)
                    let bar = Path(roundedRect:rect,cornerRadius:width/2)
                    c.fill(bar,with:.linearGradient(Gradient(colors:[tint.opacity(0.3),tint]),startPoint:CGPoint(x:x,y:y-len),endPoint:CGPoint(x:x,y:y)))
                    c.stroke(bar,with:.color(.white.opacity(0.45)),lineWidth:1)
                    if t.end == nil {
                        c.fill(Path(ellipseIn:CGRect(x:x-48,y:h-48,width:96,height:96)),with:.radialGradient(Gradient(colors:[.white,tint.opacity(0.42),.clear]),center:CGPoint(x:x,y:h),startRadius:0,endRadius:48))
                    }
                }
            }.mask(LinearGradient(colors:[.clear,.white,.white,.white,.white],startPoint:.top,endPoint:.bottom))
        }.allowsHitTesting(false)
    }
}

#if os(macOS)
struct Keyboard: View {
    @ObservedObject var s: Studio
    @State private var held: Int?
    var body: some View {
        GeometryReader { g in
            let h = g.size.height, keys = Keys(ranges[s.range],g.size.width)
            Canvas { c,_ in
                for n in keys.whites + keys.notes.filter(black) {
                    let r = keys.rect(n,h), b = black(n), down = s.active.contains(n) || s.backingKeys.contains(n)
                    let tint = s.active.contains(n) && !s.carried.contains(n) && s.practice && !s.playing && !s.target.isEmpty && !s.target.contains(where:{ s.passage.piece.flexible ? $0%12 == n%12 : $0==n }) ? Color(0xff8389) : down && s.handForKey(n) == .left ? peach : mint
                    let hint = s.showHints && s.target.contains(n)
                    let path = Path(roundedRect:r,cornerRadius:3.5)
                    c.fill(path,with:.color(b ? Color.black : Color(0x9397a4)))
                    var top = r
                    top.size.height -= down ? 1 : 5
                    let colors = down ? [tint,tint.opacity(0.85)] : (b ? [Color(0x0b0d17),Color(0x2a2c39),Color(0x11121c)] : [Color(0xc6c9d1),Color(0xf8f7f4),Color(0xffffff)])
                    c.fill(Path(roundedRect:top,cornerRadius:3.5),with:.linearGradient(Gradient(colors:colors),startPoint:CGPoint(x:0,y:0),endPoint:CGPoint(x:0,y:r.height)))
                    if b { c.stroke(Path(roundedRect:top.insetBy(dx:1.5,dy:1),cornerRadius:2),with:.color(.white.opacity(0.14)),lineWidth:1) }
                    if hint {
                        let circle = Path(ellipseIn:CGRect(x:r.midX-5,y:r.height-27,width:10,height:10))
                        if let finger=s.current?.notes.first(where: { $0.key==n })?.finger {
                            c.fill(Path(ellipseIn:CGRect(x:r.midX-9,y:r.height-31,width:18,height:18)),with:.color(s.handForKey(n) == .left ? Color(0xffb486) : Color(0x53d6bb)))
                            c.draw(Text(String(finger)).font(.system(size:12,weight:.bold)).foregroundColor(panel),at:CGPoint(x:r.midX,y:r.height-22))
                        } else { c.fill(circle,with:.color(s.handForKey(n) == .left ? Color(0xed823f) : Color(0x24ac99))) }
                    }
                    if !hint && s.showKeys && (60..<76).contains(n) {
                        let letter = String(keymap[n-60]).uppercased()
                        c.draw(Text(letter).font(.system(size:11,weight:.semibold)).foregroundColor(b && !down ? dim : Color(0x545b72)),at:CGPoint(x:r.midX,y:r.height-22))
                    } else if n%12 == 0 && !hint {
                        c.draw(Text(noteName(n)).font(.system(size:10,weight:.medium)).foregroundColor(Color(0x565a6e)),at:CGPoint(x:r.midX,y:r.height-22))
                    }
                }
            }.contentShape(Rectangle()).gesture(DragGesture(minimumDistance:0).onChanged { v in
                let new = keys.hit(v.location,h)
                if new != held {
                    if let held { s.press(held,0) }
                    held = new
                    if let new { s.press(new,86) }
                }
            }.onEnded { _ in
                if let held { s.press(held,0) }
                held = nil
            })
        }.background(Color(0x111320))
    }
}

#endif
