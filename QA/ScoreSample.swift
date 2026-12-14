import Foundation
import CoreText
import CoreGraphics
// An original four-bar exercise used to check both PDF and raster input.
@main struct ScoreSample {
    static func main() {
        var page=CGRect(x:0,y:0,width:600,height:250)
        let ctx=CGContext(URL(fileURLWithPath:"Design/Buoc-nho.pdf") as CFURL,mediaBox:&page,nil)!
        ctx.beginPDFPage(nil)
        ctx.setFillColor(gray:1,alpha:1)
        ctx.fill(page)
        ctx.setFillColor(gray:0,alpha:1)
        func line(_ x1:Double,_ y1:Double,_ x2:Double,_ y2:Double,_ width:Double) {
            ctx.setLineWidth(width);ctx.move(to:CGPoint(x:x1,y:y1))
            ctx.addLine(to:CGPoint(x:x2,y:y2));ctx.strokePath()
        }
        func label(_ value:String,_ font:String,_ rect:CGRect) {
            let face=CTFontCreateWithName(font as CFString,50,nil)
            let string=NSAttributedString(string:value,attributes:[NSAttributedString.Key(kCTFontAttributeName as String):face])
            let text=CTLineCreateWithAttributedString(string)
            let box=CTLineGetBoundsWithOptions(text,.useGlyphPathBounds)
            ctx.saveGState()
            ctx.translateBy(x:rect.minX,y:rect.minY)
            ctx.scaleBy(x:rect.width/box.width,y:rect.height/box.height)
            ctx.textPosition=CGPoint(x:-box.minX,y:-box.minY)
            CTLineDraw(text,ctx);ctx.restoreGState()
        }
        label("Bước nhỏ","TimesNewRomanPS-BoldMT",CGRect(x:247,y:192,width:106,height:21))
        for y in stride(from:100.0,through:132.0,by:8) { line(35,y,565,y,0.8) }
        label("𝄞","AppleSymbols",CGRect(x:39,y:87,width:21,height:57))
        for y in [100,116] { label("4","TimesNewRomanPS-BoldMT",CGRect(x:66,y:y,width:11,height:16)) }
        for x in [202,322,442,560,564] { line(Double(x),100,Double(x),132,x==564 ? 2.6:0.9) }
        let degrees=[0,1,2,3,4,3,2,1,0,2,4,2,3,2,1,0]
        for (i,n) in degrees.enumerated() {
            let x=98+Double(i)*30, y=92+Double(n)*4
            if n==0 { line(x-8,y,x+8,y,1.1) }
            line(x+4.35,y+1,x+4.35,y+28,1.0)
            ctx.saveGState()
            ctx.translateBy(x:x,y:y);ctx.rotate(by:0.38)
            ctx.fillEllipse(in:CGRect(x:-5.4,y:-3.65,width:10.8,height:7.3))
            ctx.restoreGState()
        }
        ctx.endPDFPage();ctx.closePDF()
    }
}
