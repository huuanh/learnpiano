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

enum Fingering {
    // Index by occurrence, not pitch. Two consecutive middle Cs can have different owners.
    // Preserve onset order here so the editor, practice and movie share exactly
    // the same step boundaries. Only the solver needs pitch order within a step.
    static func clusters(_ notes:[Strike])->[[Int]] {
        var groups=[[Int]]()
        var seen=Set<Int>()
        func joins(_ i:Int,_ first:Int)->Bool {
            let hit=notes[i], prev=notes[i-1]
            let width=hit.start-notes[first].start
            guard width<=0.105, !seen.contains(hit.key) else { return false }
            let gap=hit.start-prev.start
            let overlap=prev.end-hit.start
            if gap>=0.022 {
                // Short successive attacks with little overlap belong to a run.
                if overlap<=0.008 || overlap<gap*0.65 { return false }
                if (first..<i).contains(where:{ notes[$0].end-hit.start<gap*0.4 }) { return false }
                // A regular succession of legato attacks is also a run, even
                // when a player holds a key well into the next onset.
                for j in [i-2,i+1] where notes.indices.contains(j) {
                    let other=notes[j]
                    let near=j<i ? prev : hit
                    let interval=abs(other.start-near.start)
                    if interval>=gap*0.65 && interval<=gap*1.5 &&
                       abs(other.key-near.key)<=5 && abs(prev.key-hit.key)<=5 &&
                       min(hit.end-hit.start,prev.end-prev.start)<gap*2.6 { return false }
                }
            }
            if width<=0.065 { return true }
            // Slightly staggered hands or a rolled chord: only widen the
            // window for keys that stay down together, never for a fast scale.
            guard seen.count>=2 || abs(hit.key-prev.key)>=7 else { return false }
            return (first...i).allSatisfy { notes[$0].end-hit.start>=0.10 }
        }
        for i in notes.indices {
            if let first=groups.last?.first, joins(i,first) {
                groups[groups.count-1].append(i)
            } else {
                groups.append([i])
                seen.removeAll(keepingCapacity:true)
            }
            seen.insert(notes[i].key)
        }
        return groups
    }

    // Two distinct piano tracks (or channels within one track) provide useful
    // evidence even when the top line dips below the accompaniment.
    static func lanes(_ notes:[Strike])->[Int:PianoHand] {
        let tracks=Set(notes.map { $0.lane/16 })
        let byTrack=tracks.count==2
        let pools=Dictionary(grouping:notes,by:{ byTrack ? $0.lane/16 : $0.lane })
        guard pools.count==2 else { return [:] }
        let parts=pools.values.map { group -> (Int,[Strike]) in
            let keys=group.map(\.key).sorted()
            return (keys[keys.count/2],group)
        }.sorted { $0.0<$1.0 }
        guard parts[1].0-parts[0].0>=5 else { return [:] }
        var result=[Int:PianoHand]()
        for (i,part) in parts.enumerated() {
            for hit in part.1 { result[hit.lane] = i==0 ? .left : .right }
        }
        return result
    }

    private struct State {
        var cost:Double
        var left:Int, right:Int
        var parent:Int
        var split:Int
    }
    private struct Slice {
        var size:Int
        var lo:Int
        var hi:Int
        var center:Double { Double(lo+hi)/2 }
        var time:Double
        var end:Double
        var span:Int { hi-lo }
        init(_ group:ArraySlice<Int>, _ notes:[Strike]) {
            size=group.count
            lo=notes[group.first!].key
            hi=notes[group.last!].key
            time=group.map{ notes[$0].start }.min()!
            end=group.map{ notes[$0].end }.max()!
        }
        func position(_ hand:PianoHand)->Double {
            let bias=hand == .left ? center-54 : 66-center
            return max(0,bias)*0.105 + Double(max(0,span-9))*0.45
                + Double(max(0,span-12))*6 + Double(max(0,size-5))*30
        }
        func move(from last:Slice)->Double {
            let distance=abs(center-last.center)
            let timeGap=max(0,time-last.time)
            let active=time+0.065<last.end
            let stretch=max(0,max(hi,last.hi)-min(lo,last.lo)-12)
            let travel=(distance*0.14+max(0,distance-5)*0.48)/(1+timeGap*0.75)
            return travel+(active ? Double(stretch)*2.5+Double(max(0,size+last.size-5))*4 : 0)
        }
    }
    private struct Choice {
        let left:Int, right:Int
        let split:Int
        let cost:Double
        let explicit:[PianoHand]?
    }

    static func analyze(_ raw:[Strike], _ edits:Markings=Markings())->[Strike] {
        guard !raw.isEmpty else { return [] }
        var notes=raw
        for i in notes.indices {
            notes[i].id=i
            notes[i].finger=nil
            notes[i].review=false
        }
        let groups=clusters(notes).map { row in row.sorted { notes[$0].key<notes[$1].key } }
        let channels=lanes(notes)
        var slices=[Slice]()
        var paths=[[State]]()
        var previous=[State(cost:0,left:-1,right:-1,parent:0,split:0)]
        var alternatives=[[PianoHand]?]()
        func segment(_ indices:ArraySlice<Int>)->Int {
            if indices.isEmpty { return -1 }
            slices.append(Slice(indices,notes))
            return slices.count-1
        }
        for group in groups {
            let forced=group.map { edits.edits[$0]?.hand ?? edits.solo }
            let preferred=group.map { notes[$0].printedHand ?? channels[notes[$0].lane] }
            var choices=[Choice]()
            func choice(_ sides:[PianoHand],_ split:Int) {
                let l=segment(group.indices.compactMap{ sides[$0] == .left ? group[$0] : nil }[...])
                let r=segment(group.indices.compactMap{ sides[$0] == .right ? group[$0] : nil }[...])
                var score=0.0
                if l>=0 { score+=slices[l].position(.left) }
                if r>=0 { score+=slices[r].position(.right) }
                if l>=0 && r>=0 {
                    let gap=slices[r].lo-slices[l].hi
                    score+=2.7-Double(min(12,max(0,gap-4)))*0.43
                    if gap<=2 { score+=1 }
                }
                for i in group.indices where preferred[i] != nil && preferred[i] != sides[i] {
                    // A printed staff is stronger evidence than a MIDI channel.
                    // Keep the option of crossing hands and respect manual edits.
                    score += notes[group[i]].printedHand==nil ? 7 : 14
                }
                choices.append(Choice(left:l,right:r,split:split,cost:score,explicit:split<0 ? sides : nil))
            }
            for j in 0...group.count {
                let sides=group.indices.map { $0<j ? PianoHand.left : .right }
                if group.indices.allSatisfy({ forced[$0]==nil || forced[$0]==sides[$0] }) {
                    choice(sides,j)
                }
            }
            if choices.isEmpty || preferred.allSatisfy({$0 != nil}) {
                let explicit=group.indices.map { forced[$0] ?? preferred[$0] ?? (notes[group[$0]].key<60 ? .left : .right) }
                if choices.isEmpty || explicit != explicit.sorted(by:{$0.rawValue<$1.rawValue}) { choice(explicit,-1) }
            }
            alternatives.append(choices.first(where:{$0.explicit != nil})?.explicit)
            var next=[State]()
            for candidate in choices {
                var best=State(cost:.infinity,left:-1,right:-1,parent:0,split:candidate.split)
                for (j,old) in previous.enumerated() {
                    var cost=old.cost+candidate.cost
                    let l=candidate.left, r=candidate.right
                    if l>=0 && old.left>=0 { cost+=slices[l].move(from:slices[old.left]) }
                    if r>=0 && old.right>=0 { cost+=slices[r].move(from:slices[old.right]) }
                    if !paths.isEmpty {
                        let a=old.split, b=candidate.split
                        let prevGroup=groups[paths.count-1]
                        let wasSoloLeft=a==prevGroup.count
                        if a>=0 && b>=0 && a != b && group.count==prevGroup.count && group.count>1,
                           notes[group[0]].start-notes[prevGroup[0]].start<3,
                           zip(group,prevGroup).allSatisfy({abs(notes[$0.0].key-notes[$0.1].key)<=9}) {
                            cost+=3.0
                        }
                        if (a==0 && b==group.count) || (wasSoloLeft && b==0) {
                            let prev=a==0 ? old.right : old.left
                            let current=b==0 ? r : l
                            if prev>=0 && current>=0 {
                                let jump=abs(slices[prev].center-slices[current].center)
                                let dt=slices[current].time-slices[prev].time
                                cost+=max(0,4.6-jump*0.47)/max(1,dt)
                            }
                        }
                    }
                    if cost<best.cost {
                        best=State(cost:cost,left:l<0 ? old.left : l,right:r<0 ? old.right : r,parent:j,split:candidate.split)
                    }
                }
                next.append(best)
            }
            next.sort { $0.cost<$1.cost }
            paths.append(next)
            previous=next
        }
        var j=0
        for g in groups.indices.reversed() {
            let state=paths[g][j], indices=groups[g]
            let staggered=indices.count>1 && notes[indices.max()!].start-notes[indices.min()!].start>0.065
            let close=paths[g].count>1 && paths[g][1].cost-paths[g][0].cost<0.75
            for (pos,index) in indices.enumerated() {
                let side:PianoHand = state.split<0 ? alternatives[g]![pos] : (pos<state.split ? .left : .right)
                notes[index].hand=side
                let unspecified=edits.edits[index]?.hand==nil && edits.solo==nil
                let crossed=notes[index].printedHand.map{$0 != side} ?? false
                notes[index].review=unspecified && (crossed || staggered || state.split<0 || (close && channels[notes[index].lane]==nil))
            }
            j=state.parent
        }
        for side in PianoHand.allCases {
            let rows=groups.map { row in row.filter { notes[$0].hand==side } }.filter { !$0.isEmpty }
            fingers(rows,side,edits,&notes)
        }
        return notes
    }

    // Physical key centers measured in widths of one white key.
    private static let x:[Double]=(0..<128).map { n in
        Double(n/12)*7+[0.0,0.5,1,1.5,2,3,3.5,4,4.5,5,5.5,6][n%12]
    }
    private static let patterns:[[Int]] = (1..<32).map { mask in (1...5).filter { mask & (1<<($0-1)) != 0 } }
    private struct Position {
        var fingers:[Int]
        var cost:Double
        var prev:Int
        var held:[Int]=[]
    }
    private static func fingeringCost(_ row:[Int],_ fingers:[Int],_ notes:[Strike])->Double {
        var cost=0.0
        for k in row.indices {
            let f=fingers[k], n=notes[row[k]].key
            if black(n) { cost += f==1 ? 1.45 : f==5 ? 1.05 : 0 }
            if k==0 { continue }
            let d=abs(x[n]-x[notes[row[k-1]].key])
            let df=abs(f-fingers[k-1])
            let thumb=f==1 || fingers[k-1]==1
            let limit=Double(df)+(thumb ? 2.2 : 0.85)
            cost+=abs(d-Double(df))*0.72+max(0,d-limit)*5
        }
        if row.count>1 {
            let span=notes[row.last!].key-notes[row.first!].key
            if span>=7 {
                if !fingers.contains(1) { cost+=2.7 }
                if !fingers.contains(5) { cost+=2.2 }
            }
            if row.count==3 && span==7 && fingers[1] != 3 { cost+=1 }
        }
        return cost
    }
    private static func transition(_ a:[Int],_ b:[Int],_ fa:[Int],_ fb:[Int],_ notes:[Strike],_ side:PianoHand)->Double {
        let dt=notes[b[0]].start-notes[a[0]].start
        if dt>3.2 && a.allSatisfy({ notes[$0].end<=notes[b[0]].start }) { return 0 }
        let direction:Double = side == .right ? 1 : -1
        var total=0.0
        for j in b.indices {
            let hit=notes[b[j]], f=fb[j]
            var cheapest=Double.infinity
            for k in a.indices {
                let prev=notes[a[k]], old=fa[k]
                let distance=(x[hit.key]-x[prev.key])*direction
                let delta=Double(f-old)
                let d=abs(distance)
                var cost=abs(distance-delta)*0.68
                if hit.key==prev.key { cost=f==old ? 0 : 0.95 }
                else if d>0 {
                    // Break ties on a wide reach in favor of a relaxed 1–5 span.
                    if d>=4 && abs(delta)<4 && dt<0.8 { cost+=0.32 }
                    if old==f { cost+=d<3 ? 4.6 : 1.5 }
                    if distance*delta<0 {
                        let swap=distance>0 ? f==1 : old==1
                        let upper=max(f,old)
                        cost=swap && d<=2.5 ? (upper==3 ? 1.5 : upper==4 ? 1.95 : 3.2) : 4.8+d*0.25
                    }
                    if old==f {
                        // A chord can otherwise disguise an awkward 5→5 step:
                        // the nearest predecessor may be another finger.
                        if prev.end>hit.start+0.04 { total+=45 }
                        else if a.count>1 && b.count==1 && d<=2 && hit.start-prev.end<0.10 {
                            total+=3
                        }
                    }
                }
                cheapest=min(cheapest,cost)
            }
            total+=cheapest/max(1,dt*1.2)
        }
        return total
    }

    private static func fingers(_ rows:[[Int]],_ side:PianoHand,_ edits:Markings,_ notes:inout [Strike]) {
        var path=[[Position]](), indices=[[Int]]()
        func finish(_ result:inout [Strike]) {
            var j=0
            for k in path.indices.reversed() {
                let state=path[k][j]
                for (i,index) in indices[k].enumerated() {
                    result[index].finger=edits.edits[index]?.finger==0 ? nil : state.fingers[i]
                }
                j=state.prev
            }
            path.removeAll(keepingCapacity:true)
            indices.removeAll(keepingCapacity:true)
        }
        for row in rows {
            let presets=row.map { edits.edits[$0]?.finger ?? 0 }
            let stretch=notes[row.last!].key-notes[row.first!].key
            var options=[Position]()
            if stretch<=12 && row.count<=5 {
                for ascending in patterns where ascending.count==row.count {
                    let fs=side == .left ? Array(ascending.reversed()) : ascending
                    guard row.indices.allSatisfy({ presets[$0]==0 || fs[$0]==presets[$0] }) else { continue }
                    var local=fingeringCost(row,fs,notes)
                    if row.count==1 {
                        local += [0,0.055,0.025,0,0.065,0.085][fs[0]]
                        if indices.isEmpty && !black(notes[row[0]].key) { local += fs[0]==1 || fs[0]==5 ? 0 : 0.25 }
                    }
                    var best=Position(fingers:fs,cost:local,prev:0)
                    if let last=path.last,let previous=indices.last {
                        best.cost = .infinity
                        for (i,p) in last.enumerated() {
                            var candidate=p.cost+local+transition(previous,row,p.fingers,fs,notes,side)
                            // Returning to the same key in an alternating figure
                            // normally reuses its finger, even across a harmony change.
                            if row.count==1 && previous.count==1 && indices.count>=2 {
                                let prior=indices[indices.count-2]
                                if prior.count==1 && notes[prior[0]].key==notes[row[0]].key &&
                                   notes[previous[0]].key != notes[row[0]].key &&
                                   notes[row[0]].start-notes[prior[0]].start<1.6 &&
                                   path[path.count-2][p.prev].fingers[0] != fs[0] {
                                    candidate+=1.8
                                }
                            }
                            if candidate>=best.cost { continue }
                            for (k,f) in fs.enumerated() {
                                let held=p.held[f-1]
                                if held>=0 && notes[held].end>notes[row[k]].start+0.04 && notes[held].key != notes[row[k]].key {
                                    candidate+=55
                                }
                            }
                            if candidate<best.cost { best.cost=candidate;best.prev=i }
                        }
                    }
                    best.held=path.last?[best.prev].held ?? Array(repeating:-1,count:5)
                    for (k,f) in fs.enumerated() { best.held[f-1]=row[k] }
                    options.append(best)
                }
            }
            if options.isEmpty {
                finish(&notes)
                for i in row.indices {
                    notes[row[i]].review=true
                    notes[row[i]].finger=presets[i]>0 ? presets[i] : nil
                }
            } else {
                options.sort { $0.cost<$1.cost }
                path.append(options);indices.append(row)
            }
        }
        finish(&notes)
        // Long holds can outlast multiple groups. Suppress conflicting automatic
        // numbers rather than instructing the player to hold two keys with one finger.
        var holds=[Int:Int]()
        for index in rows.flatMap({$0}).sorted() {
            guard let f=notes[index].finger else { continue }
            if let old=holds[f], notes[old].key != notes[index].key, notes[old].end>notes[index].start+0.04 {
                notes[index].review=true
                if edits.edits[index]?.finger==nil { notes[index].finger=nil; continue }
                notes[old].review=true
                if edits.edits[old]?.finger==nil { notes[old].finger=nil }
            }
            holds[f]=index
        }
    }
}
