import Foundation

// Compare melody attacks on the actual practice grid. An ending may sustain
// its last note longer on the final pass, and the inner voices can vary.
private func checkReturns(_ song:StudySong, _ solo:Passage) {
    struct Attack: Equatable { let tick:Int, key:Int }
    var bars=Array(repeating:[Attack](),count:song.chords.count)
    for (i,beat) in solo.beats.enumerated() {
        let attack=Attack(tick:solo.notation.stepTick[i],key:beat.keys.max()!)
        bars[solo.notation.stepBar[i]].append(attack)
    }
    func same(_ first:Int,_ second:Int,_ count:Int) {
        let a=(first-1)..<(first-1+count), b=(second-1)..<(second-1+count)
        precondition(bars[a].elementsEqual(bars[b]),song.id)
    }
    switch song.title {
    case "Happy New Year":
        same(1,5,4)
        same(29,38,7)
        same(45,50,5)
        same(1,55,4)
        precondition(bars[36] != bars[45] && bars[58].map(\.key)==[60],song.id)
    case "Cát bụi":
        same(2,42,39)
        precondition(bars[40].map(\.key)==[69,69,69] && bars[80].map(\.key)==[69],song.id)
    case "Nối vòng tay lớn":
        same(2,59,56)
        same(24,30,4)
        precondition(bars[27] != bars[33] && bars[57]==bars[0] && bars[114].isEmpty,song.id)
    case "Diễm xưa":
        same(2,10,5)
        same(22,30,7)
        precondition(bars[6] != bars[14] && bars[28]==bars[0],song.id)
    case "Một cõi đi về":
        same(2,46,43)
        same(81,89,8)
    case "Biển nhớ":
        same(2,22,7)
        same(10,30,7)
    default: preconditionFailure(song.id)
    }
}

func checkSongbook() throws {
    let bundled=CommandLine.arguments.contains("--bundled")
    let folder=URL(fileURLWithPath:bundled ? "May Piano.app/Contents/Resources/Songbook":"Songbook")
    let workbook = folder.deletingLastPathComponent().appending(path: "PianoThayMinh")
    let exercises = try WorkbookExercise.catalog(in: workbook)
    precondition(Set(exercises.map(\.id)).count == exercises.count)
    precondition(exercises.map(\.bookPage) == exercises.map(\.bookPage).sorted())
    let player = Studio()
    var played = 0
    var workbookBars = 0
    for exercise in exercises {
        precondition(FileManager.default.fileExists(atPath: workbook.appending(path: exercise.id + ".pdf").path))
        guard exercise.referenceOnly != true else { continue }
        let piece = try exercise.piece(in: workbook)
        guard let written = piece.written else { preconditionFailure(exercise.id) }
        workbookBars += written.measures.count
        switch exercise.id {
        case "minh-018":
            precondition(written.measures.count == 34)
            for (index, melody) in [(17, 81), (25, 93), (33, 81)] {
                let start = written.measures[index].start
                let wholeNotes = zip(piece.notes, written.positions).filter { _, position in
                    position.lowerBound == start && position.upperBound == start + 4
                }
                precondition(Set(wholeNotes.map { $0.0.key }) == [45, melody])
            }
        case "minh-035":
            precondition(written.measures[15...19].allSatisfy { $0.meter == Meter(4, 4) && $0.length == 4 })
            precondition(written.measures[20].meter == Meter(2, 4))
        case "minh-071":
            precondition(written.measures.count == 22)
            let end = written.measures[21].start + 4
            let chord = zip(piece.notes, written.positions).filter { _, position in
                abs(position.lowerBound - (end - 6)) < 0.0001 && abs(position.upperBound - end) < 0.0001
            }
            precondition(Set(chord.map { $0.0.key }) == [42, 57, 61, 66])
            precondition(written.positions.allSatisfy { $0.lowerBound < end - 4 })
        default: break
        }
        player.begin(piece)
        precondition(player.practice && !player.passage.notation.bars.isEmpty, exercise.id)
        for beat in player.passage.beats {
            for key in beat.keys { player.press(key, 80) }
            precondition(player.matched, exercise.id)
            for key in beat.keys { player.press(key, 0) }
        }
        precondition(player.current == nil && player.laps == 1, exercise.id)
        played += 1
    }
    precondition(played == 69 && exercises.count == 71 && workbookBars == 1909)
    print("PASS • Piano thầy Minh • \(played) playable exercises, \(workbookBars) measures, 2 exam sheets")
    let songs=StudySong.catalog(in:folder)
    let ids=Set(songs.map(\.id))
    let files=try FileManager.default.contentsOfDirectory(atPath:folder.path)
    precondition(ids.count==91 && songs.count==ids.count)
    precondition(Set(files.filter{$0.hasSuffix(".mid")})==Set(ids.map{$0+".mid"}))
    precondition(Set(songs.map(\.genre))==Set(SongGenre.allCases))
    precondition(songs.map(\.level)==songs.map(\.level).sorted())
    precondition(Set(songs.map(\.level))==Set(1...StudySong.levels.count))
    let compact=songs.filter(\.fits61)
    let viet=songs.filter{$0.genre == .viet}
    precondition(compact.count==86 && viet.count==35 && viet.allSatisfy(\.fits61))
    precondition((1...5).map{ level in viet.filter{$0.level==level}.count } == [7,9,9,6,4])
    let trinh=songs.filter{$0.inGenre("Nhạc Trịnh")}
    let forms:[String:(bars:Int,entries:[Int],ending:Int)]=[
        "Diễm xưa":(37,[1,9,17,21,29],69),
        "Cát bụi":(81,[1,10,18,26,34,42,50,58,66,74,81],69),
        "Biển nhớ":(37,[1,10,18,22,30],69),
        "Một cõi đi về":(97,[1,17,29,45,61,73,89],76),
        "Nối vòng tay lớn":(115,[1,23,29,36,56,58,80,86,93,113],76)
    ]
    precondition(trinh.count==25 && Set(trinh.map(\.title))==Set(forms.keys))
    precondition(trinh.allSatisfy{$0.fits61 && $0.matches("trinh cong son") && $0.matches("TCS") && $0.inGenre("Nhạc Việt")})
    precondition(trinh.filter{$0.matches("diem xua")}.count==5)
    for title in forms.keys {
        let ladder=trinh.filter{$0.inGenre("Nhạc Trịnh",song:title)}
        precondition(ladder.map(\.level)==Array(1...5))
    }
    let abba=songs.filter{$0.matches("happy new year")}
    precondition(abba.map(\.level)==[1,2,3,4,5] && abba.allSatisfy(\.fits61))
    var happyMelody=[[Int]]()
    let bells=songs.filter{$0.matches("chuong nam moi")}
    precondition(bells.map(\.level)==[1,2,3,4,5] && bells.allSatisfy(\.fits61))
    var bellMelody=[[Int]]()
    var melodies=[String:[Int]]()
    var durations=[String:Double]()
    for query in ["thang cuoi","bèo dạt mây trôi","beo dat may troi"] {
        precondition(viet.filter{$0.matches(query)}.map(\.level)==[2,4],query)
    }
    for (text,id) in [("nang tho","nang-tho"),("Son Tung","noi-nay"),("Spirited","always"),("Thư gửi Elise","elise-theme"),("Chopin","chopin"),("hoang dung","nang-tho"),
                      ("ca nha thuong nhau","ca-nha-thuong-nhau"),("bui phan","bui-phan"),
                      ("cat doi noi sau","cat-doi-noi-sau"),("bac ninh","bac-bling"),
                      ("tung duong viet nam","mot-vong-viet-nam"),("tai sinh","tai-sinh")] {
        precondition(songs.contains{$0.id==id && $0.matches(text)},text)
    }
    let studio=Studio()
    var notes=0,steps=0,backingNotes=0
    for song in songs {
        let piece=try song.load(in:folder)
        checkBars(piece,song.id)
        precondition(piece.title==song.title && piece.automatic && !piece.notes.isEmpty,song.id)
        precondition(piece.notes.allSatisfy{$0.printedHand != nil && $0.end>$0.start},song.id)
        precondition(piece.notes.allSatisfy{(36...96).contains($0.key)}==song.fits61,song.id)
        // Catch swapped staves, including the bass-first Bach edition.
        let left=piece.notes.filter{$0.printedHand == .left}
        let right=piece.notes.filter{$0.printedHand == .right}
        precondition(left.map(\.key).reduce(0,+)*right.count < right.map(\.key).reduce(0,+)*left.count,song.id)
        precondition(piece.notes.allSatisfy{$0.hand==$0.printedHand || $0.review},song.id)
        if song.genre == .viet || song.genre == .trinh {
            precondition(piece.notes.allSatisfy{$0.hand==$0.printedHand},song.id)
            for note in right {
                // Ignore sub-millisecond tick rounding at adjacent note boundaries.
                let concurrent=left.filter{$0.start<note.end-0.001 && note.start<$0.end-0.001}
                precondition(concurrent.allSatisfy{$0.key<note.key},song.id)
            }
        }
        if song.id.hasPrefix("happy-new-year-") {
            precondition(piece.notes.allSatisfy{$0.hand==$0.printedHand},song.id)
            precondition(piece.notes.count==[249,307,373,373,649][song.level-1],song.id)
            precondition(right.count==190 && right.prefix(3).compactMap(\.finger)==[4,5,4],song.id)
            precondition(abs(piece.openingBPM - Double(48+8*song.level)) < 0.001, song.id)
            let seconds=59.0*4*60/Double(48+8*song.level)
            precondition(abs(piece.notes.map(\.end).max()!-seconds)<0.004,song.id)
            var solo=Passage(piece)
            precondition(solo.notation.bars.count==59 && song.chords.count==59,song.id)
            solo.filter(2)
            checkReturns(song,solo)
            let melody=solo.beats.enumerated().map{ i,b in
                [solo.notation.stepBar[i],solo.notation.stepTick[i],b.keys.max()!]
            }
            if song.level==1 {happyMelody=melody}
            precondition(melody==happyMelody,song.id)
        }
        if song.id.hasPrefix("chuong-nam-moi-") {
            let score=Passage(piece).notation
            let tempo=[60,66,72,78,84][song.level-1]
            precondition(song.chords.count==48 && score.bars.count==48)
            precondition(score.bars.allSatisfy{$0.meter==Meter(6,8) && $0.length==288})
            precondition(song.sections.map(\.id)==[0,4,12,20,28,36,44])
            precondition(abs(piece.notes.map(\.end).max()!-48*3*60/Double(tempo))<0.002)
            precondition(piece.notes.count==[135,234,330,423,498][song.level-1])
            var solo=Passage(piece)
            solo.filter(2)
            let melody=solo.beats.enumerated().map{ i,b in
                [solo.notation.stepBar[i],solo.notation.stepTick[i],b.keys.max()!]
            }
            if song.level==2 {bellMelody=melody}
            if song.level>=3 {precondition(melody==bellMelody,song.id)}
            precondition(melody.last==[47,0,72])
        }
        if let form=forms[song.title] {
            precondition(piece.sections.map{$0.id+1}==form.entries && piece.chords.count==form.bars,song.id)
            // Added harmony must stay below the melody, including on repeat endings.
            let sequence=piece.beats(hand:PianoHand.right.rawValue).map{$0.keys.max()!}
            if song.level==1 {melodies[song.title]=sequence}
            precondition(melodies[song.title]==sequence && sequence.last==form.ending,song.id)
            let duration=piece.notes.map(\.end).max()!
            precondition(duration < (durations[song.title] ?? .infinity),song.id)
            durations[song.title]=duration
            if song.level==5 {
                precondition(right.count>sequence.count && left.count>form.bars*2,song.id)
                print("Full • \(song.title) • \(form.bars) bars • \(sequence.count) melody notes • \(Int(duration.rounded())) s")
            }
        }
        if song.id.hasPrefix("thang-cuoi") {
            precondition(right.prefix(6).map(\.key)==[77,74,72,74,65,72],song.id)
            precondition(abs(left[0].start-right[2].start)<0.001,song.id)
        }
        if song.id.hasPrefix("beo-dat-may-troi") {
            let ornate=song.id.hasSuffix("-luyen")
            let beat=60.0/(ornate ? 52.0:56.0)
            precondition(abs(left[0].start-beat)<0.001,song.id)
            precondition(abs(right.last!.end-37*beat)<0.002,song.id)
            if ornate {
                let solo=piece.beats(hand:PianoHand.right.rawValue)
                precondition(solo.count==right.count && solo.count==83,song.id)
                precondition(right.prefix(6).map(\.key)==[69,69,76,74,73,74],song.id)
                var slow=Passage(piece)
                slow.filter(PianoHand.right.rawValue)
                slow.speed=0.5
                let clip=slow.clip()
                precondition(clip.groups.count==right.count && abs(clip.duration-74*beat)<0.004)
            } else {
                precondition(piece.notes.allSatisfy{[0,2,4,5,7,9,11].contains($0.key%12)},song.id)
            }
        }
        var passage=Passage(piece)
        if song.genre == .trinh {
            precondition(passage.notation.bars.count==song.chords.count && !song.chords.isEmpty,song.id)
            precondition(passage.chordCue(at:passage.last)==song.chords.last,song.id)
            precondition(passage.chordCue(at:passage.last+1)==nil,song.id)
        }
        var filtered=0
        for side in PianoHand.allCases {
            passage.filter(side.rawValue)
            backingNotes+=checkBackingTrack(passage)
            precondition(!passage.beats.isEmpty && !passage.clip().events.isEmpty,song.id)
            if !song.sections.isEmpty {
                if side == .right && song.genre == .trinh {checkReturns(song,passage)}
                var nextStep=0
                let barTime=piece.notes.map(\.end).max()! / Double(song.chords.count)
                for (index,section) in piece.sections.enumerated() {
                    precondition(passage.canSelect(section),song.id)
                    passage.selectSection(section)
                    precondition(passage.first==nextStep && passage.last>=passage.first,song.id)
                    let end=piece.sections.dropFirst(index+1).first?.id ?? song.chords.count
                    let expected=Double(end-section.id)*barTime
                    let solo=passage.clip()
                    precondition(!solo.events.isEmpty && abs(solo.duration-expected)<0.003,song.id)
                    // Switching via both hands must preserve even silent edges.
                    var switched=passage
                    switched.filter(0)
                    let both=switched.clip()
                    precondition(abs(both.duration-expected)<0.003,song.id)
                    precondition(both.groups.flatMap(\.notes).filter{$0.hand==side}==solo.groups.flatMap(\.notes),song.id)
                    switched.filter(side.rawValue)
                    precondition(switched.first==passage.first && switched.last==passage.last,song.id)
                    precondition(switched.clip().events==solo.events,song.id)
                    nextStep=passage.last+1
                }
                precondition(nextStep==passage.beats.count,song.id)
                passage.selectSection(nil)
                for (step,bar) in passage.notation.stepBar.enumerated() {
                    precondition(passage.chordCue(at:step)?.hasPrefix(song.chords[bar])==true,song.id)
                }
            }
            for beat in passage.beats {
                precondition(beat.notes.allSatisfy{$0.hand==side},song.id)
                filtered+=beat.notes.count
            }
        }
        precondition(filtered==piece.notes.count,song.id)
        studio.begin(piece)
        for beat in studio.passage.beats {
            for k in beat.keys { studio.press(k,79,alreadySent:true) }
            precondition(studio.matched,song.id)
            for k in beat.keys { studio.press(k,0,alreadySent:true) }
            steps+=1
        }
        precondition(studio.laps==1 && studio.wrong.isEmpty && studio.current==nil,song.id)
        notes+=piece.notes.count
    }
    precondition(backingNotes==notes)
    print("PASS • \(songs.count*2) backing tracks • \(backingNotes) attacks, balanced releases")
    print("PASS • \(bundled ? "app":"local") songbook • \(songs.count) studies, \(notes) notes, \(steps) steps, \(compact.count) fit GX61, \(viet.count+trinh.count) Vietnamese including \(trinh.count) Trịnh, both hands, search")
}

// Drive the actual core with an ideal player clock and a 6 ms host timer.
// Check the pitch and velocity sequence too, so equal counts cannot hide swaps.
private func checkBackingTrack(_ p:Passage)->Int {
    let player=PracticeBacking()
    let expected=p.piece.notes.filter{$0.hand.rawValue != p.hand}
    var seen=0,tick=0.0
    var held=Set<Int>()
    func consume(_ now:Double) {
        for event in player.advance(to:now,player:[]) {
            if event.value>0 {
                precondition(seen<expected.count && event.key==expected[seen].key &&
                             event.value==expected[seen].velocity,p.piece.title)
                precondition(held.insert(event.key).inserted)
                seen+=1
            } else {precondition(held.remove(event.key) != nil)}
        }
    }
    func advance(until end:Double) {
        while tick<end {consume(tick);tick+=0.006}
    }
    if p.beats[0].sourceStep>0 {player.cue(p,step:0,now:0,intro:true)}
    for (index,beat) in p.beats.enumerated() {
        let now=p.full[beat.sourceStep].time-p.full[0].time
        advance(until:now)
        player.cue(p,step:index,now:now)
        consume(now)
    }
    advance(until:(p.piece.notes.map(\.end).max() ?? 0)+1)
    precondition(!player.busy && held.isEmpty && seen==expected.count,p.piece.title)
    return seen
}
