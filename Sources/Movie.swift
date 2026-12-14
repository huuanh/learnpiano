import AVFoundation
import SwiftUI
import CoreText

struct MoviePlan {
    let clip:Clip
    let title:String
    let tip:String
    let vertical:Bool
    let doReMi:Bool
    let speed:Double
    var sound=3
    var numbers=true
    var bank:URL?
    var curve=Array(0...127)
    var color=0.0
    var space=9.0
    var width:Int { vertical ? 1080 : 1920 }
    var height:Int { vertical ? 1920 : 1080 }
    var count:Int { Int(ceil((clip.duration+1.25)*30)) }
    let lead=1.65
    init(_ passage:Passage,_ title:String,_ tip:String,_ vertical:Bool,_ doReMi:Bool) {
        self.title=title
        self.tip=tip
        self.vertical=vertical
        self.doReMi=doReMi
        self.speed=passage.speed
        self.clip=passage.clip(lead:lead)
    }
    func label(_ n:Int)->String { doReMi ? syllables[n%12]+String(n/12-1) : noteName(n) }
    func previewTime(_ fraction:Double)->Double {
        min(clip.duration,lead+0.08+fraction*max(0,clip.duration-lead-0.08))
    }
    func groupIndex(at time:Double)->Int {
        var lo=0,hi=clip.groups.count
        while lo<hi {
            let mid=(lo+hi)/2
            if clip.groups[mid].time<=time { lo=mid+1 } else { hi=mid }
        }
        return max(0,lo-1)
    }
}

private func ink(_ hex:Int,_ a:CGFloat=1)->CGColor {
    CGColor(srgbRed:CGFloat(hex>>16)/255,green:CGFloat(hex>>8&255)/255,blue:CGFloat(hex&255)/255,alpha:a)
}
private let sea=0x8df5da, sun=0xffbe91, snow=0xf8f8fa, navy=0x101626
final class MovieCanvas {
    let plan:MoviePlan, background:CGImage, keys:Keys
    let w:CGFloat,h:CGFloat,p:Bool
    let notes:[Strike]
    let maxLength:Double
    private var cache=[String:CTLine]()
    init(_ plan:MoviePlan,background:CGImage) {
        self.plan=plan; self.background=background
        w=CGFloat(plan.width); h=CGFloat(plan.height); p=plan.vertical
        let hits=plan.clip.groups.flatMap(\.notes)
        notes=hits
        maxLength=hits.map{$0.end-$0.start}.max() ?? 1
        let a=hits.map(\.key).min() ?? 60, b=hits.map(\.key).max() ?? 72
        var low=max(21,a-3), high=min(108,b+3)
        let span=plan.vertical ? 16 : 26
        while high-low<span {
            if low>21 { low-=1 }
            if high<108 { high+=1 }
        }
        if black(low) { low-=1 }
        if black(high) { high+=1 }
        keys=Keys(low...high,CGFloat(plan.width)-96)
    }
    @MainActor static func sky(_ plan:MoviePlan) throws -> CGImage {
        let r=ImageRenderer(content:Dusk().frame(width:CGFloat(plan.width),height:CGFloat(plan.height)))
        guard let bg=r.cgImage else { throw StudyError.movie("Không vẽ được nền video.") }
        return bg
    }
    private func text(_ c:CGContext,_ label:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:Int=snow,_ width:CGFloat=900,center:Bool=false,heavy:Bool=false) {
        let key="\(size)/\(color)/\(heavy)/\(label)"
        let line:CTLine
        if let known=cache[key] { line=known }
        else {
            let font=CTFontCreateWithName((heavy ? "HelveticaNeue-Bold" : "HelveticaNeue-Medium") as CFString,size,nil)
            let attrs:[NSAttributedString.Key:Any]=[.font:font,NSAttributedString.Key(kCTForegroundColorAttributeName as String):ink(color)]
            line=CTLineCreateWithAttributedString(NSAttributedString(string:label,attributes:attrs))
            if cache.count>600 { cache.removeAll(keepingCapacity:true) }
            cache[key]=line
        }
        let extent=CGFloat(CTLineGetTypographicBounds(line,nil,nil,nil))
        let scale=min(1,width/max(1,extent))
        c.saveGState()
        c.translateBy(x:x-(center ? extent*scale/2 : 0),y:y+size*0.34*scale)
        c.scaleBy(x:scale,y:-scale)
        c.textMatrix = .identity
        c.textPosition = .zero
        CTLineDraw(line,c)
        c.restoreGState()
    }
    private func box(_ c:CGContext,_ x:CGFloat,_ y:CGFloat,_ width:CGFloat,_ height:CGFloat,_ radius:CGFloat,_ color:Int,_ opacity:CGFloat=1) {
        c.setFillColor(ink(color,opacity))
        c.addPath(CGPath(roundedRect:CGRect(x:x,y:y,width:width,height:height),cornerWidth:radius,cornerHeight:radius,transform:nil))
        c.fillPath()
    }
    private func lowerBound(_ t:Double)->Int {
        var a=0,b=notes.count
        while a<b {
            let mid=(a+b)/2
            if notes[mid].start<t { a=mid+1 } else { b=mid }
        }
        return a
    }
    func paint(_ c:CGContext,at time:Double) {
        let groups=plan.clip.groups
        let i=plan.groupIndex(at:time), beat=groups[i]
        let pad:CGFloat=p ? 76 : 92
        let safe=w-pad*2
        let keyY:CGFloat=p ? 1230 : 718
        let keyH:CGFloat=p ? 315 : 240
        let top:CGFloat=p ? 710 : 332
        let full=CGRect(x:0,y:0,width:w,height:h)
        c.draw(background,in:full)
        c.translateBy(x:0,y:h)
        c.scaleBy(x:1,y:-1)
        box(c,0,0,w,h,0,0x070f23,0.32)
        box(c,0,keyY,w,h-keyY,0,navy)
        let badgeY:CGFloat=p ? 182 : 68
        text(c,"MÂY   /   PIANO",pad,badgeY,p ? 29 : 24,sea,safe*0.5,heavy:true)
        let stage=time<groups[0].time ? "CHUẨN BỊ" : "BƯỚC  \(i+1) / \(groups.count)"
        text(c,stage,w-pad-(p ? 140 : 123),badgeY,p ? 29 : 24,snow,p ? 275 : 240,center:true,heavy:true)
        box(c,pad,badgeY+46,safe,6,3,snow,0.24)
        box(c,pad,badgeY+46,safe*min(1,time/plan.clip.duration),6,3,sea)
        text(c,plan.title,pad,p ? 322 : 185,p ? 73 : 58,snow,p ? safe : safe*0.58,heavy:true)
        let tip=plan.tip
        if p && tip.count>40 {
            let words=tip.split(separator:" ")
            var left="",right=""
            for word in words {
                if left.count<tip.count/2-2 { left+=(left.isEmpty ? "" : " ")+word }
                else { right+=(right.isEmpty ? "" : " ")+word }
            }
            text(c,left,pad,413,37,0xe6edff,safe)
            text(c,right,pad,465,37,0xe6edff,safe)
        } else { text(c,tip,pad,p ? 428 : 265,p ? 37 : 34,0xe6edff,p ? safe : safe*0.58) }
        let finger=plan.numbers && !beat.fingering.isEmpty ? beat.guidance : ""
        let names=beat.keys.map(plan.label).joined(separator:"  ·  ")
        let hero=beat.keys.count==1 ? names : beat.symbol
        let details=beat.keys.count==1 ? (beat.notes[0].hand == .left ? "Tay trái" : "Tay phải") : names
        let rowX:CGFloat=p ? pad : w*0.65
        let rowY:CGFloat=p ? 588 : 216
        let cardWidth:CGFloat=p ? safe : w-pad-rowX
        box(c,rowX,rowY-82,cardWidth,164,30,0x0d1429,0.72)
        text(c,hero,rowX+30,rowY,p ? 70 : 54,beat.notes.allSatisfy{$0.hand == .left} ? sun : sea,cardWidth*0.36,heavy:true)
        let detailX=rowX+cardWidth*0.45
        text(c,details,detailX,rowY-(finger.isEmpty ? 0 : 28),p ? 39 : 31,snow,cardWidth*0.5,heavy:true)
        if !finger.isEmpty {
            let left=beat.ordered.filter { $0.hand == .left }
            let right=beat.ordered.filter { $0.hand == .right }
            if !left.isEmpty && !right.isEmpty {
                for (j,row) in [left,right].enumerated() {
                    let label=(j==0 ? "Trái  " : "Phải  ")+row.map { $0.finger.map(String.init) ?? "–" }.joined(separator:" · ")
                    text(c,label,detailX+CGFloat(j)*cardWidth*0.25,rowY+31,p ? 31 : 26,j==0 ? sun : sea,cardWidth*0.23,heavy:true)
                }
            } else {
                text(c,beat.keys.count>1 ? finger : "Ngón  "+beat.fingering,detailX,rowY+31,p ? 33 : 27,left.isEmpty ? sea : sun,cardWidth*0.50)
            }
        }
        c.saveGState()
        c.clip(to:CGRect(x:0,y:top,width:w,height:keyY-top))
        for n in keys.whites where n%12==0 { box(c,keys.x(n)+47,top,2,keyY-top,1,snow,0.13) }
        var active=[Int:Strike]()
        let ahead=plan.lead
        let delta=(keyY-top)/ahead
        let first=lowerBound(time-maxLength-0.05)
        for note in notes[first...] {
            if note.start>time+ahead { break }
            if note.end<=time && note.start+1.0/30<=time { continue }
            let n=note.key
            let pressed=note.start<=time
            if pressed { active[n]=note }
            let tint=note.hand == .left ? sun : sea
            let x=48+keys.x(n), y=keyY-(note.start-time)*delta
            let width=keys.width*(black(n) ? 0.49 : 0.79)
            let length=max(25,(note.end-note.start)*delta-5)
            box(c,x-width/2,y-length,width,length,min(15,width/2),tint,pressed ? 1 : 0.86)
            if plan.numbers,let f=note.finger,length>100 && width>=32 {
                text(c,String(f),x,y-70,34,navy,width-5,center:true,heavy:true)
            }
            if length>42 && width>=30 {
                text(c,plan.label(n),x,y-25,28,navy,width-6,center:true,heavy:true)
            }
        }
        c.restoreGState()
        box(c,48,keyY-5,w-96,5,2,sea)
        for n in keys.whites+keys.notes.filter(black) {
            let b=black(n),down=active[n] != nil
            let r=keys.rect(n,keyH).offsetBy(dx:48,dy:keyY)
            let tone=active[n]?.hand == .left ? sun : sea
            if down {
                c.saveGState()
                c.setShadow(offset:.zero,blur:38,color:ink(tone,0.90))
                box(c,r.minX,r.minY,r.width,8,3,tone)
                c.restoreGState()
            }
            box(c,r.minX,r.minY,r.width-1,r.height,5,b ? 0x080b14 : 0x9fa6bf)
            box(c,r.minX,r.minY,r.width-1,r.height-(down ? 3 : 10),5,down ? tone : b ? 0x1a2032 : 0xf7f6f2)
            if plan.numbers,let f=active[n]?.finger {
                text(c,String(f),r.midX,r.maxY-47,42,navy,r.width-5,center:true,heavy:true)
            } else if down || n%12==0 {
                text(c,plan.label(n),r.midX,r.maxY-38,27,down ? navy : 0x66718d,r.width-4,center:true,heavy:true)
            }
        }
        let footY=keyY+keyH+(p ? 88 : 58)
        text(c,"●  Tay trái",pad,footY,p ? 33 : 28,sun,230,heavy:true)
        text(c,"●  Tay phải",pad+(p ? 235 : 220),footY,p ? 33 : 28,sea,245,heavy:true)
        text(c,"Tốc độ  \(Int(plan.speed*100))%",w-pad-128,footY,p ? 32 : 28,snow,256,center:true)
    }
}

// Audio and video use the same clock. One 30 fps frame spans 1,600 samples.
final class MovieExport: @unchecked Sendable {
    let plan:MoviePlan
    let canvas:MovieCanvas
    init(_ plan:MoviePlan,background:CGImage) {
        self.plan=plan
        self.canvas=MovieCanvas(plan,background:background)
    }
    private var eventIndex=0
    private var sample=0
    private let sampleRate=48000
    private func audioBlock(_ synth:Instrument,_ pcm:AVAudioPCMBuffer,_ format:AVAudioFormat) throws -> CMSampleBuffer {
        let start=sample
        let end=start+1600
        var bytes=[Int16](repeating:0,count:3200)
        let events=plan.clip.events
        while sample<end {
            var count=min(512,end-sample)
            while eventIndex<events.count {
                let e=events[eventIndex]
                let onset=Int((e.time*48000).rounded())
                if onset>sample { count=min(count,onset-sample); break }
                synth.play(e.key,e.key<0 ? e.value : plan.curve[e.value])
                eventIndex+=1
            }
            let status=try synth.engine.renderOffline(UInt32(count),to:pcm)
            guard status == .success,pcm.frameLength==count,let data=pcm.floatChannelData else {
                throw StudyError.movie("Không kết xuất được âm thanh piano.")
            }
            for j in 0..<count {
                for ch in 0..<2 {
                    let x=data[ch][j]
                    guard x.isFinite else { throw StudyError.movie("Mẫu âm thanh không hợp lệ.") }
                    bytes[(sample-start+j)*2+ch]=Int16(max(-1,min(1,x))*32767)
                }
            }
            sample+=count
        }
        var block:CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator:nil,memoryBlock:nil,blockLength:6400,blockAllocator:nil,customBlockSource:nil,offsetToData:0,dataLength:6400,flags:0,blockBufferOut:&block)==noErr,let block,
              bytes.withUnsafeBytes({ CMBlockBufferReplaceDataBytes(with:$0.baseAddress!,blockBuffer:block,offsetIntoDestination:0,dataLength:6400) })==noErr else { throw StudyError.movie("Không tạo được bộ đệm âm thanh.") }
        var result:CMSampleBuffer?
        var timing=CMSampleTimingInfo(duration:CMTime(value:1,timescale:48000),presentationTimeStamp:CMTime(value:Int64(start),timescale:48000),decodeTimeStamp:.invalid)
        var size=4
        guard CMSampleBufferCreateReady(allocator:nil,dataBuffer:block,formatDescription:format.formatDescription,sampleCount:1600,sampleTimingEntryCount:1,sampleTimingArray:&timing,sampleSizeEntryCount:1,sampleSizeArray:&size,sampleBufferOut:&result)==noErr,let result else {
            throw StudyError.movie("Không tạo được khối âm thanh.")
        }
        return result
    }
    func run(to destination:URL,progress:@escaping @Sendable (Double)->Void) async throws {
        guard !plan.clip.groups.isEmpty,plan.clip.duration.isFinite,plan.clip.duration>0,plan.clip.duration<86400 else { throw StudyError.empty }
        let tmp=destination.deletingLastPathComponent().appendingPathComponent(".may-\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at:tmp) }
        let synth=Instrument()
        try synth.start(offline:true,rate:48000)
        defer { synth.engine.stop() }
        if plan.sound != synth.selected || plan.bank != nil { try synth.select(plan.sound,custom:plan.bank) }
        synth.space=plan.space
        synth.color=plan.color
        synth.volume=0.88
        let movie=try AVAssetWriter(outputURL:tmp,fileType:.mp4)
        movie.shouldOptimizeForNetworkUse=true
        let video=AVAssetWriterInput(mediaType:.video,outputSettings:[
            AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:plan.width,AVVideoHeightKey:plan.height,
            AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:8_000_000,AVVideoExpectedSourceFrameRateKey:30,AVVideoMaxKeyFrameIntervalKey:60,AVVideoAllowFrameReorderingKey:false] as [String:Any]])
        let pixels=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:video,sourcePixelBufferAttributes:[
            kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String:plan.width,kCVPixelBufferHeightKey as String:plan.height,
            kCVPixelBufferCGImageCompatibilityKey as String:true,kCVPixelBufferCGBitmapContextCompatibilityKey as String:true])
        let audio=AVAssetWriterInput(mediaType:.audio,outputSettings:[
            AVFormatIDKey:kAudioFormatMPEG4AAC,AVNumberOfChannelsKey:2,AVSampleRateKey:sampleRate,AVEncoderBitRateKey:192000])
        guard movie.canAdd(video),movie.canAdd(audio) else { throw StudyError.movie("Máy không hỗ trợ định dạng MP4 này.") }
        movie.add(video)
        movie.add(audio)
        guard movie.startWriting() else { throw movie.error ?? StudyError.movie("Không thể bắt đầu ghi MP4.") }
        movie.startSession(atSourceTime:.zero)
        defer { if movie.status == .writing { movie.cancelWriting() } }
        guard let pool=pixels.pixelBufferPool,let pcm=AVAudioPCMBuffer(pcmFormat:synth.engine.manualRenderingFormat,frameCapacity:512),
              let audioFormat=AVAudioFormat(commonFormat:.pcmFormatInt16,sampleRate:48000,channels:2,interleaved:true) else { throw StudyError.movie("Thiếu bộ nhớ để dựng video.") }
        let space=CGColorSpace(name:CGColorSpace.sRGB)!
        var v=0,a=0
        let total=plan.count
        var last=clock()
        while v<total || a<total {
            try Task.checkCancellation()
            guard movie.status == .writing else { throw movie.error ?? StudyError.movie("Quá trình ghi MP4 bị gián đoạn.") }
            let before=a+v
            if v<total && video.isReadyForMoreMediaData {
                try autoreleasepool {
                    var buffer:CVPixelBuffer?
                    guard CVPixelBufferPoolCreatePixelBuffer(nil,pool,&buffer)==kCVReturnSuccess,let buffer else { throw StudyError.movie("Không tạo được khung hình.") }
                    CVPixelBufferLockBaseAddress(buffer,[])
                    do {
                        defer { CVPixelBufferUnlockBaseAddress(buffer,[]) }
                        guard let cg=CGContext(data:CVPixelBufferGetBaseAddress(buffer),width:plan.width,height:plan.height,bitsPerComponent:8,bytesPerRow:CVPixelBufferGetBytesPerRow(buffer),space:space,bitmapInfo:CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue) else { throw StudyError.movie("Không thể vẽ khung hình.") }
                        canvas.paint(cg,at:Double(v)/30)
                    }
                    guard pixels.append(buffer,withPresentationTime:CMTime(value:Int64(v),timescale:30)) else { throw movie.error ?? StudyError.movie("Lỗi mã hóa hình ảnh.") }
                    v+=1
                    if v==total { video.markAsFinished() }
                    if v%6==0 { progress(Double(v)/Double(total)) }
                }
            }
            if a<total && audio.isReadyForMoreMediaData {
                try autoreleasepool {
                    guard audio.append(try audioBlock(synth,pcm,audioFormat)) else { throw movie.error ?? StudyError.movie("Lỗi mã hóa AAC.") }
                    a+=1
                    if a==total { audio.markAsFinished() }
                }
            }
            if a+v==before {
                if clock()-last>30 { throw StudyError.movie("Bộ mã hóa ngừng phản hồi.") }
                try await Task.sleep(nanoseconds:1_000_000)
            } else { last=clock() }
        }
        await movie.finishWriting()
        try Task.checkCancellation()
        guard movie.status == .completed else { throw movie.error ?? StudyError.movie("Không hoàn tất được video.") }
        if FileManager.default.fileExists(atPath:destination.path) {
            _=try FileManager.default.replaceItemAt(destination,withItemAt:tmp)
        } else { try FileManager.default.moveItem(at:tmp,to:destination) }
        progress(1)
    }
}
