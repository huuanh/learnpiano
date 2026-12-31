import AVFoundation
import Foundation

// Exercise the same decoded samples and mixer as iOS, without opening a device.
var worst=0.0, drop=0.0, peak:Float=0
let count=8192
var l=[Float](repeating:0,count:count),r=l
for root in 0..<30 {
    let key=21+root*3
    let name=["A","C","Ds","Fs"][root%4]+String(key/12-1)
    for (layer,v) in [5,10,15].enumerated() {
        let url=URL(fileURLWithPath:"Mobile/Piano/\(name)v\(v).mp3")
        let file=try AVAudioFile(forReading:url,commonFormat:.pcmFormatFloat32,interleaved:false)
        let b=AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:441000)!
        try file.read(into:b)
        let samples=b.floatChannelData!
        storeTone(Int32(root*3+layer),samples[0],samples[1],Int32(b.frameLength))
    }
    var previous=0.0
    for v in 1...127 {
        let synth=newVoices(44100)!
        postNote(synth,Int32(key),Int32(v))
        mixVoices(synth,&l,&r,Int32(count))
        dropVoices(synth)
        var sum=0.0
        for i in l.indices {
            peak=max(peak,abs(l[i]),abs(r[i]))
            sum+=Double(l[i]*l[i]+r[i]*r[i])
        }
        precondition(sum.isFinite && sum>0)
        if v>=30 {
            let db=10*log10(sum/previous)
            worst=max(worst,abs(db))
            drop=min(drop,db)
        }
        previous=sum
    }
}
print(String(format:"30 roots × 127 velocities • peak %.3f • max adjacent change (30–127) %.3f dB • largest drop %.3f dB",peak,worst,drop))
precondition(peak<=1 && worst<1.0 && drop > -0.25)
