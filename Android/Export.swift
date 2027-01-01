import Foundation
import AVFoundation

// Reuse the same quantization, hand assignments and fingering as the Apple app.
@main struct Export {
    // Preserve the Apple engraving clock even for pickups, ties and tempo changes.
    static func writeScore(_ piece:Piece,_ score:Notation,to file:URL) throws {
        func fields(_ values:[Int])->String { values.map(String.init).joined(separator:" ") }
        var rows=[fields([piece.preferSharps ? 1:0,score.estimated ? 1:0]+score.stepTick)]
        for bar in score.bars {
            let chord=piece.chords.indices.contains(bar.index) ? piece.chords[bar.index]:""
            let meter=bar.meter
            let info=[meter.count,meter.unit,bar.length,meter.group,Int(bar.width),bar.sharps ? 1:0]
            rows.append("B "+fields(info)+"\t"+chord+"\t"+fields(bar.columns))
            for m in bar.marks {
                let v=m.value
                let time=[m.tick,m.end,v.base,v.dots,v.flags,v.triplet ? 1:0]
                let style=[m.hand.rawValue,m.step ?? -1,m.tieIn ? 1:0,m.tieOut ? 1:0,m.fullRest ? 1:0,m.voice]
                rows.append(fields(time+style+m.keys))
            }
        }
        try rows.joined(separator:"\n").write(to:file,atomically:true,encoding:.utf8)
    }
    static func main() throws {
        let out=URL(fileURLWithPath:".cache/android/assets",isDirectory:true)
        let folder=URL(fileURLWithPath:"Songbook")
        var titles=[String](),count=0
        func write(_ piece:Piece,_ id:String,_ level:Int,_ artist:String,_ category:String,_ edition:String) throws {
            let p=Passage(piece)
            try writeScore(piece,p.notation,to:out.appendingPathComponent(id+".score"))
            var rows=[String]()
            for (i,b) in p.full.enumerated() {
                let notes=b.notes.map { n -> String in
                    let base=[n.key,n.velocity,Int((n.end*1000).rounded()),n.hand.rawValue,n.finger ?? 0,Int((n.start*1000).rounded())].map{String($0)}.joined(separator:",")
                    let raw=[String(n.start),String(n.end),String(n.lane),String(n.printedHand?.rawValue ?? 0),String(n.printedFinger ?? -1)]
                    return base+","+raw.joined(separator:",")
                }
                rows.append(([String(Int((b.time*1000).rounded())),String(p.notation.stepBar[i]+1)]+notes).joined(separator:" "))
            }
            try rows.joined(separator:"\n").write(to:out.appendingPathComponent(id+".txt"),atomically:true,encoding:.utf8)
            titles.append([id,String(level),piece.title,artist,category,edition,piece.tip,piece.flexible ? "1":"0",String(piece.openingBPM)].map{$0.replacingOccurrences(of:"\t",with:" ").replacingOccurrences(of:"\n",with:" ")}.joined(separator:"\t"))
        }
        for song in StudySong.catalog(in:folder) {
            let piece=try song.load(in:folder)
            try write(piece,song.id,song.level,song.artist,song.genre.rawValue,song.edition)
            count+=piece.notes.count
        }
        print(titles.count,"songs",count,"notes")
        precondition(titles.count==91 && count==30535)
        for (i,piece) in lessons.enumerated() {
            try write(piece,"drill-\(i)",0,"Mây Piano","Luyện ngón","Bài \(i+1)")
        }
        let workbook = URL(fileURLWithPath:"PianoThayMinh", isDirectory:true)
        let exercises = try WorkbookExercise.catalog(in:workbook).filter { $0.referenceOnly != true }
        precondition(exercises.count == 69 && Set(exercises.map(\.id)).count == exercises.count)
        for exercise in exercises {
            try write(exercise.piece(in:workbook), exercise.id, 0, "Piano thầy Minh", "Piano thầy Minh", exercise.lesson)
        }
        try titles.joined(separator:"\n").write(to:out.appendingPathComponent("catalog.tsv"),atomically:true,encoding:.utf8)
        let url=out.appendingPathComponent("grand.pcm")
        var bank=Data()
        for root in 0..<30 {
            let key=21+root*3
            let name=["A","C","Ds","Fs"][root%4]+String(key/12-1)
            for v in [5,10,15] {
                let f=try AVAudioFile(forReading:URL(fileURLWithPath:"Mobile/Piano/\(name)v\(v).mp3"),commonFormat:.pcmFormatInt16,interleaved:true)
                precondition(f.processingFormat.sampleRate==44100 && f.processingFormat.channelCount==2)
                let b=AVAudioPCMBuffer(pcmFormat:f.processingFormat,frameCapacity:264600)!
                try f.read(into:b)
                var size=b.frameLength.littleEndian
                precondition(size>4096)
                withUnsafeBytes(of:&size){bank.append(contentsOf:$0)}
                bank.append(Data(bytes:b.audioBufferList.pointee.mBuffers.mData!,count:Int(size)*4))
            }
        }
        try bank.write(to:url,options:.atomic)
        print("90 stereo samples",bank.count,"bytes")
    }
}
