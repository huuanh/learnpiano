import AVFoundation

func verifyTouch() {
    let hits = [13,19,18,40,11,63,61,55,53,59,91,97,92,101,98]
    let p = TouchProfile.measure(hits)
    precondition(p == TouchProfile(soft:18,middle:59,strong:97))
    precondition(TouchProfile.measure(Array(repeating:90,count:15)) == nil)
    for mode in 0...2 {
        for profile in [nil,p] {
            let t = TouchProfile.table(mode:mode,profile:profile)
            precondition(t[0]==0 && t[1]>0 && t[127]==127 && t==t.sorted())
        }
    }
    let table = TouchProfile.table(mode:1,profile:p)
    precondition(table[18]==29 && table[59]==70 && table[97]==114)
    print("PASS • calibrated velocity curve")
}

func checkAcoustic() throws {
    let inst=Instrument()
    try inst.start(offline:true,rate:48000)
    guard inst.hasGrand else { print("SKIP • local Steinway not installed"); return }
    let engine=inst.engine
    let buf=AVAudioPCMBuffer(pcmFormat:engine.manualRenderingFormat,frameCapacity:512)!
    func block(_ frames:Int=64) throws {
        let status=try engine.renderOffline(AVAudioFrameCount(frames),to:buf)
        precondition(status == .success && buf.frameLength==frames)
    }
    inst.space=0
    func measure(_ n:Int,_ v:Int,_ blocks:Int=125) throws -> (Double,Int) {
        inst.silence()
        try block()
        inst.play(n,v)
        var sum=0.0, onset = -1
        for j in 0..<blocks {
            try block()
            for k in 0..<64 {
                let x=Double(buf.floatChannelData![0][k])
                let y=Double(buf.floatChannelData![1][k])
                sum+=(x*x+y*y)*0.5
                if onset<0 && abs(x)>0.0001 { onset=j*64+k }
            }
        }
        return (sqrt(sum/Double(blocks*64)),onset)
    }
    var attacks=[Int]()
    for n in 21...108 {
        for v in [24,50,76,114] {
            let m=try measure(n,v,30)
            precondition(m.0>0.0001 && m.1 >= 0)
            attacks.append(m.1)
        }
    }
    attacks.sort()
    print("88 keys x 4 dynamics, samples to -80 dBFS (p50/p95/max)",attacks[176],attacks[334],attacks.last!)
    var levels=[Double]()
    for v in 1...127 { levels.append(try measure(60,v).0) }
    print("C4 rms dB at v=10,30,50,70,90,110,127:",[10,30,50,70,90,110,127].map { Int(20*log10(levels[$0-1])) })
    let drops=zip(levels,levels.dropFirst()).map { 20*log10($1/$0) }
    print("C4 minimum dB increment per step",drops.min()!)
    precondition(drops.min()! >= 0)
    precondition(levels[120]>levels[60] && levels[60]>levels[25])
    func held(_ sustain:Bool) throws -> Float {
        inst.silence()
        if sustain { inst.play(-1,127) }
        inst.play(60,88)
        for _ in 0..<60 { try block() }
        inst.play(60,0)
        for _ in 0..<300 { try block() }
        let peak=(0..<64).map { abs(buf.floatChannelData![0][$0]) }.max()!
        inst.play(-1,0)
        return peak
    }
    let dry=try held(false),pedal=try held(true)
    print("Released vs held peak at 400 ms",dry,pedal)
    precondition(pedal>dry*10)
    inst.space=9
    for size in [32,64,128] {
        inst.silence()
        inst.play(-1,127)
        var times=[Double]()
        var peak:Float=0
        for j in 0..<3500 {
            if j%50==0 {
                let key=36+(j/50)%61
                inst.play(key,90)
                inst.play(key,0)
            }
            let t=clock()
            try block(size)
            if j>2000 { times.append((clock()-t)*1e6) }
            for k in 0..<size { peak=max(peak,abs(buf.floatChannelData![0][k])) }
        }
        times.sort()
        print(size,"frames, p95 render µs",Int(times[times.count*95/100]),"peak",peak)
        precondition(peak<1 && peak>0.02)
    }
    inst.silence()
    for _ in 0..<500 { try block(512) }
    let file = try AVAudioFile(forWriting:URL(fileURLWithPath:"Design/May-Steinway.wav"),settings:[
        AVFormatIDKey:kAudioFormatLinearPCM,AVSampleRateKey:48000,AVNumberOfChannelsKey:2,AVLinearPCMBitDepthKey:24,
        AVLinearPCMIsFloatKey:false,AVLinearPCMIsBigEndianKey:false])
    let events=demoSong()
    var idx=0
    for j in 0..<11250 {
        while idx<events.count && events[idx].time<=Double(j)/750 {
            inst.play(events[idx].key,events[idx].value)
            idx+=1
        }
        try block()
        try file.write(from:buf)
    }
    engine.stop()
    print("PASS • Steinway output, timing, dynamics and sustain")
}
