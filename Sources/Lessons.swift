import Foundation
import AudioToolbox
import CryptoKit

struct Strike: Codable, Equatable {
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
    // A guided edition may prescribe a hand but leave the finger to the solver (0).
    var printedFinger:Int? = nil
}
struct Beat {
    let time:Double
    var notes:[Strike]
    // Stable across hand filters, including staggered chords from a live take.
    var sourceStep=0
    func filtered(_ side:Int)->Beat? {
        let hits=notes.filter { $0.hand.rawValue==side }
        guard let first=hits.first else {return nil}
        return Beat(time:first.start,notes:hits,sourceStep:sourceStep)
    }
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

struct Piece:Codable {
    let title:String
    let tip:String
    // Older saved lessons contain written quarters and performed seconds but no tempo field.
    var openingBPM:Double {
        guard let written else { return 120 }
        if let bpm = written.openingBPM, bpm.isFinite && bpm > 0 { return bpm }
        guard let first = notes.first, let origin = written.positions.first else { return 120 }
        for (note, position) in zip(notes, written.positions) where note.start > first.start && position.lowerBound > origin.lowerBound {
            return 60 * (position.lowerBound - origin.lowerBound) / (note.start - first.start)
        }
        let seconds = first.end - first.start
        return seconds > 0 && !origin.isEmpty ? 60 * (origin.upperBound - origin.lowerBound) / seconds : 120
    }
    var notes:[Strike]
    var pedals:[Event] = []
    var flexible = false
    var analysisKey:String?
    var markings=Markings()
    var written:WrittenTime?
    var chords:[String]=[]
    var sections:[SongSection]=[]
    var preferSharps=false
    var catalogID:String?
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
        let groups=Fingering.clusters(notes).enumerated().map { index,row in
            Beat(time:notes[row[0]].start,notes:row.map{ notes[$0] },sourceStep:index)
        }
        return hand==0 ? groups : groups.compactMap{$0.filtered(hand)}
    }
    static func from(_ events:[Event],title:String,printedStaves:Bool=false) throws -> Piece {
        let pedal=events.filter{$0.key == -1}
        let input=events.map{MPEvent(time:$0.time,key:Int32(clamping:$0.key),
                                     value:Int32(clamping:$0.value),lane:Int32(clamping:$0.lane))}
        var result=Array(repeating:MPNote(),count:input.count)
        let count=mpPair(input,Int32(input.count),printedStaves,&result)
        guard count>=0 else {throw StudyError.unsupported}
        guard count>0 else {throw StudyError.empty}
        let hits=result.prefix(Int(count)).map {
            Strike(key:Int($0.key),velocity:Int($0.velocity),start:$0.start,end:$0.end,
                   lane:Int($0.lane),printedHand:PianoHand(rawValue:Int($0.printed)))
        }
        // Match a recording to its exported 1 ms MIDI timeline without storing the performance.
        let signature=hits.map { "\($0.key)@\(Int64(($0.start*1000).rounded()))" }.joined(separator:",")
        let digest=SHA256.hash(data:Data(signature.utf8)).map{String(format:"%02x",$0)}.joined()
        return Piece(title:title,tip:"Tập từng cụm nốt trước khi ghép cả câu.",notes:Fingering.analyze(hits),pedals:pedal,analysisKey:"hands.v1."+digest)
    }
    static func load(_ url:URL,trebleFirst:Bool?=nil,pickup:Double=0) throws -> Piece {
        var seq: MusicSequence?
        guard NewMusicSequence(&seq)==noErr, let seq else { throw StudyError.unsupported }
        defer { DisposeMusicSequence(seq) }
        guard MusicSequenceFileLoad(seq,url as CFURL,.midiType,[])==noErr else { throw StudyError.unsupported }
        var count:UInt32=0
        MusicSequenceGetTrackCount(seq,&count)
        var trackEnd=0.0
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
            var length=0.0,bytes=UInt32(MemoryLayout<Double>.size)
            if MusicTrackGetProperty(track,kSequenceTrackProperty_TrackLength,&length,&bytes)==noErr,
               length.isFinite {trackEnd=max(trackEnd,length)}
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
        var piece=try from(events.sorted { $0.time==$1.time ? $0.value<$1.value : $0.time<$1.time },
                        title:url.deletingPathExtension().lastPathComponent,printedStaves:trebleFirst != nil)
        piece.written=try WrittenTime.midi(seq,notes:piece.notes,pickup:pickup,end:trackEnd)
        return piece
    }
}

// Transcribed from Luyen-ngon-8-quang-OMR.png. The two passes have the
// same bass and cadence but different right-hand patterns. Fingers are hints.
private func octaveExercise() -> Piece {
    let first = [
        ([84,72,74,72], [5,1,2,1]), ([76,72,77,72], [3,1,4,1]),
        ([79,72,81,72], [4,1,5,1]), ([83,72,84,72], [5,1,5,1]),
        ([83,71,72,71], [5,1,2,1]), ([76,72,77,72], [3,1,4,1]),
        ([77,71,79,71], [4,1,5,1]), ([81,71,83,71], [5,1,5,1]),
        ([81,69,71,69], [5,1,2,1]), ([72,69,74,69], [3,1,4,1]),
        ([76,69,77,69], [4,1,5,1]), ([79,69,81,69], [5,1,5,1])
    ]
    let second = [
        ([72,84,83,84], [1,5,4,5]), ([81,84,77,84], [3,5,2,5]),
        ([77,84,76,84], [2,5,1,5]), ([74,84,72,84], [1,5,1,5]),
        ([71,83,81,83], [1,5,4,5]), ([79,83,77,83], [3,5,2,5]),
        ([76,83,74,83], [2,5,1,5]), ([72,81,71,81], [1,5,1,5]),
        ([69,81,79,81], [1,5,4,5]), ([77,81,76,81], [3,5,2,5]),
        ([74,81,72,81], [2,5,1,5]), ([71,81,69,81], [1,5,1,5])
    ]
    let bass=[45,50,43,48,41,50]
    var notes=[Strike](),positions=[Range<Double>]()
    var ties=[Int:Int]()
    func add(_ hand:PianoHand,_ key:Int,_ finger:Int,_ beat:Int,_ length:Int) {
        let start=Double(beat),stop=Double(beat+length)
        // Preserve the printed half tied to a quarter as one held G sharp.
        if length==3 { ties[notes.count]=2*Notation.q }
        positions.append(start..<stop)
        notes.append(Strike(key:key,velocity:hand == .left ? 62:78,
                            start:start/3,end:stop/3,finger:finger,hand:hand,id:notes.count))
    }
    for (pass,pattern) in [first,second].enumerated() {
        let start=pass*60
        for (bar,row) in pattern.enumerated() {
            let root=bass[bar/2]
            for i in 0..<4 {
                let beat=start+4*bar+i
                if i==0 { add(.left,root,5,beat,2) }
                if i==2 { add(.left,root+7,1,beat,2) }
                add(.right,row.0[i],row.1[i],beat,1)
            }
        }
        add(.left,40,5,start+48,4)
        add(.right,81,5,start+48,2)
        add(.right,80,4,start+50,1)
        add(.right,78,3,start+51,1)
        add(.left,47,1,start+52,4)
        add(.right,80,4,start+52,3)
        add(.right,81,5,start+55,1)
        add(.left,45,2,start+56,4)
        add(.right,81,5,start+56,4)
    }
    var written=WrittenTime.regular(positions)
    written.openingBPM=180
    written.tieAfterTicks=ties
    return Piece(title:"Luyện ngón 8 quãng",
                 tip:"Tập ở 50% (90 BPM). Giữ Sol♯ đủ 3 phách ở ô 14 và 29. Tốc độ gốc 180 BPM.",
                 notes:notes,written:written,
                 sections:[SongSection(id:0,name:"Phần 1 · Ô 1–15"),SongSection(id:15,name:"Phần 2 · Ô 16–30")],
                 preferSharps:true)
}

let lessons:[Piece] = {
    func exercise(_ title:String,_ tip:String,_ rows:[[Int]],_ fingers:[[Int]],_ beat:Double,flex:Bool=false)->Piece {
        var notes=[Strike]()
        for (i,row) in rows.enumerated() {
            for (j,k) in row.enumerated() {
                notes.append(Strike(key:k,velocity:k<60 ? 64 : 79,start:Double(i)*beat,end:(Double(i)+0.82)*beat,finger:fingers[i][j],hand:k<60 ? .left : .right,id:notes.count))
            }
        }
        let positions=notes.map { n -> Range<Double> in
            let start=(n.start/beat).rounded()
            return start..<(start+1)
        }
        var written = WrittenTime.regular(positions)
        written.openingBPM = 60 / beat
        return Piece(title:title,tip:tip,notes:notes,flexible:flex,written:written)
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
        exercise("Đệm rải hai tay","Tay trái đánh phách đầu. Tay phải rải ba nốt tiếp theo.",(0..<4).flatMap{ i in ([bass[i]]+chords[i]).map{[$0]} },(0..<4).flatMap{ i in ([[1,4,3,5][i]]+fingers[i]).map{[$0]} },0.62),
        octaveExercise()
    ]
}()

struct Passage {
    let piece:Piece
    private(set) var beats:[Beat]
    private(set) var notation:Notation
    private(set) var hand=0
    private(set) var first=0
    private(set) var last:Int
    var speed=1.0
    var loop=false
    // Keep A–B on the two-hand timeline. The solo part can enter late or
    // rest across a boundary, so visible step numbers alone lose information.
    let full:[Beat]
    let fullNotation:Notation
    private var fullBars:[Int] {fullNotation.stepBar}
    private(set) var selection:Range<Int>

    mutating func markStart(at step:Int) {
        guard (first...last).contains(step) else {return}
        first=step
        selection=beats[step].sourceStep..<selection.upperBound
    }
    mutating func markEnd(at step:Int) {
        guard (first...last).contains(step) else {return}
        last=step
        let next=step+1<beats.count ? beats[step+1].sourceStep : full.count
        selection=selection.lowerBound..<min(next,selection.upperBound)
    }
    private func range(for section:SongSection)->Range<Int>? {
        let end=piece.sections.first{$0.id>section.id}?.id ?? notation.bars.count
        guard let start=fullBars.firstIndex(where:{$0>=section.id}),fullBars[start]<end else {return nil}
        return start..<(fullBars.firstIndex(where:{$0>=end}) ?? full.count)
    }
    mutating func selectBar(_ bar:Int)->Bool {
        guard let firstBar=fullBars.firstIndex(of:bar),let lastBar=fullBars.lastIndex(of:bar),
              let start=notation.stepBar.firstIndex(of:bar),let end=notation.stepBar.lastIndex(of:bar) else {return false}
        selection=firstBar..<(lastBar+1)
        first=start
        last=end
        return true
    }
    func canSelect(_ section:SongSection)->Bool {
        guard let range=range(for:section) else {return false}
        return beats.contains{range.contains($0.sourceStep)}
    }
    mutating func selectSection(_ section:SongSection?) {
        guard let section else {
            selection=full.indices
            first=0
            last=beats.count-1
            return
        }
        guard let range=range(for:section),
              let start=beats.firstIndex(where:{range.contains($0.sourceStep)}),
              let end=beats.lastIndex(where:{range.contains($0.sourceStep)}) else {return}
        selection=range
        first=start
        last=end
    }
    func chordCue(at step:Int)->String? {
        guard step>=first, step<=last, notation.stepBar.indices.contains(step) else {return nil}
        let bar=notation.stepBar[step], labels=piece.chords
        guard labels.indices.contains(bar) else {return nil}
        let next=bar+1
        if next<=notation.stepBar[last], labels.indices.contains(next), labels[next] != labels[bar] {
            return labels[bar]+" → "+labels[next]
        }
        return labels[bar]
    }
    init(_ piece:Piece) {
        self.piece=piece
        full=piece.beats(hand:0)
        beats=full
        notation=Notation(piece,beats)
        fullNotation=notation
        selection=full.indices
        last=beats.count-1
    }
    func canFilter(_ side:Int)->Bool {
        side==0 || full[selection].contains{beat in beat.notes.contains{$0.hand.rawValue==side}}
    }
    mutating func filter(_ side:Int) {
        guard side != hand else {return}
        let sequence=side==0 ? full : full.compactMap{$0.filtered(side)}
        guard let start=sequence.firstIndex(where:{selection.contains($0.sourceStep)}),
              let end=sequence.lastIndex(where:{selection.contains($0.sourceStep)}) else {return}
        hand=side
        beats=sequence
        notation=Notation(piece,beats)
        first=start
        last=end
    }
    mutating func edited(_ new:Piece) {
        // Finger and hand edits change assignments, never the attack timeline.
        var updated=Passage(new)
        updated.speed=speed
        updated.loop=loop
        if updated.full.count==full.count {
            updated.selection=selection
            updated.first=selection.lowerBound
            updated.last=selection.upperBound-1
        }
        updated.filter(hand)
        self=updated
    }
    func clip(lead:Double=0) -> Clip {
        let aligned=selection != full.indices || !piece.sections.isEmpty
        let start=aligned ? full[selection.lowerBound].time : beats[first].time
        let stop=selection.upperBound<full.count ? full[selection.upperBound].time : Double.infinity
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
            groups.append(Beat(time:adjusted(beat.time),notes:notes,sourceStep:beat.sourceStep))
        }
        // B includes the rest after its last note, up to the next onset.
        // At the end of a piece there is no following onset to use.
        if stop.isFinite { end=adjusted(stop) }
        else if aligned && hand != 0, let tail=piece.notes.lazy.map(\.end).max() {
            end=max(end,adjusted(tail))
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
        if sustain { events.append(Event(time:max(end,events.last?.time ?? 0),key:-1,value:0)) }
        events.sort { $0.time == $1.time ? $0.key < $1.key : $0.time < $1.time }
        return Clip(groups:groups,events:events,duration:max(end,events.last?.time ?? 0))
    }
}
struct Clip {
    let groups:[Beat]
    let events:[Event]
    let duration:Double
}
