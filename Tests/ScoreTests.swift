import Foundation
import PDFKit

func checkScores() throws {
    let temp=FileManager.default.temporaryDirectory.appending(path:UUID().uuidString)
    let store=ScoreLibrary(root:temp.appending(path:"library"))
    try FileManager.default.createDirectory(at:temp,withIntermediateDirectories:true)
    defer { try? FileManager.default.removeItem(at:temp) }
    let pdf=URL(fileURLWithPath:"Design/Buoc-nho.pdf")
    let png=URL(fileURLWithPath:"Design/Buoc-nho.png")
    let invalid=temp.appending(path:"error.png")
    try Data("bad image".utf8).write(to:invalid)
    let two=temp.appending(path:"two.pdf")
    let book=PDFDocument()
    for n in 0...1 { book.insert(PDFDocument(url:pdf)!.page(at:0)!,at:n) }
    precondition(book.write(to:two))
    let report=store.add([pdf,png,invalid,pdf,two])
    precondition(report.added.count==3 && report.duplicates==1 && report.problems.count==1)
    let all=try store.all()
    precondition(all.count==3 && report.added[2].pages==2)
    let expected=[60,62,64,65,67,65,64,62,60,64,67,64,65,64,62,60]
    for file in all {
        let score=try QuickScore.scan(store.source(file),clef:.treble)
        precondition(score.steps.flatMap{$0.tones.map(\.key)}==Array(repeating:expected,count:file.pages).flatMap{$0})
        let exercise=try score.piece(file.title)
        precondition(exercise.beats(hand:0).count==16*file.pages && exercise.automatic)
        try store.save(score,for:file)
        let reloaded=try ScoreLibrary(root:store.root).saved(file)
        precondition(reloaded?.text==score.text && reloaded?.bpm==80)
    }
    let score=try SheetScore.edit("Đô4 Rê4 Mi4 | F#4 Bb4 C4+E4+G4",bpm:120)
    let piece=try score.piece("Test")
    let rows=piece.beats(hand:0)
    precondition(rows.map(\.keys)==[[60],[62],[64],[66],[70],[60,64,67]] && rows[5].time==2.5)
    for broken in ["","C0","D8","C4+C4","C4+","La","XYZ"] {
        do { _=try SheetScore.edit(broken,bpm:80); preconditionFailure("Bad input accepted") }
        catch is ScoreIssue {}
    }
    print("PASS • sheet library, duplicate, invalid file, scanned PNG, 1/2-page PDF, editing and reopening")
}

func checkPrintedMusic() throws {
    try checkMeasureRecovery()
    try checkVisualRecovery()
    try checkSplitPhoto()
    let xml="""
    <score-partwise><part id="P1">
    <measure number="1"><attributes><divisions>2</divisions></attributes>
    <note><pitch><step>C</step><octave>4</octave></pitch><duration>2</duration><staff>1</staff></note>
    <note><chord/><pitch><step>F</step><alter>1</alter><octave>4</octave></pitch><duration>2</duration><staff>1</staff></note>
    <note><rest/><duration>1</duration></note>
    <note><pitch><step>B</step><alter>-1</alter><octave>4</octave></pitch><duration>1</duration><staff>1</staff></note>
    <backup><duration>4</duration></backup>
    <note><pitch><step>C</step><octave>3</octave></pitch><duration>4</duration><tie type="start"/><staff>2</staff></note>
    </measure>
    <measure number="2">
    <note><pitch><step>C</step><octave>3</octave></pitch><duration>2</duration><tie type="stop"/><staff>2</staff></note>
    <forward><duration>2</duration></forward>
    <note><pitch><step>G</step><octave>3</octave></pitch><duration>2</duration><staff>2</staff></note>
    </measure></part></score-partwise>
    """
    let score=try PrintedMusic.parse(Data(xml.utf8))
    precondition(score.steps.map(\.time)==[0,1.5,4])
    precondition(score.text=="C3+C4+F♯4  B♭4  G3")
    let edited=try SheetScore.edit("C3+C4+F#4  A4  G3",bpm:120,original:score)
    let song=try edited.piece("Đối chiếu")
    precondition(song.notes.first?.end==1.5 && song.notes.last?.start==2)
    precondition(song.notes.first?.hand == .left && song.notes[1].hand == .right)
    print("PASS • MusicXML, two staves, chords, rests, ties, accidentals and pitch corrections")
    if CommandLine.arguments.contains("--audiveris") {
        let engine=URL(fileURLWithPath:"Tools/Audiveris.app/Contents/MacOS/Audiveris")
        for ext in ["png","pdf"] {
            let result=try PrintedMusic.recognize(URL(fileURLWithPath:"Design/Buoc-nho."+ext),using:engine)
            precondition(result.text=="C4  D4  E4  F4  G4  F4  E4  D4  C4  E4  G4  E4  F4  E4  D4  C4")
            precondition(result.steps.map(\.time)==(0...15).map(Double.init))
            print("PASS • Audiveris",ext,result.steps.count)
        }
    }
}

private func checkMeasureRecovery() throws {
    func note(_ step:String,_ duration:Int,_ staff:Int)->String {
        "<note><pitch><step>\(step)</step><octave>\(5-staff)</octave></pitch><duration>\(duration)</duration><staff>\(staff)</staff></note>"
    }
    func xml(_ body:String)->Data {
        Data("""
        <score-partwise><part id="P1"><measure number="0" implicit="yes">
        <attributes><divisions>4</divisions><time><beats>2</beats><beat-type>4</beat-type></time>
        <staves>2</staves><clef number="2"><sign>F</sign><line>4</line></clef></attributes>
        \(note("B",2,1))</measure>\(body)</part></score-partwise>
        """.utf8)
    }
    let backup="<backup><duration>8</duration></backup>"
    let run=String(repeating:note("A",1,1)+note("B",1,1),count:4)
    let fast="<measure number=\"2\">"+run+backup+note("F",8,2)+"</measure>"
    let inflated="""
    <measure number="1"><forward><duration>2</duration></forward>\(note("C",8,1))
    <backup><duration>10</duration></backup>\(note("A",1,2))\(note("B",1,2))\(note("D",8,2))</measure>
    """
    let result=try PrintedMusic.parse(xml(inflated+fast))
    precondition(result.steps.map(\.time)==[0,0.5,2.5,2.75,3,3.25,3.5,3.75,4,4.25])
    precondition(result.steps[1].tones.map(\.key)==[50,60] && result.reviewBars==["1"])
    let partial=xml("<measure number=\"1\">"+note("D",8,2)+backup+"</measure>"+fast)
    let full="<measure number=\"1\">"+note("C",8,1)+backup+note("D",8,2)+"</measure>"
    let recovered=try PrintedMusic.parse(partial,alternate:xml(full+fast))
    precondition(recovered.text==result.text && recovered.missingBars==[])
    let mismatch=try PrintedMusic.parse(partial,alternate:xml(full+full))
    precondition(mismatch.steps[1].tones.count==1 && mismatch.missingBars==["1"])
    let short=full.replacingOccurrences(of:"8",with:"4")
    let shorter=try PrintedMusic.parse(partial,alternate:xml(short+fast))
    precondition(shorter.missingBars==["1"] && shorter.steps[2].time==2.5)
    let saved=try JSONDecoder().decode(SheetScore.self,from:JSONEncoder().encode(shorter))
    precondition(saved.missingBars==["1"])
    let legacy=try JSONDecoder().decode(SheetScore.self,from:Data(#"{"steps":[],"bpm":80}"#.utf8))
    precondition(legacy.missingBars==nil && legacy.reviewBars==nil)
    func clef(_ line:Int)->String {
        "<attributes><clef number=\"2\"><sign>F</sign><line>\(line)</line></clef></attributes>"
    }
    let change="<measure number=\"1\">"+note("D",8,2)+backup+clef(3)+"</measure>"+fast
    let persistent=try PrintedMusic.parse(xml(change))
    let brief=try PrintedMusic.parse(xml(change+"<measure number=\"3\">"+clef(4)+note("G",8,2)+"</measure>"))
    precondition(persistent.steps[2].tones.first?.key==53 && brief.steps[2].tones.first?.key==50)
    print("PASS • pickup, overflow, sixteenths, staff recovery, clef checks, incompatible scans and saved scores")
}

private func checkVisualRecovery() throws {
    let headers="""
    <attributes><divisions>4</divisions><time><beats>2</beats><beat-type>4</beat-type></time><staves>2</staves></attributes>
    """
    let body="""
    <note><pitch><step>C</step><octave>3</octave></pitch><duration>8</duration><staff>2</staff></note>
    <backup><duration>8</duration></backup>
    """
    let data=Data("""
    <score-partwise><part id="P1"><measure number="0" implicit="yes" width="40">\(headers)
    <note><pitch><step>G</step><octave>4</octave></pitch><duration>4</duration><staff>1</staff></note></measure>
    <measure number="1" width="180">\(body)</measure></part></score-partwise>
    """.utf8)
    let pickup=PrintedLayout(width:40,partial:true,heads:[],rests:false)
    var heads=[PrintedLayout.Head]()
    for p in [-1,-3,-5] {
        heads.append(.init(x:5,lane:1,pitch:p,hollow:true,small:false))
    }
    heads.append(.init(x:1,lane:2,pitch:3,hollow:false,small:true))
    heads.append(.init(x:3,lane:2,pitch:1,hollow:false,small:true,accidental:1))
    for x in [5,8,11,14] {
        heads.append(.init(x:Double(x),lane:2,pitch:0,hollow:false,small:false))
    }
    let geometry=PrintedLayout(width:180,partial:false,heads:heads,rests:false)
    let score=try PrintedMusic.parse(data,layout:[pickup,geometry])
    precondition(score.missingBars==[] && score.reviewBars==["1"])
    precondition(score.steps.map(\.time)==[0,1,1.5,2,2.5])
    precondition(score.steps[1].tones.map(\.key)==[50,72,76,79])
    precondition(score.steps[1].tones.map(\.length)==[0.5,2,2,2])
    precondition(score.graces?.first?.keys==[45,49] && score.graces?.first?.time==1)
    var edited=try SheetScore.edit(score.text,bpm:60,original:score)
    var normal=try edited.piece("Test")
    precondition(normal.notes.allSatisfy{$0.printedHand == ($0.lane==2 ? .left : .right)})
    normal.arrange(Markings(edits:[0:NoteEdit(hand:.left)]))
    precondition(normal.notes[0].hand == .left)
    let plain=try Piece.from([Event(time:0,key:60,value:70,lane:1),Event(time:1,key:60,value:0)],title:"MIDI")
    precondition(plain.notes.first?.printedHand==nil)
    edited.playGraces=true
    let restored=try JSONDecoder().decode(SheetScore.self,from:JSONEncoder().encode(edited))
    let decorated=try restored.piece("Test")
    precondition(decorated.notes.count==normal.notes.count+2)
    precondition(decorated.notes.filter{$0.start>0 && $0.start<1}.map(\.key)==[45,49])
    precondition(decorated.notes.last?.start==normal.notes.last?.start)
    let reset=try SheetScore.edit("C4",bpm:80,original:edited)
    precondition(reset.graces==nil && reset.playGraces==nil)
    for unsafe in [PrintedLayout(width:180,partial:false,heads:heads,rests:true),
                   PrintedLayout(width:260,partial:false,heads:heads,rests:false)] {
        let unrepaired=try PrintedMusic.parse(data,layout:[pickup,unsafe])
        precondition(unrepaired.missingBars==["1"])
    }
    print("PASS • visual recovery, sustained chord, grace timing, opt-in, rests and mismatched geometry")
}

private func checkSplitPhoto() throws {
    let meter="<time><beats>3</beats><beat-type>4</beat-type></time>"
    let rest="<note><rest measure=\"yes\"/><duration>2</duration></note>"
    let note="<note><pitch><step>C</step><octave>4</octave></pitch><duration>1</duration></note>"
    func part(_ sign:String,_ measure:String)->String {
        """
        <part id="\(sign)"><measure number="1"><attributes>\(meter)<clef><sign>\(sign)</sign></clef></attributes>\(note)\(note)\(note)</measure>
        <measure number="2">\(measure)</measure><measure number="3">\(note)</measure></part>
        """
    }
    let xml="<score-partwise>"+part("G",rest)+part("F",note+note)+"</score-partwise>"
    let score=try PrintedMusic.parse(Data(xml.utf8))
    precondition(score.steps.map(\.time)==[0,1,2,3,4,6])
    precondition(score.steps[3].tones[0].lane==2 && score.reviewBars==["2"])
    let song=try Piece.load(URL(fileURLWithPath:"Songbook/always.mid"))
    precondition(song.notes.count==272 && song.notes.filter{$0.hand == .left}.count==145)
    precondition(song.notes.suffix(4).map(\.key)==[48,76,79,84])
    precondition(abs((song.notes.last?.end ?? 0)-85.5)<0.001)
    print("PASS • separate piano staves, bar alignment, 38-bar MIDI and ending chord")
}
