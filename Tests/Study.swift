import Foundation
func checkStudy() throws {
    let s=Studio()
    precondition(lessons.count==8)
    let octaves=lessons[7]
    checkBars(octaves,"octaves")
    let drill=Passage(octaves)
    precondition(octaves.preferSharps && drill.notation.bars.count==30)
    precondition(drill.full.count==108 && octaves.beats(hand:1).count==54 && octaves.beats(hand:2).count==108)
    precondition(drill.full[0].keys==[45,84] && drill.full[54].keys==[45,72])
    precondition(octaves.notes.allSatisfy{(1...5).contains($0.finger ?? 0)})
    precondition(octaves.notes.map(\.end).max()==40)
    for bar in [13,28] {
        let marks=drill.notation.bars[bar].marks.filter{$0.hand == .right}
        precondition(marks.map(\.keys)==[[80],[80],[81]])
        precondition(marks.map(\.value.base)==[192,96,96])
        precondition(marks[0].tieOut && marks[1].tieIn && marks[0].step==marks[1].step)
        let steps=drill.notation.bars[bar].steps
        precondition(steps.count==2 && drill.full[steps[0]].keys==[47,80])
        precondition(drill.full[steps[1]].time-drill.full[steps[0]].time==1)
    }
    for piece in lessons {
        s.begin(piece)
        for beat in s.passage.beats {
            for key in beat.keys { s.press(key,79) }
            precondition(s.matched)
            for key in beat.keys { s.press(key,0) }
        }
        precondition(s.current==nil && s.laps==1 && s.wrong.isEmpty)
    }
    s.begin(lessons[1])
    s.press(48,85); s.press(48,0)
    precondition(s.step==0 && s.wrong==[0])
    s.press(60,85); s.press(60,0)
    precondition(s.step==1)
    s.passage.markStart(at:1)
    s.passage.markEnd(at:2)
    s.passage.loop=true
    let loop=s.passage.clip()
    precondition(abs(loop.duration-1.6)<0.0001 && loop.events.last!.time<loop.duration)
    s.passage.speed=0.5
    precondition(abs(s.passage.clip(lead:1.65).duration-4.85)<0.0001)
    s.passage.speed=1
    for n in [62,64] { s.press(n,60); s.press(n,0) }
    precondition(s.step==1 && s.laps==1)
    s.begin(lessons[5])
    s.passage.filter(1)
    precondition(s.target==[48] && s.passage.beats.count==4)
    s.passage.filter(2)
    precondition(s.target==[60,64,67])
    // The left hand only enters on every fourth attack in this arpeggio.
    var range=Passage(lessons[6])
    range.markStart(at:2)
    range.markEnd(at:6)
    range.speed=0.5
    range.loop=true
    let both=range.clip(lead:1.65)
    range.filter(1)
    let bass=range.clip(lead:1.65)
    precondition(range.first==1 && range.last==1 && bass.groups.count==1)
    precondition(abs(bass.duration-both.duration)<0.001 && abs(bass.groups[0].time-4.13)<0.001)
    precondition(bass.events.last!.time<bass.duration)
    s.begin(prepared:range)
    precondition(s.step==range.first && s.target==bass.groups[0].keys)
    range.filter(2)
    precondition(range.clip(lead:1.65).duration==both.duration)
    range.edited(lessons[6])
    range.filter(0)
    precondition(range.first==2 && range.last==6 && range.loop && range.speed==0.5)
    precondition(range.clip(lead:1.65).events==both.events)
    range.markEnd(at:3)
    precondition(!range.canFilter(1))
    range.filter(1)
    precondition(range.hand==0 && range.first==2 && range.last==3)
    range.selectSection(nil)
    precondition(range.canFilter(1) && range.first==0 && range.last==15)
    let path=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".mid")
    defer { try? FileManager.default.removeItem(at:path) }
    try midiFile(demoSong(),program:0).write(to:path)
    let midi=try Piece.load(path)
    precondition(midi.notes.count==38 && midi.pedals.count==8)
    var segment=Passage(midi)
    precondition(segment.beats.count==33)
    segment.markStart(at:2)
    segment.markEnd(at:5)
    segment.speed=0.5
    let clip=segment.clip(lead:1.65)
    precondition(clip.groups.count==4 && clip.events.first?.key == -1 && clip.events.first?.value==127)
    precondition(abs(clip.groups[1].time-2.25)<0.003)
    var on=Set<Int>()
    var pedal=false
    for event in clip.events {
        if event.key == -1 { pedal=event.value>=64 }
        else if event.value>0 { on.insert(event.key) } else { on.remove(event.key) }
    }
    precondition(on.isEmpty && !pedal)
    let take=try Piece.from([Event(time:0.1,key:60,value:64),Event(time:0.12,key:64,value:80),Event(time:0.5,key:60,value:0),Event(time:0.5,key:64,value:0)],title:"Đàn")
    precondition(take.beats(hand:0).count==1)
    let live=Studio()
    live.record()
    let start=live.started
    live.fixedTime=start+1
    live.sustain(true,physical:false)
    live.receiveMIDI(-1,127,start+1.1)
    live.receiveMIDI(-1,0,start+1.2)
    precondition(live.pedal && live.take.count==1)
    live.fixedTime=start+2
    live.receiveMIDI(60,80,start+1.3)
    live.receiveMIDI(-2,123,start+1.5)
    precondition(live.recording && live.active.isEmpty && !live.pedal)
    live.receiveMIDI(62,75,start+1.6)
    live.receiveMIDI(-2,120,start+1.9)
    live.stop()
    precondition(live.take.map(\.key)==[-1,60,60,-1,62,62])
    precondition(abs(live.take[2].time-1.5)<0.0001 && abs(live.take[5].time-1.9)<0.0001)
    print("PASS • loop rests, speed, dual sustain, recording through MIDI CC120/123")
    print("PASS • 8 lessons, feedback, hand filter, A-B repeat, imported MIDI, speed, trimmed pedal, grouped chord")
}
