import Foundation

func checkSongbook() throws {
    let bundled=CommandLine.arguments.contains("--bundled")
    let folder=URL(fileURLWithPath:bundled ? "May Piano.app/Contents/Resources/Songbook":"Songbook")
    let songs=StudySong.all
    let ids=Set(songs.map(\.id))
    let files=try FileManager.default.contentsOfDirectory(atPath:folder.path)
    precondition(ids.count==56 && songs.count==ids.count)
    precondition(Set(files.filter{$0.hasSuffix(".mid")})==Set(ids.map{$0+".mid"}))
    precondition(Set(songs.map(\.genre))==Set(SongGenre.allCases))
    precondition(songs.map(\.level)==songs.map(\.level).sorted())
    precondition(Set(songs.map(\.level))==Set(1...StudySong.levels.count))
    let compact=songs.filter(\.fits61)
    let viet=songs.filter{$0.genre == .viet}
    precondition(compact.count==51 && viet.count==30 && viet.allSatisfy(\.fits61))
    precondition((1...5).map{ level in viet.filter{$0.level==level}.count } == [6,8,8,5,3])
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
    var notes=0,steps=0
    for song in songs {
        let piece=try song.load(in:folder)
        precondition(piece.title==song.title && piece.automatic && !piece.notes.isEmpty,song.id)
        precondition(piece.notes.allSatisfy{$0.printedHand != nil && $0.end>$0.start},song.id)
        precondition(piece.notes.allSatisfy{(36...96).contains($0.key)}==song.fits61,song.id)
        // Catch swapped staves, including the bass-first Bach edition.
        let left=piece.notes.filter{$0.printedHand == .left}
        let right=piece.notes.filter{$0.printedHand == .right}
        precondition(left.map(\.key).reduce(0,+)*right.count < right.map(\.key).reduce(0,+)*left.count,song.id)
        precondition(piece.notes.allSatisfy{$0.hand==$0.printedHand || $0.review},song.id)
        if song.genre == .viet {
            precondition(piece.notes.allSatisfy{$0.hand==$0.printedHand},song.id)
            for note in right {
                // Ignore sub-millisecond tick rounding at adjacent note boundaries.
                let concurrent=left.filter{$0.start<note.end-0.001 && note.start<$0.end-0.001}
                precondition(concurrent.allSatisfy{$0.key<note.key},song.id)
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
        var filtered=0
        for side in PianoHand.allCases {
            passage.filter(side.rawValue)
            precondition(!passage.beats.isEmpty && !passage.clip().events.isEmpty,song.id)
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
    print("PASS • \(bundled ? "app":"local") songbook • \(songs.count) studies, \(notes) notes, \(steps) steps, \(compact.count) fit GX61, \(viet.count) Vietnamese, both hands, search")
}
