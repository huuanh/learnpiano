import Foundation
import ImageIO
import UniformTypeIdentifiers

enum PrintedMusic {
    static var executable:URL? {
        let fm=FileManager.default
        // The separate application stays outside the signed Mây Piano bundle.
        let locations=[Bundle.main.bundleURL.deletingLastPathComponent().appending(path:"Tools"),
                       URL(fileURLWithPath:"/Applications"),
                       fm.homeDirectoryForCurrentUser.appending(path:"Applications")]
        return locations.map { $0.appending(path:"Audiveris.app/Contents/MacOS/Audiveris") }
            .first { fm.isExecutableFile(atPath:$0.path) }
    }
    static func recognize(_ source:URL,using executable:URL)throws->SheetScore {
        let fm=FileManager.default
        let scratch=fm.temporaryDirectory.appending(path:"MayStaff-"+UUID().uuidString+".png")
        defer { try? fm.removeItem(at:scratch) }
        let isPhoto=source.pathExtension.lowercased() != "pdf"
        let prepared=isPhoto ? try StaffPhoto.prepare(source,at:scratch) : false
        let primary:[[Bar]]
        if prepared,let improved=try? export(scratch,using:executable) {
            primary=improved
        } else {
            try Task.checkCancellation()
            primary=try export(source,using:executable)
        }
        var backup=[[Bar]]()
        if source.pathExtension.lowercased()=="pdf",primary.contains(where:{ $0.contains(where:\.incomplete) }) {
            backup=(try? export(source,using:executable,resolution:288)) ?? []
            try Task.checkCancellation()
        }
        var steps=[SheetScore.Step]()
        var check=[String](),missing=[String]()
        var graces=[SheetScore.Grace]()
        var offset=0.0
        var measures=[MeasureSpec]()
        for (i,bars) in primary.enumerated() {
            try Task.checkCancellation()
            let extra=backup.count==primary.count ? backup[i] : nil
            let music=try assemble(bars,extra ?? [])
            check += music.reviewBars ?? []
            missing += music.missingBars ?? []
            graces += (music.graces ?? []).map { .init(time:$0.time+offset,lane:$0.lane,keys:$0.keys) }
            steps += music.steps.map { .init(time:$0.time+offset,tones:$0.tones) }
            for var measure in music.measures ?? [] {
                measure.start+=offset
                measures.append(measure)
            }
            if let last=measures.last {offset=last.start+last.length}
        }
        return SheetScore(steps:steps,reviewBars:check,missingBars:missing,graces:graces,measures:measures)
    }

    private static func export(_ source:URL,using executable:URL,resolution:Int?=nil)throws->[[Bar]] {
        let fm=FileManager.default
        let work=fm.temporaryDirectory.appending(path:"MayScore-"+UUID().uuidString)
        try fm.createDirectory(at:work,withIntermediateDirectories:true)
        defer { try? fm.removeItem(at:work) }
        let job=Process()
        job.executableURL=executable
        let options=resolution.map { ["-constant","org.audiveris.omr.image.ImageLoading.pdfResolution=\($0)"] } ?? []
        job.arguments=["-batch"]+options+["-export","-output",work.path,"--",source.path]
        job.standardOutput=FileHandle.nullDevice
        job.standardError=FileHandle.nullDevice
        try Task.checkCancellation()
        try job.run()
        while job.isRunning {
            if Task.isCancelled { job.terminate();break }
            Thread.sleep(forTimeInterval:0.15)
        }
        job.waitUntilExit()
        try Task.checkCancellation()
        let files=(fm.enumerator(at:work,includingPropertiesForKeys:nil)?.allObjects as? [URL] ?? [])
            .filter { $0.pathExtension.lowercased()=="mxl" }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        guard job.terminationStatus==0,!files.isEmpty else {
            throw ScoreIssue("Audiveris chưa đọc được bản nhạc. Hãy thử Đọc nhanh hoặc dùng ảnh rõ hơn.")
        }
        var results=[[Bar]]()
        for file in files {
            try Task.checkCancellation()
            // Only read the private output of this job, never unpack paths to disk.
            let unzip=Process(),output=Pipe()
            unzip.executableURL=URL(fileURLWithPath:"/usr/bin/unzip")
            unzip.arguments=["-p",file.path,"*.xml","-x","META-INF/*"]
            unzip.standardOutput=output;unzip.standardError=FileHandle.nullDevice
            try unzip.run()
            let data=output.fileHandleForReading.readDataToEndOfFile()
            unzip.waitUntilExit()
            guard unzip.terminationStatus==0 else { throw ScoreIssue("Không mở được kết quả nhận dạng.") }
            let archive=file.deletingPathExtension().appendingPathExtension("omr")
            let layout=files.count==1 && resolution==nil ? (try? PrintedLayout.read(archive)) ?? [] : []
            try Task.checkCancellation()
            results.append(try measures(data,layout:layout))
        }
        return results
    }

    private struct Bar {
        let number:String
        let length:Double
        let attacks:[Attack]
        let incomplete:Bool
        let review:Bool
        let layout:PrintedLayout?
        let fifths:Int
        let signature:Meter
    }

    // Audiveris can assign real durations to a small ornamental run and pad
    // the other voice with a matching <forward>. Only skip it when it makes
    // the bar too long, and both staves resume together. A fast run in a
    // correctly filled bar is never considered for this repair.
    private struct Attack {
        var time:Double
        var tone:SheetScore.Tone
        let tie:String
        let begin:Bool
        let end:Bool
    }
    private static let epsilon=0.00001
    private static func repair(_ original:[Attack],extra:Double,forwards:[Range<Double>])->[Attack] {
        var cuts=[Range<Double>]()
        var remaining=extra
        let sorted=original.sorted { $0.time<$1.time }
        for spacer in forwards.sorted(by:{ $0.upperBound<$1.upperBound }) where remaining>epsilon {
            let boundary=spacer.upperBound
            let together=sorted.filter { abs($0.time-boundary)<epsilon }
            guard Set(together.map { $0.tone.lane }).count>=2 else { continue }
            var first=boundary
            var lane:Int?
            for hit in sorted.reversed() where hit.time<boundary-epsilon {
                let gap=first-hit.time
                guard hit.time >= (cuts.last?.upperBound ?? 0)-epsilon,
                      !hit.begin && !hit.end, hit.tone.length<=0.25+epsilon,
                      gap<=0.5+epsilon, gap>=hit.tone.length-epsilon,
                      lane==nil || lane==hit.tone.lane,
                      boundary-hit.time<=remaining+epsilon else { break }
                first=hit.time
                lane=hit.tone.lane
            }
            guard first<boundary-epsilon,spacer.lowerBound<=first+epsilon,
                  !sorted.contains(where:{ $0.time<first-epsilon && $0.time+$0.tone.length>first+epsilon }),
                  !sorted.contains(where:{ abs($0.time-first)<epsilon && ($0.tone.lane != lane || $0.tone.length>0.25+epsilon || $0.begin || $0.end) })
            else { continue }
            cuts.append(first..<boundary)
            remaining-=boundary-first
        }
        guard remaining<epsilon else { return original }
        return original.compactMap { hit in
            var result=hit
            for cut in cuts {
                if hit.time>=cut.upperBound-epsilon { result.time-=cut.upperBound-cut.lowerBound }
                else if hit.time>=cut.lowerBound-epsilon { return nil }
            }
            return result
        }
    }

    private static func meter(_ e:XMLElement)->Double? {
        let groups=e.elements(forName:"beats")
        let units=e.elements(forName:"beat-type")
        guard !groups.isEmpty, groups.count==units.count else { return nil }
        var total=0.0
        for (group,unit) in zip(groups,units) {
            guard let beats=group.stringValue, let base=Double(unit.stringValue ?? ""),base>0 else { return nil }
            for term in beats.split(separator:"+") {
                guard let n=Double(term), n>0 else { return nil }
                total+=n*4/base
            }
        }
        return total.isFinite && total>0 ? total : nil
    }

    // Read partwise MusicXML in quarter-note units. A shared measure origin
    // keeps the staves synchronized even when the two parts have different rests.
    private static func measures(_ data:Data,layout:[PrintedLayout]=[])throws->[Bar] {
        let doc=try XMLDocument(data:data,options:[.nodeLoadExternalEntitiesNever])
        guard let root=doc.rootElement(),root.name=="score-partwise" else {
            throw ScoreIssue("Chưa đọc được cấu trúc khuông nhạc.")
        }
        let parts=root.elements(forName:"part").map { $0.elements(forName:"measure") }
        // A faint brace can yield separate treble and bass parts.
        // Require single staves, matching bar labels and conventional clefs.
        let splitPiano=parts.count==2 && !parts[0].isEmpty &&
            parts[0].map{$0.attribute(forName:"number")?.stringValue}==parts[1].map{$0.attribute(forName:"number")?.stringValue} &&
            parts.map{$0.first?.elements(forName:"attributes").first?.elements(forName:"clef").first?.value("sign")}==["G","F"] &&
            parts.allSatisfy { part in part.allSatisfy { measure in
                measure.elements(forName:"attributes").allSatisfy { ["","1"].contains($0.value("staves")) }
            }}
        var divisions=Array(repeating:1.0,count:parts.count)
        var bars=[Bar]()
        var nominal:Double?
        var signature=Meter()
        var twoStaves=false
        var bassLine:Int?
        var suspectBass=false
        var fifths=0

        for bar in 0..<(parts.map(\.count).max() ?? 0) {
            var barLength=0.0
            var attacks=[Attack](), forwards=[Range<Double>]()
            var implicit=false
            var voiceLengths=[Double]()
            var reported=Set<Int>()
            var trailingBackup=false
            var suspect=false
            let measure=parts.compactMap { $0.indices.contains(bar) ? $0[bar] : nil }.first
            let number=measure?.attribute(forName:"number")?.stringValue ?? String(bar+1)
            var visual:PrintedLayout?
            if parts.count==1,layout.count==parts[0].count,
               let w=Double(measure?.attribute(forName:"width")?.stringValue ?? ""),
               abs(w-layout[bar].width)<max(3,w*0.035) { visual=layout[bar] }
            for (part,measures) in parts.enumerated() where bar<measures.count {
                if measures[bar].attribute(forName:"implicit")?.stringValue=="yes" { implicit=true }
                var cursor=0.0,lastStart=0.0
                let children=measures[bar].children ?? []
                for (index,child) in children.enumerated() {
                    guard let e=child as? XMLElement else { continue }
                    if e.name=="attributes" {
                        if let time=e.elements(forName:"time").first {
                            nominal=meter(time)
                            if let unit=Int(time.value("beat-type")),let length=nominal,length<=64,(1...32).contains(unit) {
                                signature=Meter(Int((length*Double(unit)/4).rounded()),unit)
                            }
                        }
                        if !e.value("staves").isEmpty { twoStaves=e.value("staves")=="2" && parts.count==1 }
                        if let key=e.elements(forName:"key").first { fifths=Int(key.value("fifths")) ?? 0 }
                        for c in e.elements(forName:"clef") where c.attribute(forName:"number")?.stringValue=="2" {
                            let line=c.value("sign")=="F" ? Int(c.value("line")) : nil
                            // A spurious baritone clef after an orphan backup shifts
                            // subsequent bass pitches up two diatonic steps.
                            suspectBass=false
                            if twoStaves,bassLine==4,line==3,trailingBackup,
                               !children.dropFirst(index+1).contains(where:{ $0.name=="note" }) {
                                let next=measures.dropFirst(bar+1).prefix(6)
                                    .flatMap { $0.elements(forName:"attributes") }
                                    .flatMap { $0.elements(forName:"clef") }
                                    .first { $0.attribute(forName:"number")?.stringValue=="2" }
                                suspectBass=next?.value("sign")=="F" && next?.value("line")=="4"
                            }
                            bassLine=line
                        }
                    }
                    if e.name=="attributes",let div=Double(e.value("divisions")),div.isFinite,div>0 {
                        divisions[part]=div
                    }
                    guard let dur=Double(e.value("duration")),dur>0,dur.isFinite else { continue }
                    let length=dur/divisions[part]
                    trailingBackup=e.name=="backup"
                    if trailingBackup { cursor=max(0,cursor-length);continue }
                    if e.name=="forward" { forwards.append(cursor..<(cursor+length));cursor+=length;barLength=max(barLength,cursor);continue }
                    guard e.name=="note" else { continue }
                    let lane=splitPiano ? part+1 : part*16+(Int(e.value("staff")) ?? 1)
                    reported.insert(lane)
                    if e.elements(forName:"chord").isEmpty {
                        lastStart=cursor
                        cursor+=length
                    }
                    barLength=max(barLength,lastStart+length)
                    guard let pitch=e.elements(forName:"pitch").first,
                          let degree=["C":0,"D":2,"E":4,"F":5,"G":7,"A":9,"B":11][pitch.value("step")],
                          let octave=Int(pitch.value("octave")),(0...8).contains(octave) else { continue }
                    let alter=Double(pitch.value("alter")) ?? 0
                    guard (-2...2).contains(alter) else { continue }
                    var key=12*(octave+1)+degree+Int(alter.rounded())
                    if suspectBass && lane==2 {
                        suspect=true
                        let names=[0,2,4,5,7,9,11]
                        let n=names.firstIndex(of:degree)!
                        let shifted=(n+5)%7
                        func signature(_ i:Int)->Int {
                            let order=[3,0,4,1,5,2,6]
                            if fifths>0 { return order.prefix(min(7,fifths)).contains(i) ? 1 : 0 }
                            return order.suffix(-max(-7,fifths)).contains(i) ? -1 : 0
                        }
                        key+=names[shifted]-degree-(n<2 ? 12 : 0)+signature(shifted)-signature(n)
                    }
                    guard (21...108).contains(key) else { continue }
                    let tieID="\(lane)-\(e.value("voice"))-\(key)"
                    let types=e.elements(forName:"tie").compactMap{$0.attribute(forName:"type")?.stringValue}
                    attacks.append(Attack(time:lastStart,tone:.init(key:key,length:length,lane:lane),
                                          tie:tieID,begin:types.contains("start"),end:types.contains("stop")))
                }
                if splitPiano { voiceLengths.append(cursor) }
            }
            if let nominal,!implicit,barLength>nominal+epsilon {
                suspect=true
                let fixed=repair(attacks,extra:barLength-nominal,forwards:forwards)
                if fixed.count<attacks.count {
                    attacks=fixed
                    barLength=nominal
                } else if forwards.contains(where:{ abs(barLength-($0.upperBound-$0.lowerBound)-nominal)<epsilon }) {
                    // Uncertain ornament: preserve attacks but prevent an
                    // inserted spacer from displacing every subsequent bar.
                    barLength=nominal
                }
            }
            // Meter discrepancies in a complete interior bar must not shift
            // every later onset. Preserve pickups, split bars and repeat endings.
            if twoStaves,!implicit,let nominal,let visual,!visual.partial,
               abs(barLength-nominal)>epsilon,
               barLength>nominal || (bar>0 && bar+1<layout.count && barLength>=nominal*0.75) {
                barLength=nominal
                suspect=true
            }
            // Two consecutive full-measure rests over the same truncated
            // accompaniment can be mislabelled as a pickup on a small scan.
            if splitPiano,bar==0,implicit,parts[0].count>1,let nominal,barLength<nominal,
               parts[0].prefix(2).allSatisfy({ m in
                   let notes=m.elements(forName:"note")
                   return notes.count==1 && notes[0].elements(forName:"rest").first?.attribute(forName:"measure")?.stringValue=="yes"
                       && Double(notes[0].value("duration"))==barLength*divisions[0]
               }) {
                barLength=nominal
                suspect=true
            }
            if splitPiano,!implicit,let nominal,bar+1<parts[0].count,
               measure?.elements(forName:"barline").isEmpty==true,
               voiceLengths.contains(where:{abs($0-nominal)>epsilon}) {
                suspect=true
                if barLength>nominal || (bar>0 && barLength>=nominal*0.65) {
                    // Keep other measures aligned even when one staff drops a beat.
                    if barLength>nominal,attacks.allSatisfy({$0.time<nominal && !$0.begin && !$0.end}) {
                        for i in attacks.indices {
                            attacks[i].tone.length=min(attacks[i].tone.length,nominal-attacks[i].time)
                        }
                    }
                    barLength=nominal
                }
            }
            var incomplete=twoStaves && !implicit && (reported.count<2 || trailingBackup)
            if twoStaves,!implicit,let nominal,abs(nominal-barLength)<epsilon,
               incomplete || (suspect && attacks.contains(where:{$0.time+$0.tone.length>barLength+epsilon})),
               !attacks.contains(where:{$0.begin || $0.end}),
               let rebuilt=visual?.regular(barLength),rebuilt.count>attacks.count || !incomplete {
                let recovered=rebuilt.map { event in
                    Attack(time:event.time,tone:.init(key:event.head.key(fifths),length:event.length,lane:event.head.lane),
                           tie:"",begin:false,end:false)
                }
                if recovered.allSatisfy({(21...108).contains($0.tone.key)}) {
                    attacks=recovered
                    incomplete=false
                    suspect=true
                }
            }
            bars.append(Bar(number:number,length:barLength,attacks:attacks,
                            incomplete:incomplete,review:suspect || incomplete,layout:visual,fifths:fifths,signature:signature))
        }
        return restoreRhythm(bars)
    }

    // Look for independent examples of the same rhythmic layout. Transfer
    // timing only. Each pitch and accidental comes from the damaged bar.
    private static func restoreRhythm(_ bars:[Bar])->[Bar] {
        func ordered(_ bar:Bar)->[PrintedLayout.Head] {
            guard let notes=bar.layout?.heads,notes.count>=8,
                  !notes.contains(where:{$0.small}) else { return [] }
            var result=[PrintedLayout.Head]()
            for lane in 1...2 {
                var group=[PrintedLayout.Head]()
                for note in notes where note.lane==lane {
                    if let first=group.first,note.x-first.x>0.35 {
                        result += group.sorted{$0.pitch>$1.pitch}
                        group=[]
                    }
                    group.append(note)
                }
                result += group.sorted{$0.pitch>$1.pitch}
            }
            return result
        }
        let heads=bars.map(ordered)
        return bars.enumerated().map { index,bar in
            let target=heads[index]
            guard bar.review,!target.isEmpty,bar.layout?.partial==false,
                  !bar.attacks.contains(where:{ ($0.end && $0.time<epsilon) ||
                       ($0.begin && $0.time+$0.tone.length>=bar.length-epsilon) }) else { return bar }
            var examples=[[Attack]]()
            for i in max(0,index-12)..<min(bars.count,index+13) {
                let other=bars[i],source=heads[i]
                guard !other.review,source.count==target.count,other.attacks.count==source.count,
                      abs(other.length-bar.length)<epsilon,other.layout?.partial==false,
                      let lo=source.map(\.x).min(),let hi=source.map(\.x).max(),hi>lo,
                      let left=target.map(\.x).min(),let right=target.map(\.x).max(),right>left,
                      zip(source,target).allSatisfy({ a,b in
                        a.lane==b.lane && a.hollow==b.hollow &&
                        abs((a.x-lo)/(hi-lo)-(b.x-left)/(right-left))<0.075
                      }) else { continue }
                let pattern=other.attacks.sorted { a,b in
                    if a.tone.lane != b.tone.lane { return a.tone.lane<b.tone.lane }
                    return a.time==b.time ? a.tone.key<b.tone.key : a.time<b.time
                }
                guard zip(source,pattern).allSatisfy({ h,a in
                    a.tone.lane==h.lane && a.tone.key==h.key(other.fifths)
                }) else { continue }
                examples.append(pattern)
            }
            guard examples.count>=2 else { return bar }
            func agrees(_ first:[Attack],_ second:[Attack])->Bool {
                zip(first,second).allSatisfy { a,b in
                    abs(a.time-b.time)<epsilon && abs(a.tone.length-b.tone.length)<epsilon &&
                        a.begin==b.begin && a.end==b.end
                }
            }
            guard let pattern=examples.first(where:{ candidate in
                examples.filter{agrees(candidate,$0)}.count*100 >= 85*examples.count
            }) else { return bar }
            var notes=[Attack](),open=Set<String>()
            for (note,model) in zip(target,pattern) {
                let key=note.key(bar.fifths),id="layout-\(note.lane)-\(key)"
                guard (21...108).contains(key),open.contains(id)==model.end else { return bar }
                if model.begin { open.insert(id) } else { open.remove(id) }
                notes.append(.init(time:model.time,tone:.init(key:key,length:model.tone.length,lane:note.lane),
                                  tie:id,begin:model.begin,end:model.end))
            }
            guard open.isEmpty else { return bar }
            return Bar(number:bar.number,length:bar.length,attacks:notes,incomplete:false,
                       review:true,layout:bar.layout,fifths:bar.fifths,signature:bar.signature)
        }
    }

    static func parse(_ data:Data,alternate:Data?=nil,layout:[PrintedLayout]=[])throws->SheetScore {
        try assemble(measures(data,layout:layout),alternate.map { try measures($0) } ?? [])
    }

    private static func assemble(_ primary:[Bar],_ alternate:[Bar])throws->SheetScore {
        var notes=[(start:Double,tone:SheetScore.Tone)]()
        var ties=[String:Int]()
        var start=0.0
        var check=[String](),missing=[String]()
        var graces=[SheetScore.Grace]()
        let paired=primary.map(\.number)==alternate.map(\.number)
        var measures=[MeasureSpec]()
        for (i,bar) in primary.enumerated() {
            let barLength=bar.length
            if barLength>0 {measures.append(.init(start:start,length:barLength,meter:bar.signature))}
            var attacks=bar.attacks
            var unresolved=bar.incomplete
            if paired,bar.incomplete {
                let other=alternate[i]
                if !other.incomplete,abs(other.length-barLength)<epsilon,
                   other.attacks.count>attacks.count,Set(other.attacks.map { $0.tone.lane })==[1,2],
                   !attacks.contains(where:{ $0.begin || $0.end }),
                   !other.attacks.contains(where:{ $0.begin || $0.end }) {
                    attacks=other.attacks
                    unresolved=false
                }
            }
            if unresolved { missing.append(bar.number) }
            else if bar.review { check.append(bar.number) }
            if let layout=bar.layout,!unresolved {
                for lane in 1...2 {
                    let times=Set(attacks.filter{$0.tone.lane==lane}.map(\.time)).sorted()
                    var columns=[Double](),small=[PrintedLayout.Head]()
                    for head in layout.heads where head.lane==lane {
                        if head.small { small.append(head) }
                        else if head.x-(columns.last ?? -10)>0.35 { columns.append(head.x) }
                    }
                    guard !small.isEmpty,columns.count==times.count else { continue }
                    for (i,x) in columns.enumerated() {
                        let keys=small.filter { $0.x<x-0.5 && $0.x>max(x-7,i==0 ? -1:columns[i-1]+0.5) }
                            .map{$0.key(bar.fifths)}.filter{(21...108).contains($0)}
                        if !keys.isEmpty && keys.count<=6 {
                            graces.append(.init(time:start+times[i],lane:lane,keys:keys))
                        }
                    }
                }
            }
            for hit in attacks {
                if hit.end,let index=ties[hit.tie] {
                    notes[index].tone.length+=hit.tone.length
                    if !hit.begin { ties[hit.tie]=nil }
                } else {
                    ties[hit.tie]=hit.begin ? notes.count : nil
                    notes.append((start+hit.time,hit.tone))
                }
            }
            start+=barLength
        }
        var rows=[SheetScore.Step]()
        for note in notes.sorted(by:{ $0.start==$1.start ? $0.tone.key<$1.tone.key : $0.start<$1.start }) {
            if let last=rows.last,abs(note.start-last.time)<0.00001 {
                if let i=last.tones.firstIndex(where:{$0.key==note.tone.key}) {
                    rows[rows.count-1].tones[i].length=max(last.tones[i].length,note.tone.length)
                } else { rows[rows.count-1].tones.append(note.tone) }
            } else { rows.append(.init(time:note.start,tones:[note.tone])) }
        }
        guard !rows.isEmpty else { throw ScoreIssue("Không tìm được nốt piano. Thử Đọc nhanh hoặc nhập nốt thủ công.") }
        return SheetScore(steps:rows,reviewBars:check,missingBars:missing,graces:graces,measures:measures)
    }
}
private extension XMLElement {
    func value(_ name:String)->String { elements(forName:name).first?.stringValue ?? "" }
}

// For small straight screenshots only. Estimate the center of each faint
// horizontal stripe, suppress the gray fringe and redraw a thin continuous
// rule at reading resolution. Only the disposable OMR input is changed.
enum StaffPhoto {
    static func prepare(_ source:URL,at output:URL)throws->Bool {
        guard let input=CGImageSourceCreateWithURL(source as CFURL,nil),
              let page=CGImageSourceCreateImageAtIndex(input,0,nil) else { return false }
        let width=page.width,height=page.height
        guard width>=160,height>=120,width<=2400,height<=3200 else { return false }
        func canvas(_ w:Int,_ h:Int)->CGContext? {
            CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:0)
        }
        guard let raw=canvas(width,height),let bytes=raw.data?.assumingMemoryBound(to:UInt8.self) else { return false }
        let bounds=CGRect(x:0,y:0,width:width,height:height)
        raw.setFillColor(gray:1,alpha:1);raw.fill(bounds)
        raw.draw(page,in:bounds)
        var rows=[(mid:Double,lo:Int,hi:Int)]()
        var strength=0.0,moment=0.0
        var levels=[Int](repeating:0,count:height)
        for y in 0..<height {
            let line=bytes.advanced(by:y*width)
            var dark=0,count=0
            for x in (width/30)..<(width-width/30) where line[x]<222 {
                dark+=255-Int(line[x]);count+=1
            }
            if count>width/2 && y>height/60 && y<height-height/60 {
                strength+=Double(dark);moment+=Double(dark)*Double(y)
                levels[y]=dark/count
            } else if strength>0 {
                let center=moment/strength
                let iy=Int(center.rounded())
                let l=bytes.advanced(by:iy*width)
                var lo=width,hi=0
                for x in (width/30)..<(width-width/30) where l[x]<222 {
                    lo=min(lo,x);hi=max(hi,x)
                }
                rows.append((center,lo,hi))
                strength=0;moment=0
            }
        }
        var lines=[(mid:Double,lo:Int,hi:Int)]()
        var gaps=[Double]()
        var i=0
        while i+4<rows.count {
            let d=(rows[i+4].mid-rows[i].mid)/4
            if d>3 && d<11 && (1...3).allSatisfy({abs(rows[i+$0].mid-rows[i].mid-Double($0)*d)<0.8}) {
                lines+=rows[i...i+4];gaps.append(d);i+=5
            } else { i+=1 }
        }
        guard lines.count>=10, lines.count==rows.count else { return false }
        let spacing=gaps.sorted()[gaps.count/2].rounded()
        guard gaps.allSatisfy({abs($0-spacing)<0.8}) else { return false }
        let scale=floor(20_000_000/spacing)/1_000_000
        guard Double(width*height)*scale*scale<18_000_000 else { return false }
        try Task.checkCancellation()
        for y in 0..<height {
            let l=bytes.advanced(by:y*width)
            for x in 0..<width {
                if x<width/60 || x>=width-width/60 || y<height/60 || y>=height-height/60 { l[x]=255 }
                else if levels[y]>0 && l[x]>55 {
                    let amount=levels[y]
                    l[x]=UInt8(min(255,Int(l[x])+amount*min(90,Int(l[x])-55)/90))
                }
            }
        }
        let w=Int(Double(width)*scale),h=Int(Double(height)*scale)
        guard let clean=raw.makeImage(),let out=canvas(w,h) else { return false }
        out.interpolationQuality = .high
        out.draw(clean,in:CGRect(x:0,y:0,width:w,height:h))
        out.setFillColor(gray:0,alpha:1)
        for line in lines {
            let cy=(Double(height)-line.mid-0.5)*scale
            out.fill(CGRect(x:Double(line.lo)*scale,y:(cy-0.32*scale).rounded(),width:Double(line.hi-line.lo)*scale,height:(0.64*scale).rounded()))
        }
        guard let dest=CGImageDestinationCreateWithURL(output as CFURL,UTType.png.identifier as CFString,1,nil) else {return false}
        CGImageDestinationAddImage(dest,out.makeImage()!,nil)
        return CGImageDestinationFinalize(dest)
    }
}
