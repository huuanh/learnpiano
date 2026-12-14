import Foundation
import CoreGraphics
import ImageIO

// Lightweight transcription aid for straight, printed five-line staves.
// The user supplies the clef. Never infer note values, repeats or accidentals.
enum ScoreClef:Int,CaseIterable {
    case treble,bass,piano
    var label:String { ["Khóa Sol","Khóa Fa","Hai khuông piano"][rawValue] }
}
enum QuickScore {
    private struct Staff {
        let top:Double, space:Double
        let left:Int, right:Int
    }
    private struct Head {
        let x:Int, y:Int, key:Int
        let score:Double
    }
    static func scan(_ source:URL,clef:ScoreClef)throws->SheetScore {
        let pdf=source.pathExtension.lowercased()=="pdf" ? CGPDFDocument(source as CFURL) : nil
        let image=pdf==nil ? CGImageSourceCreateWithURL(source as CFURL,nil) : nil
        guard pdf != nil || image != nil else { throw ScoreIssue("Không mở được trang nhạc.") }
        let pages=pdf?.numberOfPages ?? 1
        var result=[SheetScore.Step]()
        for page in 1...max(pages,1) {
            try Task.checkCancellation()
            let rows=try autoreleasepool { ()throws->[SheetScore.Step] in
                let sheet=pdf?.page(at:page)
                let photo=image.flatMap{CGImageSourceCreateImageAtIndex($0,0,nil)}
                guard let rect=sheet?.getBoxRect(.cropBox) ?? photo.map({ CGRect(x:0,y:0,width:$0.width,height:$0.height) }),
                      rect.width>0 && rect.height>0 else { throw ScoreIssue("Trang nhạc không hợp lệ.") }
                let scale=min(2200/rect.width,3300/rect.height)
                let w=Int(rect.width*scale),h=Int(rect.height*scale)
                guard w>=160,h>=100,let canvas=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:CGImageAlphaInfo.none.rawValue),let pixels=canvas.data else { throw ScoreIssue("Ảnh quá nhỏ hoặc quá hẹp.") }
                let bounds=CGRect(x:0,y:0,width:w,height:h)
                canvas.setFillColor(gray:1,alpha:1); canvas.fill(bounds)
                if let sheet {
                    canvas.scaleBy(x:scale,y:scale)
                    canvas.concatenate(sheet.getDrawingTransform(.cropBox,rect:CGRect(origin:.zero,size:rect.size),rotate:0,preserveAspectRatio:true))
                    canvas.drawPDFPage(sheet)
                } else if let photo { canvas.draw(photo,in:bounds) }
                return try withExtendedLifetime(canvas) {
                    try read(pixels.assumingMemoryBound(to:UInt8.self),w,h,clef,page)
                }
            }
            for row in rows { result.append(.init(time:Double(result.count),tones:row.tones)) }
        }
        guard !result.isEmpty else { throw ScoreIssue("Chưa tìm thấy nốt đen. Thử ảnh thẳng, sáng và rõ cả năm dòng kẻ.") }
        return SheetScore(steps:result)
    }

    private static func read(_ p:UnsafePointer<UInt8>,_ w:Int,_ h:Int,_ clef:ScoreClef,_ page:Int)throws->[SheetScore.Step] {
        // Integral image makes each head template independent of scan resolution.
        let stride=w+1
        var sum=[Int32](repeating:0,count:stride*(h+1))
        var lines=[Int](),rows=[Int](repeating:0,count:h)
        for y in 0..<h {
            var ink:Int32=0
            for x in 0..<w {
                if p[y*w+x]<155 { ink+=1 }
                sum[(y+1)*stride+x+1]=sum[y*stride+x+1]+ink
            }
            rows[y]=Int(ink)
            if rows[y]>w/3 {
                if y>0 && rows[y-1]>w/3 {
                    if let last=lines.last,rows[y]>=rows[last] { lines[lines.count-1]=y }
                } else { lines.append(y) }
            }
        }
        var staffs=[Staff](),i=0
        while i+4<lines.count {
            let first=lines[i],span=Double(lines[i+4]-first)/4
            guard span>=5 && span<130 && (1...3).allSatisfy({ abs(Double(lines[i+$0]-first)-span*Double($0))<=max(2,span*0.17) }) else { i+=1;continue }
            let middle=lines[i+2]*w
            let left=(0..<w).first{p[middle+$0]<155} ?? 0
            let right=(0..<w).last{p[middle+$0]<155} ?? w-1
            staffs.append(Staff(top:Double(first),space:span,left:left,right:right))
            i+=5
        }
        guard !staffs.isEmpty else { throw ScoreIssue("Trang \(page) chưa rõ năm dòng kẻ. Dùng bản in thẳng hoặc nhập nốt bên dưới.") }
        if clef == .piano && !staffs.count.isMultiple(of:2) { throw ScoreIssue("Trang \(page) có số khuông lẻ. Kiểm tra khóa nhạc hoặc ảnh bị cắt.") }
        func fill(_ x:Int,_ y:Int,_ dx:Int,_ dy:Int)->Double {
            let l=max(0,x-dx), r=min(w,x+dx+1), t=max(0,y-dy), b=min(h,y+dy+1)
            guard r>l,b>t else { return 0 }
            let n=sum[b*stride+r]-sum[t*stride+r]-sum[b*stride+l]+sum[t*stride+l]
            return Double(n)/Double((r-l)*(b-t))
        }
        var steps=[SheetScore.Step](),previousHeads=[Head]()
        for (s,staff) in staffs.enumerated() {
            try Task.checkCancellation()
            let gap=staff.space
            let bass=clef == .bass || (clef == .piano && s%2==1)
            var heads=[Head]()
            let startX=staff.left+Int(gap*4.2)
            let near=Int(gap*0.33), off=Int(gap*0.74)
            for d in -4...12 {
                let y=Int((staff.top+gap*Double(8-d)/2).rounded())
                guard y>=off && y<h-off else { continue }
                let degree=(bass ? 18 : 30)+d
                let key=(degree/7+1)*12+[0,2,4,5,7,9,11][degree%7]
                for x in Swift.stride(from:startX,to:staff.right,by:max(1,Int(gap/9))) {
                    let center=fill(x,y,near,Int(gap*0.30))
                    if center<0.77 { continue }
                    let top=fill(x,y-off,near,Int(gap*0.14))
                    let bottom=fill(x,y+off,near,Int(gap*0.14))
                    let left=fill(x-off,y,Int(gap*0.09),Int(gap*0.3))
                    let right=fill(x+off,y,Int(gap*0.09),Int(gap*0.3))
                    let quality=center-0.34*(top+bottom)-0.23*(left+right)
                    guard quality>0.53 else { continue }
                    heads.append(Head(x:x,y:y,key:key,score:quality))
                }
            }
            var found=[Head]()
            for head in heads.sorted(by:{$0.score>$1.score}) {
                if !found.contains(where:{abs($0.x-head.x)<Int(gap*0.85) && abs($0.y-head.y)<Int(gap*0.8)}) {
                    found.append(head)
                }
            }
            if clef == .piano && s%2==0 { previousHeads=found;continue }
            let pair=clef == .piano ? previousHeads : []
            var x0 = -w
            for hit in (pair+found).sorted(by:{$0.x<$1.x}) {
                let tone=SheetScore.Tone(key:hit.key,length:0.88,lane:0)
                if hit.x-x0>Int(gap*0.85) {
                    steps.append(.init(time:Double(steps.count),tones:[tone]))
                    x0=hit.x
                } else if !steps[steps.count-1].tones.contains(where:{$0.key==hit.key}) {
                    steps[steps.count-1].tones.append(tone)
                }
            }
        }
        return steps
    }
}
