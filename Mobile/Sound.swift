import AVFoundation

let sounds:[(String,UInt8)]=[("Salamander Grand",0)]
struct AudioInfo {
    var id="",name="Loa",rate=0.0,frames=0
    static func current()->AudioInfo {
        let s=AVAudioSession.sharedInstance(), out=s.currentRoute.outputs.first
        return AudioInfo(id:out?.uid ?? "",name:out?.portName ?? "Loa",rate:s.sampleRate,
                         frames:Int((s.sampleRate*s.ioBufferDuration).rounded()))
    }
}

private final class Voices {
    let ref:OpaquePointer
    init(rate:Double) { ref=newVoices(rate) }
    deinit { dropVoices(ref) }
}

final class Instrument {
    static let bank:Result<Void,Error>=Result {
        for root in 0..<30 {
            let key=21+root*3
            let note=["A","C","Ds","Fs"][root%4]+String(key/12-1)
            for (layer,velocity) in [5,10,15].enumerated() {
                try autoreleasepool {
                    guard let url=Bundle.main.url(forResource:note+"v"+String(velocity),withExtension:"mp3",subdirectory:"Piano")
                    else { throw CocoaError(.fileNoSuchFile) }
                    let file=try AVAudioFile(forReading:url,commonFormat:.pcmFormatFloat32,interleaved:false)
                    guard file.processingFormat.channelCount==2,file.processingFormat.sampleRate==44100,
                          let pcm=AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:441000)
                    else { throw CocoaError(.fileReadCorruptFile) }
                    try file.read(into:pcm)
                    guard pcm.frameLength>4000,let samples=pcm.floatChannelData else {throw CocoaError(.fileReadCorruptFile)}
                    storeTone(Int32(root*3+layer),samples[0],samples[1],Int32(pcm.frameLength))
                }
            }
        }
    }
    let engine=AVAudioEngine()
    private var voices:Voices?
    private let room=AVAudioUnitReverb()
    private let eq=AVAudioUnitEQ(numberOfBands:1)
    let selected=0,hasGrand=true
    var color=0.0 {didSet{eq.bands[0].gain=Float(color*6)}}
    var space=9.0 {didSet{room.wetDryMix=Float(space)}}
    var volume=0.8 {didSet{engine.mainMixerNode.outputVolume=Float(volume)}}
    func start(offline:Bool=false,rate:Double=48000) throws {
        try Self.bank.get()
        let session=AVAudioSession.sharedInstance()
        if !offline {
            try session.setCategory(.playback,mode:.default)
            try? session.setPreferredSampleRate(48000)
            try? session.setPreferredIOBufferDuration(128.0/48000)
            try session.setActive(true)
        }
        let hz=offline ? rate:session.sampleRate
        guard hz>0,let fmt=AVAudioFormat(standardFormatWithSampleRate:hz,channels:2) else {throw CocoaError(.fileReadUnknown)}
        if offline {try engine.enableManualRenderingMode(.offline,format:fmt,maximumFrameCount:512)}
        let pool=Voices(rate:hz)
        voices=pool
        let source=AVAudioSourceNode(format:fmt) { [pool] _,_,count,buffers in
            let b=UnsafeMutableAudioBufferListPointer(buffers)
            guard b.count==2 else {return kAudio_ParamError}
            mixVoices(pool.ref,b[0].mData!.assumingMemoryBound(to:Float.self),
                      b[1].mData!.assumingMemoryBound(to:Float.self),Int32(count))
            return noErr
        }
        for node in [source as AVAudioNode,eq,room] { engine.attach(node) }
        engine.connect(source,to:eq,format:fmt)
        engine.connect(eq,to:room,format:fmt)
        engine.connect(room,to:engine.mainMixerNode,format:fmt)
        eq.bands[0].filterType = .highShelf
        eq.bands[0].frequency=2800
        eq.bands[0].bypass=false
        room.loadFactoryPreset(.mediumHall)
        room.wetDryMix=Float(space)
        engine.mainMixerNode.outputVolume=Float(volume)
        engine.prepare()
        try engine.start()
    }
    func play(_ key:Int,_ value:Int) { if let voices {postNote(voices.ref,Int32(key),Int32(value))} }
    func silence(){play(-2,0)}
    func select(_ i:Int,custom:URL?=nil)throws {
        if i != 0 || custom != nil {throw CocoaError(.fileReadUnsupportedScheme)}
    }
}
