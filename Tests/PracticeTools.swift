import Foundation

func checkPracticeTools() throws {
    let dir=FileManager.default.temporaryDirectory.appending(path:UUID().uuidString)
    defer {try? FileManager.default.removeItem(at:dir)}
    let archive=TakeArchive(folder:dir)
    let s=Studio()
    s.useArchive(archive)
    s.record()
    s.press(57,84)
    let initial=try archive.entries()
    precondition(initial.count==1)
    let recovered=try archive.read(initial[0])
    precondition(recovered.map(\.value)==[84,0])
    s.press(-1,127)
    s.press(69,95)
    s.stop()
    let finalTake=s.take
    let reopened=Studio()
    reopened.useArchive(archive)
    precondition(reopened.take==finalTake && reopened.take.last?.value==0)
    reopened.record()
    reopened.press(40,70)
    reopened.stop()
    let both=try archive.entries()
    precondition(both.count==2)
    try reopened.openTake(initial[0])
    precondition(reopened.take==finalTake)
    try reopened.deleteTake(initial[0])
    let remaining=try archive.entries()
    precondition(remaining.count==1 && reopened.take.isEmpty)
    print("PASS • interrupted take, held notes, pedal, separate autosaves, relaunch, history and deletion")

    let p=Studio()
    p.begin(lessons[5])
    p.passage.speed=0.5
    func chordAt(_ index:Int,_ time:Double,_ delay:Double=0) {
        for note in p.passage.beats[index].notes {
            p.receiveMIDI(note.key,80,time+(note.hand == .right ? delay:0))
        }
        for key in p.passage.beats[index].keys {p.receiveMIDI(key,0,time+0.4)}
    }
    chordAt(0,20)
    precondition(p.metrics.total.timed==0 && p.metrics.total.pitch=="100%")
    chordAt(1,24,0.3)
    precondition(p.metrics.hands[.left]?.rhythm=="100%" && p.metrics.hands[.right]?.late==3)
    p.receiveMIDI(46,82,28)
    p.receiveMIDI(46,0,28.1)
    chordAt(2,28.4)
    precondition(p.metrics.steps==3 && p.metrics.total.hit==8 && p.metrics.hands[.left]?.extra==1)
    chordAt(3,32.4)
    precondition(p.metrics.steps==4 && p.metrics.total.expected==16 && p.metrics.total.pitch=="71%")
    p.jump(0)
    precondition(p.metrics.steps==0)
    p.begin(lessons[0])
    for key in [48,52,55] {p.press(key,80)}
    for key in [48,52,55] {p.press(key,0)}
    precondition(p.metrics.total.hit==3 && p.metrics.total.pitch=="100%")
    p.begin(lessons[5])
    p.passage.filter(1)
    p.passage.loop=true
    for i in 0...3 {chordAt(i,Double(i)*2)}
    precondition(p.report.steps==4 && p.report.hands[.right]==nil && p.report.total.rhythm=="100%")
    print("PASS • first attempt, wrong notes, timing at half speed, hand split, octave flexibility and loops")
}
