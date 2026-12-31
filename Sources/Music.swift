import Foundation

let names = ["C","C♯","D","E♭","E","F","F♯","G","A♭","A","B♭","B"]
let syllables = ["Đô","Đô♯","Rê","Mi♭","Mi","Fa","Fa♯","Sol","La♭","La","Si♭","Si"]
let keymap = Array("awsedftgyhujkolp")
func noteName(_ n: Int) -> String { names[n%12] + String(n/12-1) }
func black(_ n: Int) -> Bool { [1,3,6,8,10].contains(n%12) }
func chord(_ notes: Set<Int>) -> String {
    guard let bass = notes.min() else { return "" }
    let pitches = Set(notes.map { $0 % 12 })
    if pitches.count == 1 { return noteName(bass) }
    let patterns: [(Set<Int>,String)] = [
        ([0,4,7],""),([0,3,7],"m"),([0,4,7,11],"maj7"),([0,4,7,10],"7"),
        ([0,3,7,10],"m7"),([0,3,6],"dim"),([0,4,8],"aug"),([0,2,7],"sus2"),([0,5,7],"sus4")
    ]
    for root in [bass%12] + pitches.sorted() {
        let shape = Set(pitches.map { ($0-root+12)%12 })
        if let match = patterns.first(where: { $0.0 == shape }) {
            return names[root]+match.1+(root == bass%12 ? "" : "/"+names[bass%12])
        }
    }
    return pitches.count == 2 ? "2 nốt" : "\(pitches.count) nốt"
}

struct Event: Equatable, Codable {
    var time: Double
    var key: Int // -1 for sustain
    var value: Int
    var lane:Int = 0
}

func demoSong() -> [Event] {
    var events: [Event] = []
    for (i, line) in [[48,55,60,64,67,72,71,67],[45,52,57,60,64,69,72,76],
                      [41,48,53,57,60,65,69,72],[43,50,55,59,62,67,71,74]].enumerated() {
        for (j, key) in line.enumerated() {
            let time = Double(i)*2.4 + Double(j)*0.3
            events.append(Event(time: time, key: key, value: [76,52,57,65,73,78,60,55][j]))
            events.append(Event(time: time + (j==0 ? 2.2 : 0.74), key: key, value: 0))
        }
    }
    for key in [48,55,60,64,67,71] {
        events += [Event(time:9.7,key:key,value:65), Event(time:12.2,key:key,value:0)]
    }
    for i in 0...3 {
        let t=Double(i)*2.4
        events.append(Event(time:t,key:-1,value:127))
        events.append(Event(time:t+2.32,key:-1,value:0))
    }
    return events.sorted { $0.time == $1.time ? $0.key<$1.key : $0.time<$1.time }
}

// Standard MIDI file, format 0. 500 ticks per beat at 120 bpm gives millisecond resolution.
func midiFile(_ events: [Event], program: UInt8) -> Data {
    var track: [UInt8] = [0,255,81,3,7,161,32,0,192,program]
    var previous = 0
    for e in events {
        let ms = max(previous,Int((e.time*1000).rounded()))
        var delta = min(ms-previous,0x0fffffff)
        previous = ms
        var bytes = [UInt8(delta & 127)]
        while delta > 127 {
            delta >>= 7
            bytes.append(UInt8(delta & 127) | 128)
        }
        track += bytes.reversed()
        if e.key == -1 { track += [176,64,UInt8(e.value)] }
        else { track += [e.value == 0 ? 128 : 144,UInt8(e.key),UInt8(e.value)] }
    }
    track += [0,255,47,0]
    var data = Data([77,84,104,100,0,0,0,6,0,0,0,1,1,244,77,84,114,107])
    withUnsafeBytes(of: UInt32(track.count).bigEndian) { data.append(contentsOf:$0) }
    data.append(contentsOf:track)
    return data
}

// Calibrate three representative strikes, rejecting a fixed-velocity controller.
// Keep both endpoints so very soft and hard notes still have room to move.
struct TouchProfile: Codable, Equatable {
    let soft: Int
    let middle: Int
    let strong: Int
    static func measure(_ values: [Int]) -> TouchProfile? {
        guard values.count==15, values.allSatisfy({ (1...127).contains($0) }) else { return nil }
        let medians = stride(from:0,to:15,by:5).map { values[$0..<$0+5].sorted()[2] }
        let a=medians[0], b=medians[1], c=medians[2]
        guard b-a >= 10, c-b >= 10 else { return nil }
        return TouchProfile(soft:max(2,a),middle:b,strong:min(126,c))
    }
    static func table(mode:Int, profile:TouchProfile?) -> [Int] {
        let gamma = [0.78,1.0,1.30][mode]
        let x = profile.map { [0,$0.soft,$0.middle,$0.strong,127] } ?? [0,127]
        let y = profile == nil ? [0,127] : [0,29,70,114,127]
        return (0...127).map { raw in
            if raw == 0 { return 0 }
            let i = x.firstIndex(where: { $0 >= raw })!
            let fraction = Double(raw-x[i-1])/Double(x[i]-x[i-1])
            let mapped = Double(y[i-1])+fraction*Double(y[i]-y[i-1])
            return min(127,max(1,Int((127*pow(mapped/127,gamma)).rounded())))
        }
    }
}
