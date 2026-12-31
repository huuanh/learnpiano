import Foundation

func checkNotation() throws {
    func render(_ notes:[Strike],_ spans:[Range<Double>],_ meters:[(Double,Meter)])->Notation {
        var piece=Piece(title:"Test",tip:"",notes:notes)
        piece.written = .regular(spans,changes:meters)
        return Passage(piece).notation
    }
    let durations:[Double]=[4,3,2,1.5,1,0.75,0.5,0.375,0.25,0.125,0.0625]
    for d in durations {
        let symbol=render([Strike(key:60,velocity:80,start:0,end:d)],[0..<d],[(0,Meter())])
        let head=symbol.bars[0].marks.filter{!$0.rest}
        precondition(head.count==1 && head[0].value.ticks==Int(96*d),"duration \(d)")
    }
    let held=render([Strike(key:48,velocity:64,start:2.5,end:4,hand:.left)],[2.5..<4],[(0,Meter(3,4)),(3,Meter(6,8))])
    precondition(held.bars.count==2 && held.bars[0].meter != held.bars[1].meter)
    precondition(held.bars[0].marks.contains{$0.tieOut && $0.value.base==48})
    precondition(held.bars[1].marks.contains{$0.tieIn && $0.value.base==96})
    let spans=[0.0,1.0/3,2.0/3].map{$0..<($0+1.0/3)}
    let notes=spans.enumerated().map {Strike(key:60+$0.offset,velocity:80,start:$0.element.lowerBound,end:$0.element.upperBound,id:$0.offset)}
    let triplets=render(notes,spans,[(0,Meter())])
    precondition(triplets.bars[0].marks.filter{$0.value.triplet && !$0.rest}.count==3)
    let data=Data("""
    <score-partwise><part id="P1">
    <measure number="0" implicit="yes"><attributes><divisions>4</divisions><time><beats>3</beats><beat-type>4</beat-type></time></attributes>
    <note><pitch><step>C</step><octave>4</octave></pitch><duration>2</duration></note></measure>
    <measure number="1"><note><rest/><duration>4</duration></note>
    <note><pitch><step>E</step><octave>4</octave></pitch><duration>8</duration></note></measure>
    <measure number="2"><attributes><time><beats>6</beats><beat-type>8</beat-type></time></attributes>
    <note><rest/><duration>12</duration></note></measure></part></score-partwise>
    """.utf8)
    let parsed=try PrintedMusic.parse(data)
    let reloaded=try JSONDecoder().decode(SheetScore.self,from:JSONEncoder().encode(parsed))
    let edited=try SheetScore.edit(reloaded.text,bpm:95,original:reloaded)
    let printed=Passage(try edited.piece("Sheet")).notation
    precondition(printed.bars.map(\.length)==[48,288,288])
    precondition(printed.bars.map(\.meter)==[Meter(3,4),Meter(3,4),Meter(6,8)])
    precondition(printed.bars[2].marks.allSatisfy(\.fullRest))
    let take=try Piece.from([Event(time:1,key:60,value:90),Event(time:1.5,key:60,value:0)],title:"Live")
    precondition(Passage(take).notation.estimated)
    print("PASS • note values, dots, ties, triplets, MusicXML pickup, empty measure and meter changes")
}

func checkBars(_ piece:Piece,_ id:String) {
    let score=Passage(piece).notation
    precondition(!score.estimated && !score.bars.isEmpty,id)
    for bar in score.bars {
        for side in PianoHand.allCases {
            var end=0
            for mark in bar.marks where mark.hand==side {
                precondition(mark.tick<=end && mark.end<=bar.length && mark.tick<mark.end,"\(id) bar \(bar.index) \(side) \(end)→\(mark.tick)...\(mark.end)")
                if mark.rest {precondition(mark.tick==end,id)}
                precondition(mark.fullRest || mark.value.ticks==mark.end-mark.tick,id)
                end=max(end,mark.end)
            }
            precondition(end==bar.length,"\(id) bar \(bar.index) \(side) ends at \(end)/\(bar.length)")
        }
        for step in bar.steps {
            precondition(bar.marks.contains{$0.step==step && !$0.tieIn && $0.tick==score.stepTick[step]},"\(id) step \(step)")
        }
    }
    if id=="always" {
        precondition(score.bars.count==38 && score.bars.first?.meter==Meter(3,4))
        precondition(score.bars.prefix(3).allSatisfy{$0.marks.filter{$0.hand == .right}.allSatisfy(\.fullRest)})
    }
    if id=="thang-cuoi" {
        precondition(score.bars.count==13 && score.bars[0].length==96 && score.bars[1].length==384)
        precondition(score.bars[0].marks.filter{$0.hand == .left && $0.rest}.map(\.value.base)==[96])
        precondition(score.bars[1].marks.filter{$0.hand == .right}.map(\.value.dots)==[1,0,1,0])
        var solo=Passage(piece)
        solo.filter(1)
        precondition(solo.notation.stepBar[0]==1 && solo.notation.bars[0].marks.allSatisfy(\.rest))
    }
    if id=="silent" {precondition(score.bars[0].meter==Meter(6,8))}
    if id=="beo-dat-may-troi" {precondition(score.bars[0].meter==Meter(2,4))}
}
