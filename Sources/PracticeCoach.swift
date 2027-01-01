import Foundation
import CryptoKit

struct PracticeTrouble:Codable,Equatable {
    var pitch=0
    var timing=0
    var total:Int {pitch+timing}
}

struct PracticeSpot:Identifiable {
    let id:Int // zero-based bar
    let mistakes:PracticeTrouble
}

struct PracticePoint:Codable {
    let revision:UUID
    let selection:Range<Int>
    let sourceStep:Int
    let hand:Int
    let percent:Int
    let loop:Bool
    let faster:Bool
    let duet:Bool
    let active:Bool
    let trouble:[Int:PracticeTrouble]
    // Optional for checkpoints saved before 0.9.2.
    var backingLevel:Int?
    var bar:Int?
    var catalogID:String?
    var previewBPM:Int?
}

// The lesson is written only on selection or editing. Frequent checkpoints
// contain just positions and counters. A revision keeps the two files paired.
final class PracticeStore {
    let folder:URL
    private let writer=DispatchQueue(label:"piano.practice.writer",qos:.utility)
    private var written:UUID?
    private var currentURL:URL?
    private var positions:URL {folder.appending(path:"Positions",directoryHint:.isDirectory)}
    // Stable through hand/finger edits. Include durations to separate arrangements
    // with identical attacks. Older checkpoints also have this information.
    private func positionURL(_ piece:Piece)->URL {
        let timeline=piece.notes.map { "\($0.key),\(($0.start*1000).rounded()),\(($0.end*1000).rounded())" }.joined(separator:";")
        let digest=SHA256.hash(data:Data((piece.title+"|"+timeline).utf8))
        return positions.appending(path:digest.map{String(format:"%02x",$0)}.joined()+".plist")
    }
    private struct Lesson:Codable { let revision:UUID; let piece:Piece }
    init(folder:URL=URL.applicationSupportDirectory.appending(path:"local.xiu.MayPiano/Practice")) {
        self.folder=folder
    }
    private var lessonURL:URL {folder.appending(path:"lesson-v1.plist")}
    private var pointURL:URL {folder.appending(path:"position-v1.plist")}
    func write(_ piece:Piece,_ point:PracticePoint,failed:@escaping ()->Void) {
        writer.async { [self] in
            do {
                let encoder=PropertyListEncoder()
                encoder.outputFormat = .binary
                let destination:URL
                if written==point.revision,let currentURL {destination=currentURL}
                else {
                    try FileManager.default.createDirectory(at:positions,withIntermediateDirectories:true)
                    destination=positionURL(piece)
                }
                let data=try encoder.encode(point)
                try data.write(to:destination,options:.atomic)
                if written != point.revision {
                    try encoder.encode(Lesson(revision:point.revision,piece:piece)).write(to:lessonURL,options:.atomic)
                    currentURL=destination
                    written=point.revision
                }
                try data.write(to:pointURL,options:.atomic)
            } catch {DispatchQueue.main.async {failed()}}
        }
    }
    func flush() {writer.sync {}}
    func read()->(Passage,Int,PracticePoint)? {
        writer.sync {
            let decoder=PropertyListDecoder()
            guard let point=try? decoder.decode(PracticePoint.self,from:Data(contentsOf:pointURL)),
                  let saved=try? decoder.decode(Lesson.self,from:Data(contentsOf:lessonURL)),
                  point.revision==saved.revision,
                  !saved.piece.notes.isEmpty,saved.piece.notes.enumerated().allSatisfy({ i,n in
                      n.id==i && (21...108).contains(n.key) && (1...127).contains(n.velocity) &&
                      n.start.isFinite && n.start>=0 && n.end.isFinite && n.end>n.start
                  }) else {return nil}
            return restore(Passage(saved.piece),point)
        }
    }
    func read(for lesson:Passage)->(Passage,Int,PracticePoint)? {
        writer.sync {
            guard let data=try? Data(contentsOf:positionURL(lesson.piece)),
                  let point=try? PropertyListDecoder().decode(PracticePoint.self,from:data) else {return nil}
            return restore(lesson,point)
        }
    }
    private func restore(_ lesson:Passage,_ point:PracticePoint)->(Passage,Int,PracticePoint)? {
        var p=lesson
        guard (0...2).contains(point.hand),(1...125).contains(point.percent),
              point.selection.contains(point.sourceStep),point.selection.lowerBound>=0,
              point.selection.upperBound<=p.full.count else {return nil}
        p.markStart(at:point.selection.lowerBound)
        p.markEnd(at:point.selection.upperBound-1)
        p.filter(point.hand)
        guard p.hand==point.hand,let step=p.beats.firstIndex(where:{$0.sourceStep==point.sourceStep}) else {return nil}
        p.speed=Double(point.percent)/100
        p.loop=point.loop
        return (p,step,point)
    }
    func catalogBars()->[String:Int] {
        writer.sync {
            var bars=[String:Int]()
            let urls=(try? FileManager.default.contentsOfDirectory(at:positions,includingPropertiesForKeys:nil)) ?? []
            for url in urls where url.pathExtension=="plist" {
                guard let data=try? Data(contentsOf:url),
                      let point=try? PropertyListDecoder().decode(PracticePoint.self,from:data),
                      let id=point.catalogID,let bar=point.bar else {continue}
                bars[id]=bar
            }
            return bars
        }
    }
}

// The host chooses the passage boundaries and provides the live clock.
// The core owns the tempo follower, pending attacks and sounding notes.
final class PracticeBacking {
    private let handle=mpCreateBacking()!
    deinit {mpDestroyBacking(handle)}
    var sounding:Set<Int> {Set((0..<128).filter{mpSounding(handle,Int32($0))})}
    var busy:Bool {mpBusy(handle)}
    func stopNotes() {mpStopNotes(handle)}
    func release(_ key:Int) {mpRelease(handle,Int32(key))}

    func cue(_ p:Passage,step:Int,now:Double,intro:Bool=false,attack:Double?=nil) {
        guard p.hand != 0,(p.first...p.last).contains(step) else {return}
        let first=intro ? p.selection.lowerBound : p.beats[step].sourceStep
        let limit=intro ? p.beats[step].sourceStep :
            (step<p.last ? p.beats[step+1].sourceStep : p.selection.upperBound)
        let anchor=p.full[first].time
        let cutoff=p.selection.upperBound<p.full.count ? p.full[p.selection.upperBound].time : Double.infinity
        var interval=0.0
        if !intro && p.loop && step==p.first {
            let tail=p.full[p.beats[p.last].sourceStep..<p.selection.upperBound]
            let end=cutoff.isFinite ? cutoff : (tail.lazy.flatMap(\.notes).map(\.end).max() ?? anchor)
            interval=max(0.045,end-p.beats[p.last].time)
        }
        let notes=p.full[first..<limit].flatMap { beat in
            beat.notes.map{$0.coreNote(group:beat.sourceStep)}
        }
        let cue=MPCue(anchor:anchor,scoreTime:p.beats[step].time,cutoff:cutoff,
                      repeatInterval:interval,speed:p.speed,now:now,attack:attack ?? now,
                      hand:Int32(p.hand),intro:intro)
        mpCue(handle,notes,Int32(notes.count),cue)
    }
    func advance(to now:Double,player:Set<Int>)->[Event] {
        let keys=player.map{Int32($0)}
        var count:Int32=0
        let events=mpTick(handle,now,keys,Int32(keys.count),&count)
        return UnsafeBufferPointer(start:events,count:Int(count)).map {
            Event(time:$0.time,key:Int($0.key),value:Int($0.value))
        }
    }
}
