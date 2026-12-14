import Foundation
import CoreGraphics
import ImageIO

// A second representation in the local Audiveris output. Its graph still
// contains symbols which may have been dropped during voice assignment.
struct PrintedLayout {
    struct Head {
        let x:Double, lane:Int, pitch:Int, hollow:Bool, small:Bool
        var accidental:Int?
        func key(_ fifths:Int)->Int {
            // Middle line B4 (treble) / D3 (bass), positive staff pitch down.
            let idx=(lane==1 ? 34 : 22)-pitch
            let degree=idx%7
            let order=[3,0,4,1,5,2,6]
            let sign=fifths>0 ? (order.prefix(fifths).contains(degree) ? 1 : 0)
                              : (order.suffix(-fifths).contains(degree) ? -1 : 0)
            return 12*(idx/7+1)+[0,2,4,5,7,9,11][degree]+(accidental ?? sign)
        }
    }
    let width:Double, partial:Bool, heads:[Head], rests:Bool

    static func read(_ archive:URL)throws->[PrintedLayout] {
        func unzip(_ args:[String])throws->Data {
            let job=Process(),pipe=Pipe()
            job.executableURL=URL(fileURLWithPath:"/usr/bin/unzip")
            job.arguments=[args[0],archive.path]+args.dropFirst()
            job.standardOutput=pipe;job.standardError=FileHandle.nullDevice
            try job.run()
            let data=pipe.fileHandleForReading.readDataToEndOfFile()
            job.waitUntilExit()
            guard job.terminationStatus==0 else { throw ScoreIssue("Không có dữ liệu khuông phụ.") }
            return data
        }
        let files=String(decoding:try unzip(["-Z1"]),as:UTF8.self).split(separator:"\n")
        var result=[PrintedLayout]()
        for index in 1...max(1,files.count) {
            try Task.checkCancellation()
            let folder="sheet#\(index)/", name=folder+"sheet#\(index).xml"
            guard files.contains(Substring(name)) else { break }
            try autoreleasepool {
                let data=try unzip(["-p",name])
                let page=try XMLDocument(data:data,options:[.nodeLoadExternalEntitiesNever])
                guard let root=page.rootElement(),let scale=root.first("scale"),
                      let unit=scale.first("interline")?.number("main"),unit>=8 else { return }
                let full=scale.first("black-head")?.number("mean-width") ?? unit*1.23
                let raster=(try? unzip(["-p",folder+"BINARY.png"])).flatMap(Ink.init)
                for system in root.elements(forName:"page").flatMap({$0.elements(forName:"system")}) {
                    let staves=system.elements(forName:"part").flatMap{$0.elements(forName:"staff")}
                    let symbols=system.first("sig")?.first("inters")?.children?.compactMap { $0 as? XMLElement } ?? []
                    let clefs=staves.map { staff in
                        symbols.first { $0.name=="clef" && $0.attr("staff")==staff.attr("id") }?.attr("kind") ?? ""
                    }
                    for stack in system.elements(forName:"stack") {
                        guard let left=stack.number("left"),let right=stack.number("right") else { return }
                        var heads=[Head](),rests=false
                        if clefs==["TREBLE","BASS"] {
                            for (i,staff) in staves.enumerated() {
                                var local=[Head]()
                                var signs=[(x:Double,pitch:Int,alter:Int)]()
                                for item in symbols where item.attr("staff")==staff.attr("id") {
                                    guard let b=item.first("bounds"),let start=b.number("x"),let w=b.number("w") else { continue }
                                    let x=start+w/2
                                    guard x>left,x<right else { continue }
                                    if item.name=="rest" { rests=true }
                                    guard let pitch=Int(item.attr("pitch")),abs(pitch)<=15 else { continue }
                                    let shape=item.attr("shape")
                                    if item.name=="alter",let sign=["SHARP":1,"FLAT":-1,"NATURAL":0][shape] {
                                        signs.append((x,pitch,sign))
                                    }
                                    if item.name=="head",shape.hasPrefix("NOTEHEAD_") {
                                        local.append(Head(x:x,lane:i+1,pitch:pitch,hollow:shape.contains("VOID"),
                                                          small:w<full*0.91 || shape.contains("SMALL")))
                                    }
                                }
                                if let raster,let lines=staff.first("lines")?.elements(forName:"line"),lines.count==5,
                                   let mid=lines[2].first("point")?.number("y"),let last=lines[2].elements(forName:"point").last?.number("y"),
                                   abs(mid-last)<unit*0.12 {
                                    raster.complete(&local,left:left,right:right,mid:mid,unit:unit)
                                }
                                var alterations=[Int:Int]()
                                for h in local.sorted(by:{$0.x<$1.x}) {
                                    if let sign=signs.filter({$0.pitch==h.pitch && h.x>$0.x && h.x-$0.x<unit*2.0}).max(by:{$0.x<$1.x}) {
                                        alterations[h.pitch]=sign.alter
                                    }
                                    heads.append(Head(x:(h.x-left)/unit,lane:h.lane,pitch:h.pitch,hollow:h.hollow,
                                                      small:h.small,accidental:alterations[h.pitch]))
                                }
                            }
                        }
                        result.append(PrintedLayout(width:(right-left)*10/unit,partial:!stack.attr("special").isEmpty ||
                            stack.attr("repeat").contains("RIGHT"),heads:heads,rests:rests))
                    }
                }
            }
        }
        return result
    }

    // An independent rhythm is only safe for two regular, aligned subdivisions
    // or a single sustained chord above a regular pulse. Never fill a rest.
    func regular(_ beats:Double)->[(head:Head,time:Double,length:Double)]? {
        guard !rests,heads.contains(where:{$0.small}),beats>0 else { return nil }
        var voices=[[[Head]]]()
        for lane in 1...2 {
            var groups=[[Head]]()
            for h in heads where h.lane==lane && !h.small {
                if let first=groups.last?.first,abs(first.x-h.x)<0.35 { groups[groups.count-1].append(h) }
                else { groups.append([h]) }
            }
            guard !groups.isEmpty else { return nil }
            voices.append(groups)
        }
        voices.sort { $0.count>$1.count }
        let pulse=voices[0],other=voices[1]
        guard pulse.count>=4,pulse.count%other.count==0 else { return nil }
        let stride=pulse.count/other.count
        for (index,column) in other.enumerated() where abs(column[0].x-pulse[index*stride][0].x)>0.45 { return nil }
        var result=[(Head,Double,Double)]()
        for voice in voices {
            let length=beats/Double(voice.count)
            guard [0.125,0.25,0.5,1,2].contains(length) else { return nil }
            for (index,chord) in voice.enumerated() {
                guard chord.allSatisfy({$0.hollow==(length==2)}),Set(chord.map(\.pitch)).count==chord.count else { return nil }
                for h in chord { result.append((h,Double(index)*length,length)) }
            }
        }
        return result
    }
}

private extension XMLElement {
    func first(_ name:String)->XMLElement? { elements(forName:name).first }
    func attr(_ name:String)->String { attribute(forName:name)?.stringValue ?? "" }
    func number(_ name:String)->Double? { Double(attr(name)) }
}

// Match the sloped oval of small noteheads near other small notes. Reject
// beams, stems and staff lines by checking both the core and the white rim.
private struct Ink {
    let pixels:[UInt8],width:Int,height:Int
    init?(_ data:Data) {
        guard let source=CGImageSourceCreateWithData(data as CFData,nil),
              let image=CGImageSourceCreateImageAtIndex(source,0,nil),
              image.width*image.height<50_000_000 else { return nil }
        width=image.width;height=image.height
        var bytes=[UInt8](repeating:255,count:width*height)
        let ok=bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let context=CGContext(data:raw.baseAddress,width:image.width,height:image.height,bitsPerComponent:8,
                     bytesPerRow:image.width,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:0) else { return false }
            context.draw(image,in:CGRect(x:0,y:0,width:image.width,height:image.height))
            return true
        }
        guard ok else { return nil }
        pixels=bytes
    }
    func complete(_ notes:inout [PrintedLayout.Head],left:Double,right:Double,mid:Double,unit:Double) {
        let seeds=notes.filter(\.small)
        guard let lane=notes.first?.lane,unit<100 else { return }
        var core=[Int](),rim=[Int]()
        for a in -5...5 {
            for b in -6...6 {
                let r=Double(a*a)/25+Double(b*b)/16
                let offset=Int((Double(b*3-a)*unit/33).rounded())*width+Int((Double(a)*unit/11).rounded())
                if r<0.74 { core.append(offset) }
                else if r>1.22 && r<2.4 && abs(a)<5 { rim.append(offset) }
            }
        }
        let large=notes.filter{!$0.small}
        var matches=[(score:Double,x:Double,pitch:Int)]()
        let bound=Int(unit)
        for pitch in -12...10 {
            let center=Int((mid+Double(pitch)*unit/2).rounded())
            guard center>bound+4,center<height-bound-4 else { continue }
            for x in stride(from:max(bound+1,Int(left)+1),to:min(width-bound,Int(right)),by:2) {
                let pos=center*width+x
                guard pixels[pos]<100,pixels[pos-bound/4*width]<100,pixels[pos+bound/4*width]<100,
                      pixels[pos-bound/4]<100,pixels[pos+bound/4]<100 else { continue }
                let cx=Double(x)
                guard !large.contains(where:{ abs($0.x-cx)<unit*0.75 }) else { continue }
                let seeded=seeds.contains(where:{abs($0.x-cx)<4*unit && abs($0.pitch-pitch)<=6})
                var best=0.0
                for dy in [-2,0,2] {
                    let at=pos+dy*width
                    let dark=Double(core.reduce(0){$0+(pixels[at+$1]<100 ? 1:0)})/Double(core.count)
                    guard dark>0.91 else { continue }
                    let clear=Double(rim.reduce(0){$0+(pixels[at+$1]>150 ? 1:0)})/Double(rim.count)
                    best=max(best,dark+clear)
                }
                if best>(seeded ? 1.56:1.78) { matches.append((best,cx,pitch)) }
            }
        }
        var found=[PrintedLayout.Head]()
        for point in matches.sorted(by:{$0.score>$1.score}) {
            guard !found.contains(where:{abs($0.x-point.x)<unit*0.9}),
                  large.contains(where:{$0.x>point.x && $0.x-point.x<unit*7}) else { continue }
            found.append(.init(x:point.x,lane:lane,pitch:point.pitch,hollow:false,small:true))
        }
        notes=large+found+seeds.filter { seed in !found.contains(where:{abs($0.x-seed.x)<unit*0.9}) }
    }
}
