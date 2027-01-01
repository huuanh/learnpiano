import Foundation

// Times are in quarter notes. Keep individual durations for voices sustained
// across several steps. The editable text shows one token per attack.
struct SheetScore:Codable {
    struct Tone:Codable {
        var key:Int
        var length:Double
        var lane:Int
    }
    struct Step:Codable {
        var time:Double
        var tones:[Tone]
    }
    struct Grace:Codable {
        var time:Double
        let lane:Int
        let keys:[Int]
    }
    var steps:[Step]
    var bpm=80
    var reviewBars:[String]?
    var missingBars:[String]?
    var graces:[Grace]?
    var playGraces:Bool?
    var measures:[MeasureSpec]?
    var text:String {
        steps.map { row in row.tones.map{ noteName($0.key) }.joined(separator:"+") }.joined(separator:"  ")
    }
    private static func pitch(_ token:String)->Int? {
        var name=token.replacingOccurrences(of:"♯",with:"#").replacingOccurrences(of:"♭",with:"b").uppercased()
        guard let digit=name.last,let octave=Int(String(digit)),(0...8).contains(octave) else { return nil }
        name.removeLast()
        let change=name.last=="#" ? 1 : name.count>1 && name.last=="B" ? -1 : 0
        if change != 0 { name.removeLast() }
        let aliases=["C","D","E","F","G","A","B"]
        let plain=["ĐÔ","RÊ","MI","FA","SOL","LA","SI"]
        guard let i=aliases.firstIndex(of:name) ?? plain.firstIndex(of:name) else { return nil }
        let key=(octave+1)*12+[0,2,4,5,7,9,11][i]+change
        return (21...108).contains(key) ? key : nil
    }
    static func edit(_ text:String,bpm:Int,original:SheetScore?=nil) throws ->SheetScore {
        let words=text.split(whereSeparator:{$0.isWhitespace || $0=="|" || $0==","})
        guard !words.isEmpty else { throw ScoreIssue("Nhập ít nhất một nốt để bắt đầu.") }
        var rows=[Step]()
        let sameCount=original?.steps.count==words.count
        for (i,word) in words.enumerated() {
            let old=sameCount ? original?.steps[i] : nil
            var tones=[Tone]()
            for part in word.split(separator:"+",omittingEmptySubsequences:false) {
                guard let key=pitch(String(part)), !tones.contains(where:{$0.key==key}) else {
                    throw ScoreIssue("Kiểm tra bước \(i+1) — \(word). Dùng tên nốt kèm quãng tám từ A0 đến C8.")
                }
                let previous=old?.tones.first(where:{$0.key==key}) ?? old?.tones.dropFirst(tones.count).first
                tones.append(Tone(key:key,length:previous?.length ?? 0.88,lane:previous?.lane ?? 0))
            }
            rows.append(Step(time:old?.time ?? Double(i),tones:tones))
        }
        return SheetScore(steps:rows,bpm:bpm,reviewBars:original?.reviewBars,missingBars:original?.missingBars,
                          graces:sameCount ? original?.graces : nil,playGraces:sameCount ? original?.playGraces : nil,
                          measures:sameCount ? original?.measures:nil)
    }
    func piece(_ title:String)throws->Piece {
        var events=[Event]()
        let seconds=60.0/Double(max(1,bpm))
        for row in steps {
            for tone in row.tones {
                events.append(Event(time:row.time*seconds,key:tone.key,value:76,lane:tone.lane))
                events.append(Event(time:(row.time+tone.length)*seconds,key:tone.key,value:0))
            }
        }
        if playGraces==true {
            for group in graces ?? [] where !group.keys.isEmpty {
                let anchor=group.time*seconds
                let previous=steps.last(where:{$0.time<group.time-0.00001})?.time ?? 0
                let spacing=min(0.075,(group.time-previous)*seconds*0.75/Double(group.keys.count))
                guard spacing>=0.025 else { continue }
                for (index,key) in group.keys.enumerated() {
                    let t=anchor-Double(group.keys.count-index)*spacing
                    // Don't interrupt a sustained key in either voice.
                    if steps.contains(where:{ row in
                        row.time*seconds<=t && row.tones.contains(where:{ tone in
                            tone.key==key && (row.time+tone.length)*seconds>t
                        })
                    }) { continue }
                    events.append(Event(time:t,key:key,value:58,lane:group.lane))
                    events.append(Event(time:t+spacing*0.85,key:key,value:0))
                }
            }
        }
        events.sort { $0.time==$1.time ? $0.value<$1.value : $0.time<$1.time }
        let lanes=Set(events.lazy.filter{$0.value>0}.map(\.lane))
        var piece=try Piece.from(events,title:title,printedStaves:lanes==[1,2])
        let positions=piece.notes.map { note -> Range<Double> in
            let start=note.start/seconds
            let end=note.end/seconds
            return start..<(measures==nil && abs(end-start-0.88)<0.001 ? start+1:end)
        }
        if let measures,!measures.isEmpty {piece.written=WrittenTime(positions:positions,measures:measures)}
        else {piece.written = .regular(positions,estimated:true)}
        piece.written?.openingBPM = Double(max(1, bpm))
        return piece
    }
}

extension ScoreLibrary {
    func saved(_ item:ScoreFile)throws->SheetScore? {
        let url=folder(item).appending(path:"notes.json")
        guard FileManager.default.fileExists(atPath:url.path) else { return nil }
        return try JSONDecoder().decode(SheetScore.self,from:Data(contentsOf:url))
    }
    func save(_ score:SheetScore,for item:ScoreFile)throws {
        try JSONEncoder().encode(score).write(to:folder(item).appending(path:"notes.json"),options:.atomic)
    }
}
