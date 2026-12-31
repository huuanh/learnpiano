import Foundation

struct PracticeTotals {
    var expected=0, hit=0, extra=0
    var timed=0, onTime=0, early=0, late=0
    static func percent(_ n:Int,_ total:Int)->String {
        total==0 ? "–" : "\(Int((100*Double(n)/Double(total)).rounded()))%"
    }
    var pitch:String {Self.percent(hit,expected+extra)}
    var rhythm:String {Self.percent(onTime,timed)}
    var summary:String {"Nốt \(pitch)   ·   Nhịp \(rhythm)"}
}

private extension MPTotals {
    var snapshot:PracticeTotals {
        PracticeTotals(expected:Int(expected),hit:Int(hit),extra:Int(extra),timed:Int(timed),
                       onTime:Int(onTime),early:Int(early),late:Int(late))
    }
}

// Store value snapshots so the last lap is independent of the active one.
struct PracticeMetrics {
    private var score=MPScore()
    private var attacks=[MPEvent]()
    var total:PracticeTotals {score.total.snapshot}
    var steps:Int {Int(score.steps)}
    var hands:[PianoHand:PracticeTotals] {
        var result=[PianoHand:PracticeTotals]()
        if score.left.expected>0 {result[.left]=score.left.snapshot}
        if score.right.expected>0 {result[.right]=score.right.snapshot}
        return result
    }
    var firstAttack:Double? {attacks.first?.time}
    var hasStrikes:Bool {!attacks.isEmpty}
    mutating func resetTiming() {score.hasPrevious=false}
    mutating func pause() {attacks.removeAll();resetTiming()}
    mutating func attack(_ key:Int,at time:Double) {
        attacks.append(MPEvent(time:time,key:Int32(key),value:1,lane:0))
    }
    mutating func finish(_ beat:Beat,matched:Bool,speed:Double,flexible:Bool)->MPMistake {
        let notes=beat.notes.map{$0.coreNote()}
        defer {attacks.removeAll(keepingCapacity:true)}
        return mpFinish(&score,notes,Int32(notes.count),attacks,Int32(attacks.count),beat.time,matched,speed,flexible)
    }
    func reward(length:Int,percent:Int,clean:Bool)->Int {
        var snapshot=score
        return Int(mpReward(&snapshot,Int32(length),Int32(percent),clean))
    }
}
