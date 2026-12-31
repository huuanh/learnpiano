import Foundation

enum PianoHand:Int, CaseIterable, Codable {
    case left=1, right=2
    var label:String { self == .left ? "Trái" : "Phải" }
}
struct NoteEdit:Codable,Equatable {
    var hand:PianoHand?
    // nil asks the solver, 0 hides an uncertain finger in the lesson and movie.
    var finger:Int?
}
struct Markings:Codable,Equatable {
    var solo:PianoHand?
    var edits:[Int:NoteEdit]=[:]
}

extension Strike {
    func coreNote(group:Int=0)->MPNote {
        MPNote(start:start,end:end,key:Int32(key),velocity:Int32(velocity),lane:Int32(lane),
               printed:Int32(printedHand?.rawValue ?? 0),forced:0,preset:-1,
               group:Int32(group),hand:Int32(hand.rawValue),finger:Int32(finger ?? 0),review:review ? 1:0)
    }
}

enum Fingering {
    static func clusters(_ notes:[Strike])->[[Int]] {
        var input=notes.map{$0.coreNote()}
        mpCluster(&input,Int32(input.count))
        var groups=[[Int]]()
        for (i,hit) in input.enumerated() {
            if Int(hit.group)==groups.count {groups.append([])}
            groups[Int(hit.group)].append(i)
        }
        return groups
    }

    static func analyze(_ raw:[Strike],_ edits:Markings=Markings())->[Strike] {
        var input=raw.enumerated().map { i,n -> MPNote in
            var hit=n.coreNote()
            let edit=edits.edits[i]
            let printed=n.printedFinger==nil ? nil:n.printedHand
            let hand=edit?.hand ?? edits.solo ?? printed
            hit.forced=Int32(hand?.rawValue ?? 0)
            let preset=hand==printed && (n.printedFinger ?? 0)>0 ? n.printedFinger:nil
            hit.preset=Int32(edit?.finger ?? preset ?? -1)
            return hit
        }
        mpAnalyze(&input,Int32(input.count))
        return input.enumerated().map { i,hit in
            var n=raw[i]
            n.id=i
            n.hand=PianoHand(rawValue:Int(hit.hand)) ?? n.hand
            n.finger=hit.finger>0 ? Int(hit.finger):nil
            n.review=hit.review != 0
            return n
        }
    }
}
