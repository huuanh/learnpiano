import Foundation
import AudioToolbox

// Engraving clock is independent of playback seconds, velocity and practice speed.
struct Meter:Codable,Equatable {
    let count:Int
    let unit:Int
    init(_ count:Int=4,_ unit:Int=4) {
        self.count=(1...64).contains(count) ? count:4
        self.unit=[1,2,4,8,16,32].contains(unit) ? unit:4
    }
    var length:Double { Double(count)*4/Double(unit) }
    var group:Int { (count>=6 && count%3==0 && unit>=8 ? 3:1)*384/unit }
    var label:String { "\(count)/\(unit)" }
}

struct MeasureSpec:Codable {
    var start:Double
    let length:Double
    let meter:Meter
}

struct WrittenTime:Codable {
    var positions:[Range<Double>]
    var measures:[MeasureSpec]
    var estimated=false
    var openingBPM:Double?
    // Optional notated tie within a sustained strike, keyed by note ID.
    // It changes the engraving only, never playback or the practice steps.
    var tieAfterTicks:[Int:Int]?
    var sharpBars:Set<Int>?

    static func regular(_ positions:[Range<Double>],changes:[(Double,Meter)]=[],pickup:Double=0,
                        end:Double=0,estimated:Bool=false)->WrittenTime {
        let limit=max(end,positions.map(\.upperBound).max() ?? 0)
        var bars=[MeasureSpec]()
        var i=0,at=0.0,meter=Meter()
        while at<limit-0.0001 && bars.count<8192 {
            while i<changes.count && changes[i].0<=at+0.0001 {meter=changes[i].1;i+=1}
            let length=at==0 && pickup>0 ? pickup:meter.length
            let next=min(at+length,i<changes.count ? changes[i].0:Double.infinity)
            bars.append(.init(start:at,length:next-at,meter:meter))
            at=next
        }
        return WrittenTime(positions:positions,measures:bars,estimated:estimated)
    }

    static func midi(_ sequence:MusicSequence,notes:[Strike],pickup:Double,end:Double)throws->WrittenTime {
        var changes=[(Double,Meter)]()
        var openingBPM = 120.0
        var tempo:MusicTrack?,it:MusicEventIterator?
        if MusicSequenceGetTempoTrack(sequence,&tempo)==noErr,let tempo,
           NewMusicEventIterator(tempo,&it)==noErr,let it {
            defer { DisposeMusicEventIterator(it) }
            var more:DarwinBoolean=false
            while MusicEventIteratorHasCurrentEvent(it,&more)==noErr && more.boolValue {
                var type:MusicEventType=0,size:UInt32=0,beat=0.0
                var data:UnsafeRawPointer?
                guard MusicEventIteratorGetEventInfo(it,&beat,&type,&data,&size)==noErr else {break}
                if type == kMusicEventType_ExtendedTempo, beat == 0, let data,
                   size >= MemoryLayout<ExtendedTempoEvent>.size {
                    let bpm = data.loadUnaligned(as: ExtendedTempoEvent.self).bpm
                    if bpm.isFinite && bpm > 0 { openingBPM = bpm }
                }
                if type==kMusicEventType_Meta,let data,size>=10,beat.isFinite,beat>=0 {
                    let bytes=data.assumingMemoryBound(to:UInt8.self)
                    // MIDIMetaEvent contains a four-byte type header and UInt32 length.
                    if bytes[0]==0x58,bytes[8]>0,bytes[9]<=5 {
                        changes.append((beat,Meter(Int(bytes[8]),1<<Int(bytes[9]))))
                    }
                }
                if MusicEventIteratorNextEvent(it) != noErr {break}
            }
        }
        func quarter(_ t:Double)throws->Double {
            var b=0.0
            guard MusicSequenceGetBeatsForSeconds(sequence,t,&b)==noErr,b.isFinite,b>=0 else {throw StudyError.unsupported}
            return b
        }
        let positions=try notes.map { note -> Range<Double> in
            let a=try quarter(note.start),b=try quarter(note.end)
            return a..<max(a,b)
        }
        var timing = regular(positions,changes:changes,pickup:pickup,end:end,estimated:changes.isEmpty)
        timing.openingBPM = openingBPM
        return timing
    }
}

struct Notation {
    static let q=96
    struct Value:Equatable {
        let base:Int // whole = 384, quarter = 96
        var dots=0
        var triplet=false
        var ticks:Int { triplet ? base*2/3 : base + (dots>0 ? base/2:0) + (dots==2 ? base/4:0) }
        var flags:Int { max(0,base.leadingZeroBitCount-96.leadingZeroBitCount) }
    }
    struct Mark {
        let tick:Int
        let end:Int
        let value:Value
        let hand:PianoHand
        var keys:[Int]
        var step:Int?
        var tieIn=false
        var tieOut=false
        var fullRest=false
        var voice=0
        var rest:Bool {keys.isEmpty}
    }
    struct Bar {
        var index:Int
        let start:Int
        let length:Int
        let meter:Meter
        var sharps=false
        var marks=[Mark]()
        var columns=[Int]()
        var steps=[Int]()
        var width:Double {
            let signs=marks.filter{$0.keys.contains(where:black)}.count
            return Double(18+max(2,columns.count)*29 + min(7,signs)*6 + (marks.contains{$0.value.flags>1} ? 14:0))
        }
    }
    var bars=[Bar]()
    var stepBar=[Int]()
    var stepTick=[Int]()
    let estimated:Bool
    private static let values:[Value] = [384,192,96,48,24,12,6].flatMap { n -> [Value] in
        var v=[Value(base:n)]
        if n>=12 { v.append(Value(base:n,dots:1)) }
        if n>=24 { v.append(Value(base:n,dots:2)) }
        return v
    }.sorted{$0.ticks>$1.ticks}

    private static func split(_ start:Int,_ end:Int,group:Int,rest:Bool,triplets:Set<Int>)->[(Int,Value)] {
        var t=start,parts=[(Int,Value)]()
        while t<end {
            let quarter=t/q
            let tuple=triplets.contains(quarter)
            let stop=tuple ? min(end,(quarter+1)*q) : min(end,triplets.filter{$0>quarter}.min().map{$0*q} ?? end)
            let left=stop-t
            var size=left
            if !tuple && t%group != 0 && t/group != (stop-1)/group {
                if rest || !values.contains(where:{$0.ticks==left && t%$0.base==0}) {
                    size=min(size,group-t%group)
                }
            }
            if rest && t%group==0 && size>group && size%group != 0 {size-=size%group}
            let options=tuple ? [96,48,24,12,6].map{Value(base:$0,triplet:true)}:values
            guard let value=options.first(where:{$0.ticks<=size && (!rest || $0.dots<2)}) else {break}
            parts.append((t,value))
            t+=value.ticks
        }
        return parts
    }

    init(_ piece:Piece,_ beats:[Beat]) {
        // Unmetered live events use the same 120 BPM clock as MIDI export.
        let origin=piece.notes.first?.start ?? 0
        let timing=piece.written ?? WrittenTime.regular(piece.notes.map {
            (($0.start-origin)*2)..<(($0.end-origin)*2)
        },estimated:true)
        let live=piece.written==nil
        estimated=timing.estimated
        for m in timing.measures where m.length.isFinite && m.length>0 && m.length<=256 && m.start>=0 && m.start<1e8 {
            let start=Int((m.start*96).rounded())
            let length=Int((m.length*96).rounded())
            guard length>0 else {continue}
            bars.append(Bar(index:bars.count,start:start,length:length,meter:m.meter))
        }
        if bars.isEmpty {bars=[Bar(index:0,start:0,length:384,meter:Meter())]}
        stepBar=Array(repeating:0,count:beats.count)
        stepTick=stepBar
        struct Span {
            let key:Int,hand:PianoHand,step:Int,start:Int,end:Int
            let incoming:Bool,outgoing:Bool
        }
        var parts=[[Span]](repeating:[],count:bars.count)
        var cursor=0
        for (i,beat) in beats.enumerated() {
            for note in beat.notes where timing.positions.indices.contains(note.id) {
                let pos=timing.positions[note.id]
                let a=Int((min(1e8,max(0,pos.lowerBound))*96).rounded())
                let b=max(a+1,Int((min(1e8,max(0,pos.upperBound))*96).rounded()))
                while cursor+1<bars.count && bars[cursor+1].start<=a {cursor+=1}
                if note.id==beat.notes.first?.id {
                    stepBar[i]=cursor
                    stepTick[i]=a-bars[cursor].start
                    bars[cursor].steps.append(i)
                }
                var j=cursor
                while j<bars.count && bars[j].start<b {
                    let x=bars[j].start,len=bars[j].length
                    var from=max(a,x)
                    let to=min(b,x+len)
                    if let offset=timing.tieAfterTicks?[note.id],offset>from-a,offset<to-a {
                        parts[j].append(Span(key:note.key,hand:note.hand,step:i,start:from-x,end:a+offset-x,
                                             incoming:from>a,outgoing:true))
                        from=a+offset
                    }
                    parts[j].append(Span(key:note.key,hand:note.hand,step:i,start:from-x,end:to-x,
                                         incoming:from>a,outgoing:b>to))
                    j+=1
                }
            }
        }
        for j in bars.indices {
            var bar=bars[j]
            bar.sharps=piece.preferSharps || timing.sharpBars?.contains(j)==true
            let len=bar.length,group=bar.meter.group
            let raw=parts[j]
            let onsets=Set(raw.map(\.start))
            let triplets=Set(onsets.compactMap { t -> Int? in
                let base=t/96*96
                return onsets.contains(base+32) && onsets.contains(base+64) && !onsets.contains(base+48) ? t/96:nil
            })
            // MIDI humanization is snapped only for engraving, never for playback.
            func snap(_ t:Int)->Int {
                if t>=len {return len}
                let unit=triplets.contains(t/96) ? 16 : live ? 12:6
                return min(len,((t+unit/2)/unit)*unit)
            }
            for i in bar.steps {stepTick[i]=min(max(0,len-6),snap(stepTick[i]))}
            for side in PianoHand.allCases {
                let spans=raw.filter{$0.hand==side}.sorted{ $0.start==$1.start ? $0.end>$1.end:$0.start<$1.start }
                var covered=0
                func rests(_ from:Int,_ to:Int) {
                    if from==0 && to==len && abs(bar.meter.length*96-Double(len))<1 {
                        bar.marks.append(Mark(tick:0,end:len,value:Value(base:384),hand:side,keys:[],fullRest:true))
                        return
                    }
                    for (x,value) in Self.split(from,to,group:group,rest:true,triplets:triplets) {
                        bar.marks.append(Mark(tick:x,end:x+value.ticks,value:value,hand:side,keys:[]))
                    }
                }
                for span in spans {
                    let a=min(max(0,len-6),snap(span.start))
                    let b=min(len,max(a+(triplets.contains(a/96) ? 16:6),snap(span.end)))
                    if a>covered {rests(covered,a)}
                    covered=max(covered,b)
                    let values=Self.split(a,b,group:group,rest:false,triplets:triplets)
                    for (k,part) in values.enumerated() {
                        let (t,value)=part
                        let incoming=k>0 || span.incoming, outgoing=k+1<values.count || span.outgoing
                        if let index=bar.marks.lastIndex(where:{$0.hand==side && $0.tick==t && $0.value==value &&
                            $0.step==span.step && $0.tieIn==incoming && $0.tieOut==outgoing}) {
                            bar.marks[index].keys.append(span.key)
                        } else {
                            bar.marks.append(Mark(tick:t,end:t+value.ticks,value:value,hand:side,keys:[span.key],
                                                  step:span.step,tieIn:incoming,tieOut:outgoing))
                        }
                    }
                }
                if covered<len {rests(covered,len)}
            }
            bar.marks.sort{$0.tick==$1.tick ? ($0.keys.first ?? 0)<($1.keys.first ?? 0):$0.tick<$1.tick}
            for i in bar.marks.indices where !bar.marks[i].rest {
                let m=bar.marks[i]
                let overlap=bar.marks.filter{!$0.rest && $0.hand==m.hand && $0.tick<m.end && $0.end>m.tick}
                if overlap.count>1 {
                    let low=overlap.compactMap{$0.keys.min()}.min()
                    bar.marks[i].voice=m.keys.min()==low ? -1:1
                }
            }
            bar.columns=Set(bar.marks.filter{!$0.fullRest}.map(\.tick)).sorted()
            bars[j]=bar
        }
    }
}
