import Foundation

func checkHands() throws {
    // Recreate raw keyboard input with no authored hand or finger metadata.
    for lesson in lessons[1...3] {
        let piano=try Piece.from(Passage(lesson).clip().events,title:"GX61")
        precondition(piano.notes.map(\.finger)==lesson.notes.map(\.finger))
        precondition(piano.notes.map(\.hand)==lesson.notes.map(\.hand))
    }
    let demo=try Piece.load(URL(fileURLWithPath:"Design/Doi-tay.mid"))
    let steps=demo.beats(hand:0)
    precondition(steps.count==9)
    precondition(steps[0].ordered[1].key==60 && steps[0].ordered[1].hand == .right)
    precondition(steps[4].ordered[0].key==60 && steps[4].ordered[0].hand == .left)
    for beat in steps {
        for side in PianoHand.allCases {
            let keys=beat.ordered.filter { $0.hand==side }
            precondition(Set(keys.compactMap(\.finger)).count==keys.count)
        }
    }
    var copy=demo
    let key="test.hands."+UUID().uuidString
    copy.analysisKey=key
    defer { UserDefaults.standard.removeObject(forKey:key) }
    var changed=copy
    changed.arrange(Markings(edits:[0:NoteEdit(hand:.left,finger:4),1:NoteEdit(finger:0)]))
    changed.saveEdits()
    let loaded=copy.restored()
    precondition(loaded.notes==changed.notes && loaded.notes[0].finger==4 && loaded.notes[1].finger==nil)
    precondition(loaded.notes[16].finger != nil)
    precondition(Passage(demo).clip().events==Passage(loaded).clip().events)
    var part=Passage(loaded)
    part.filter(1)
    part.speed=0.5
    let clip=part.clip(lead:1.5)
    precondition(clip.groups[0].notes[0].finger==4 && clip.groups[4].keys==[60])
    precondition(abs(clip.groups[1].time-3.9)<0.001 && clip.groups.flatMap(\.notes).allSatisfy{$0.hand == .left})
    changed.arrange(Markings(solo:.right))
    part.edited(changed)
    precondition(part.hand==0 && part.beats[0].review)
    copy.saveEdits()
    precondition(copy.restored().notes==demo.notes)

    for lane in [1,16] {
        var raw=[Strike]()
        for (i,pair) in [[48,72],[52,69],[55,65],[62,59],[55,65],[52,69]].enumerated() {
            for j in 0...1 {
                raw.append(Strike(key:pair[j],velocity:75,start:Double(i),end:Double(i)+0.8,lane:j*lane))
            }
        }
        let result=Fingering.analyze(raw)
        precondition(result.allSatisfy { $0.hand == ($0.lane==0 ? .left : .right) })
    }
    let impossible=(60...65).map{ Strike(key:$0,velocity:75,start:0,end:1) }
    let oneHand=Fingering.analyze(impossible,Markings(solo:.right))
    precondition(oneHand.allSatisfy { $0.review && $0.finger==nil })
    let sustained=[60,62,64,65,67,69].enumerated().map{ Strike(key:$1,velocity:78,start:Double($0)*0.2,end:2) }
    let held=Fingering.analyze(sustained,Markings(solo:.right))
    precondition(Set(held.compactMap(\.finger)).count==held.compactMap(\.finger).count && held.contains(where:{$0.review}))
    let repeated=[0.0,0.05].map { Strike(key:60,velocity:70,start:$0,end:$0+0.04) }
    let swapped=Fingering.analyze(repeated,Markings(edits:[0:NoteEdit(hand:.right),1:NoteEdit(hand:.left)]))
    precondition(swapped.map(\.hand)==[.right,.left] && Fingering.clusters(swapped).count==2)
    print("PASS • both hands, scale, C4 reassignment, crossings, held keys, saved edits, solo export and timing")
}
