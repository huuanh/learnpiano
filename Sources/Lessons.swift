import Foundation
import AudioToolbox
import CryptoKit

struct Strike: Equatable {
    let key:Int
    let velocity:Int
    var start:Double
    var end:Double
    var finger:Int? = nil
    var hand:PianoHand = .right
    var lane:Int = 0
    var id:Int = 0
    var review=false
    var printedHand:PianoHand? = nil
}
struct Beat {
    let time:Double
    var notes:[Strike]
    var keys:[Int] { notes.map(\.key).sorted() }
    var symbol:String {
        let name=chord(Set(keys))
        return name.contains("nốt") ? keys.map(noteName).joined(separator:" ") : name
    }
    var ordered:[Strike] { notes.sorted { $0.key<$1.key } }
    var review:Bool { notes.contains(where:{$0.review}) }
    var fingering:String {
        guard notes.contains(where:{$0.finger != nil}) else { return "" }
        return ordered.map { $0.finger.map(String.init) ?? "–" }.joined(separator:" · ")
    }
    var guidance:String {
        PianoHand.allCases.compactMap { side -> String? in
            let row=ordered.filter { $0.hand==side }
            guard !row.isEmpty else { return nil }
            return side.label+"  "+row.map { $0.finger.map(String.init) ?? "–" }.joined(separator:" · ")
        }.joined(separator:"     ")
    }
}
enum StudyError: LocalizedError {
    case empty, unsupported, movie(String)
    var errorDescription:String? {
        switch self {
        case .empty: return "Chưa có nốt piano. Hãy thu một đoạn hoặc chọn bài khác."
        case .unsupported: return "Không đọc được bài MIDI. Chọn tệp MIDI có nốt trong dải A0–C8."
        case .movie(let text): return text
        }
    }
}

struct Piece {
    let title:String
    let tip:String
    var notes:[Strike]
    var pedals:[Event] = []
    var flexible = false
    var analysisKey:String?
    var markings=Markings()
    var automatic:Bool { analysisKey != nil }
    mutating func arrange(_ changes:Markings) {
        guard automatic else { return }
        markings=changes
        notes=Fingering.analyze(notes,changes)
    }
    func saveEdits() {
        guard let key=analysisKey else { return }
        if markings==Markings() { UserDefaults.standard.removeObject(forKey:key) }
        else { UserDefaults.standard.set(try? JSONEncoder().encode(markings),forKey:key) }
    }
    func restored() -> Piece {
        guard let key=analysisKey,let data=UserDefaults.standard.data(forKey:key),
              let saved=try? JSONDecoder().decode(Markings.self,from:data) else { return self }
        var result=self
        result.arrange(saved)
        return result
    }
    func beats(hand:Int) -> [Beat] {
        let groups=Fingering.clusters(notes).map { row in
            Beat(time:notes[row[0]].start,notes:row.map{ notes[$0] })
        }
        if hand==0 { return groups }
        return groups.compactMap { group in
            let hits=group.notes.filter { $0.hand.rawValue==hand }
            guard let first=hits.first else { return nil }
            return Beat(time:first.start,notes:hits)
        }
    }
    static func from(_ events:[Event],title:String,printedStaves:Bool=false) throws -> Piece {
        var hits=[Strike](), down=[Int:Event]()
        var pedal=[Event]()
        func close(_ key:Int,_ at:Double) {
            guard let e=down.removeValue(forKey:key) else { return }
            hits.append(Strike(key:key,velocity:e.value,start:e.time,end:max(e.time+0.015,at),lane:e.lane,
                               printedHand:printedStaves ? (e.lane==2 ? .left : .right) : nil))
        }
        for e in events {
            if e.key == -1 { pedal.append(e); continue }
            guard (21...108).contains(e.key) else { throw StudyError.unsupported }
            close(e.key,e.time)
            if e.value>0 { down[e.key]=e }
        }
        for k in Array(down.keys) { close(k,(events.last?.time ?? 0)+0.3) }
        guard !hits.isEmpty else { throw StudyError.empty }
        hits.sort { $0.start == $1.start ? $0.key<$1.key : $0.start<$1.start }
        // Match a recording to its exported 1 ms MIDI timeline without storing the performance.
        let signature=hits.map { "\($0.key)@\(Int64(($0.start*1000).rounded()))" }.joined(separator:",")
        let digest=SHA256.hash(data:Data(signature.utf8)).map{String(format:"%02x",$0)}.joined()
        return Piece(title:title,tip:"Tập từng cụm nốt trước khi ghép cả câu.",notes:Fingering.analyze(hits),pedals:pedal,analysisKey:"hands.v1."+digest)
    }
    static func load(_ url:URL,trebleFirst:Bool?=nil) throws -> Piece {
        var seq: MusicSequence?
        guard NewMusicSequence(&seq)==noErr, let seq else { throw StudyError.unsupported }
        defer { DisposeMusicSequence(seq) }
        guard MusicSequenceFileLoad(seq,url as CFURL,.midiType,[])==noErr else { throw StudyError.unsupported }
        var count:UInt32=0
        MusicSequenceGetTrackCount(seq,&count)
        var events=[Event]()
        func seconds(_ beat:Double) throws -> Double {
            var sec=0.0
            guard MusicSequenceGetSecondsForBeats(seq,beat,&sec)==noErr, sec.isFinite, sec>=0 else { throw StudyError.unsupported }
            return sec
        }
        for i in 0..<count {
            var track:MusicTrack?, iterator:MusicEventIterator?
            guard MusicSequenceGetIndTrack(seq,i,&track)==noErr,let track,
                  NewMusicEventIterator(track,&iterator)==noErr,let iterator else { continue }
            defer { DisposeMusicEventIterator(iterator) }
            var more:DarwinBoolean=false
            while MusicEventIteratorHasCurrentEvent(iterator,&more)==noErr && more.boolValue {
                var type:MusicEventType=0,size:UInt32=0, beat=0.0
                var data:UnsafeRawPointer?
                guard MusicEventIteratorGetEventInfo(iterator,&beat,&type,&data,&size)==noErr,let data else { break }
                if type==kMusicEventType_MIDINoteMessage && size>=MemoryLayout<MIDINoteMessage>.size {
                    let n=data.loadUnaligned(as:MIDINoteMessage.self)
                    if n.channel != 9 && n.velocity>0 && n.velocity<=127 {
                        events.append(Event(time:try seconds(beat),key:Int(n.note),value:Int(n.velocity),lane:Int(i)*16+Int(n.channel)))
                        events.append(Event(time:try seconds(beat+Double(n.duration)),key:Int(n.note),value:0))
                    }
                } else if type==kMusicEventType_MIDIChannelMessage && size>=MemoryLayout<MIDIChannelMessage>.size {
                    let cc=data.loadUnaligned(as:MIDIChannelMessage.self)
                    if cc.status & 0xf0 == 0xb0 && cc.data1==64 && cc.data2<=127 {
                        events.append(Event(time:try seconds(beat),key:-1,value:Int(cc.data2)))
                    }
                }
                if MusicEventIteratorNextEvent(iterator) != noErr { break }
            }
        }
        // Only bundled editions with verified staff order set trebleFirst.
        // Imported MIDI and live recordings still use the automatic solver.
        if let trebleFirst {
            let lanes=Set(events.filter{$0.key>=0 && $0.value>0}.map(\.lane)).sorted()
            guard lanes.count==2 else { throw StudyError.unsupported }
            let right=lanes[trebleFirst ? 0:1]
            for i in events.indices where events[i].key>=0 && events[i].value>0 {
                events[i].lane=events[i].lane==right ? 1:2
            }
        }
        return try from(events.sorted { $0.time==$1.time ? $0.value<$1.value : $0.time<$1.time },
                        title:url.deletingPathExtension().lastPathComponent,printedStaves:trebleFirst != nil)
    }
}

let lessons:[Piece] = {
    func exercise(_ title:String,_ tip:String,_ rows:[[Int]],_ fingers:[[Int]],_ beat:Double,flex:Bool=false)->Piece {
        var notes=[Strike]()
        for (i,row) in rows.enumerated() {
            for (j,k) in row.enumerated() {
                notes.append(Strike(key:k,velocity:k<60 ? 64 : 79,start:Double(i)*beat,end:(Double(i)+0.82)*beat,finger:fingers[i][j],hand:k<60 ? .left : .right,id:notes.count))
            }
        }
        return Piece(title:title,tip:tip,notes:notes,flexible:flex)
    }
    func line(_ title:String,_ tip:String,_ keys:[Int],_ fingers:[Int],_ beat:Double)->Piece {
        exercise(title,tip,keys.map{[$0]},fingers.map{[$0]},beat)
    }
    let chords = [[60,64,67],[62,67,71],[60,64,69],[60,65,69]]
    let fingers = [[1,3,5],[1,3,5],[1,2,5],[1,3,5]]
    let bass = [48,43,45,41]
    return [
        exercise("Vòng hợp âm C · G · Am · F","Tay phải bấm ba phím cùng lúc. Thả tay trước khi đổi hợp âm.",chords,fingers,1.65,flex:true),
        line("Năm ngón tay phải","Đặt ngón cái lên Đô giữa. Giữ cổ tay thả lỏng.",[60,62,64,65,67,65,64,62,60],[1,2,3,4,5,4,3,2,1],0.8),
        line("Năm ngón tay trái","Ngón út đặt trên Đô thấp. Đánh đều và nhẹ.",[48,50,52,53,55,53,52,50,48],[5,4,3,2,1,2,3,4,5],0.8),
        line("Gam Đô trưởng","Luồn ngón cái sau Mi khi đi lên. Khi đi xuống, vắt ngón 3 qua ngón cái.",[60,62,64,65,67,69,71,72,71,69,67,65,64,62,60],[1,2,3,1,2,3,4,5,4,3,2,1,3,2,1],0.58),
        line("Rải hợp âm tay phải","Chơi từng nốt từ thấp lên cao, quay về nốt giữa rồi đổi hợp âm.",chords.flatMap{$0+[$0[1]]},fingers.flatMap{$0+[$0[1]]},0.52),
        exercise("Đệm hợp âm hai tay","Tay trái đánh nốt trầm. Tay phải bấm hợp âm cùng lúc.",(0..<4).map{[bass[$0]]+chords[$0]},(0..<4).map{[[1,4,3,5][$0]]+fingers[$0]},2.0),
        exercise("Đệm rải hai tay","Tay trái đánh phách đầu. Tay phải rải ba nốt tiếp theo.",(0..<4).flatMap{ i in ([bass[i]]+chords[i]).map{[$0]} },(0..<4).flatMap{ i in ([[1,4,3,5][i]]+fingers[i]).map{[$0]} },0.62)
    ]
}()

struct Passage {
    var piece:Piece
    var beats:[Beat]
    var hand=0
    var first=0
    var last:Int
    var speed=1.0
    var loop=false
    init(_ piece:Piece) {
        self.piece=piece
        beats=piece.beats(hand:0)
        last=beats.count-1
    }
    mutating func filter(_ side:Int) {
        let sequence=piece.beats(hand:side)
        guard !sequence.isEmpty else { return }
        hand=side
        beats=sequence
        first=0
        last=beats.count-1
    }
    mutating func edited(_ new:Piece) {
        let start=beats[first].notes.first!.id, end=beats[last].notes.last!.id
        let full=first==0 && last==beats.count-1
        piece=new
        beats=new.beats(hand:hand)
        if beats.isEmpty { hand=0; beats=new.beats(hand:0) }
        first=full ? 0 : (beats.firstIndex{ $0.notes.last!.id>=start } ?? beats.count-1)
        last=full ? beats.count-1 : max(first,beats.lastIndex{ $0.notes.first!.id<=end } ?? first)
    }
    func clip(lead:Double=0) -> Clip {
        let start=beats[first].time
        let stop=last+1<beats.count ? beats[last+1].time : Double.infinity
        func adjusted(_ t:Double)->Double { lead+(t-start)/speed }
        var groups=[Beat]()
        var events=[Event]()
        var end=0.0
        for beat in beats[first...last] {
            let notes=beat.notes.map { hit in
                var note=hit
                note.start=adjusted(hit.start)
                note.end=adjusted(min(hit.end,stop))
                return note
            }
            for hit in notes {
                events += [Event(time:hit.start,key:hit.key,value:hit.velocity),Event(time:hit.end,key:hit.key,value:0)]
                end=max(end,hit.end)
            }
            groups.append(Beat(time:adjusted(beat.time),notes:notes))
        }
        var sustain=false
        for p in piece.pedals where p.time<stop {
            if p.time<start { sustain=p.value>=64; continue }
            if adjusted(p.time)>end && !sustain { break }
            events.append(Event(time:adjusted(p.time),key:-1,value:p.value))
            sustain=p.value>=64
        }
        if piece.pedals.last(where:{$0.time<start}).map({$0.value>=64})==true {
            events.insert(Event(time:lead,key:-1,value:127),at:0)
        }
        if sustain { events.append(Event(time:end,key:-1,value:0)) }
        events.sort { $0.time == $1.time ? $0.key < $1.key : $0.time < $1.time }
        return Clip(groups:groups,events:events,duration:max(end,events.last?.time ?? 0))
    }
}
struct Clip {
    let groups:[Beat]
    let events:[Event]
    let duration:Double
}
