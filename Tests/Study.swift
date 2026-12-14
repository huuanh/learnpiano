import Foundation
func checkStudy() throws {
    let s=Studio()
    precondition(lessons.count==7)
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
    s.passage.first=1
    s.passage.last=2
    s.passage.loop=true
    for n in [62,64] { s.press(n,60); s.press(n,0) }
    precondition(s.step==1 && s.laps==1)
    s.begin(lessons[5])
    s.passage.filter(1)
    precondition(s.target==[48] && s.passage.beats.count==4)
    s.passage.filter(2)
    precondition(s.target==[60,64,67])
    let path=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".mid")
    defer { try? FileManager.default.removeItem(at:path) }
    try midiFile(demoSong(),program:0).write(to:path)
    let midi=try Piece.load(path)
    precondition(midi.notes.count==38 && midi.pedals.count==8)
    var segment=Passage(midi)
    precondition(segment.beats.count==33)
    segment.first=2
    segment.last=5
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
    print("PASS • 7 lessons, feedback, hand filter, A-B repeat, imported MIDI, speed, trimmed pedal, grouped chord")
}
