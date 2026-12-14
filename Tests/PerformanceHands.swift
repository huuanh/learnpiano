import Foundation

func checkPerformanceHands() throws {
    // Feed timestamps from the device while delivering callbacks in one UI tick.
    let studio=Studio()
    studio.record()
    studio.fixedTime=studio.started+1
    for i in 0..<3 {
        let at=studio.started+Double(i)*0.055
        studio.press(60+i,75,alreadySent:true,midiTime:at)
        studio.press(60+i,0,alreadySent:true,midiTime:at+0.042)
    }
    studio.stop()
    precondition(abs(studio.take[4].time-studio.take[0].time-0.11)<0.00001)
    // A run with overlapping releases must stay melodic at every tempo.
    for interval in [0.043,0.055,0.064,0.075,0.100,0.122] {
        let reference=lessons[3].notes
        var raw=reference
        for i in raw.indices {
            raw[i].finger=nil
            raw[i].start=Double(i)*interval
            raw[i].end=raw[i].start+interval*1.35
        }
        let result=Fingering.analyze(raw)
        precondition(Fingering.clusters(raw).count==raw.count)
        precondition(result.map(\.finger)==reference.map(\.finger) && result.allSatisfy{$0.hand == .right})
    }
    // Staggered attacks, physically held together. Check the hand boundary and
    // direction, but don't prescribe a single fingering for these voicings.
    let voicings:[([Int],Int)]=[
        ([48,55,60,64,67,71],2),([41,48,53,57,60,64],2),([43,50,59,62,65,69],2),
        ([45,52,55,60,64,67,71],3),([48,52,55,59,62,65,69,72],4),
        ([48,55,59,62,64,67,71],3),([48,52,55,60,64,67,72],3),([48,55,60,64,67,70,74],3)]
    for (keys,split) in voicings {
        let raw=keys.enumerated().map { Strike(key:$1,velocity:80,start:Double($0)*0.015,end:0.6) }
        let result=Fingering.analyze(raw)
        precondition(Fingering.clusters(raw).count==1)
        for (i,n) in result.enumerated() {
            precondition(n.hand == (i<split ? .left : .right) && n.finger != nil)
            if i>0 && i != split {
                let prev=result[i-1].finger!
                precondition(i<split ? prev>n.finger! : prev<n.finger!)
            }
        }
    }
    print("PASS • timestamped input, 6 fast scales, 8 staggered chords of 6–8 notes")
    guard CommandLine.arguments.contains("--gx61") else { return }
    let piece=try Piece.load(URL(fileURLWithPath:"Recordings/GX61-01.mid"))
    let reference=piece.notes
    precondition(reference.count==125 && piece.beats(hand:0).count==77)
    let preview=Passage(piece).clip()
    precondition(preview.groups.flatMap(\.notes)==reference)
    for factor in [1.0,1.5,2,2.5,3,3.5,4,5] {
        var input=reference
        for i in input.indices {
            input[i].start/=factor
            input[i].end/=factor
        }
        let result=Fingering.analyze(input)
        precondition(result.map(\.hand)==reference.map(\.hand))
        precondition(Fingering.clusters(input).count==77)
        // Opening confirmed by the pianist. The higher note of the dyad arrived first.
        let left=result.filter{$0.hand == .left}.prefix(4)
        let right=result.filter{$0.hand == .right}.prefix(4)
        precondition(left.map(\.key)==[45,52,48,52] && left.compactMap(\.finger)==[5,1,3,1])
        precondition(right.map(\.key)==[72,64,71,69] && right.compactMap(\.finger)==[5,1,4,3])
        let same=zip(reference,result).filter { $0.finger==$1.finger }.count
        print("GX61",factor,"×, unchanged fingers",same,"of",result.count)
    }
    print("PASS • GX61 opening and hand stability under time scaling")
}
