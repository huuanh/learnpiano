import CoreMIDI
import AVFoundation
import Foundation

@main struct Checks {
    static func main() throws {
        verifyTouch()
        try checkStudy()
        try checkPracticeTools()
        try checkCoach()
        checkFollowing()
        try checkPracticeUpdates()
        try checkNotation()
        try checkSongbook()
        try checkHands()
        try checkScores()
        try checkPrintedMusic()
        try checkPerformanceHands()
        if CommandLine.arguments.contains("--live-silent") {
            let instrument=Instrument()
            instrument.volume=0
            try instrument.start()
            RunLoop.current.run(until:Date().addingTimeInterval(0.25))
            precondition(instrument.engine.isRunning)
            print("PASS • live engine (silent)",AudioInfo.current().description, "reported presentation ms",instrument.engine.outputNode.presentationLatency*1000)
            instrument.engine.stop()
        }
        if CommandLine.arguments.contains("--acoustic") { try checkAcoustic() }
        precondition(chord([48,55,60,64,67,71]) == "Cmaj7")
        precondition(chord([64,67,72]) == "C/E")
        precondition(chord([57,60,64]) == "Am")
        precondition(roland("LX-706 MIDI") && nektar("Impact GX61"))
        let s = Studio()
        s.practice = true
        for beat in lessons[0].beats(hand:0) {
            let keys=beat.keys
            for k in keys { s.press(k,90) }
            precondition(s.matched)
            for k in keys { s.press(k,0) }
        }
        precondition(s.step == 4)
        s.record()
        s.press(60,85)
        s.sustain(true,physical:false)
        s.stop()
        precondition(s.active.isEmpty && !s.pedal && s.take.count == 4)
        let seq = AVAudioSequencer()
        try seq.load(from:midiFile(demoSong(),program:0),options:[])
        precondition(abs(seq.tracks[0].lengthInSeconds - 12.2) < 0.01)
        print("PASS • chords, practice, note releases, sustain, SMF round-trip")
        if CommandLine.arguments.contains("--render") {
            let info = AudioInfo.current()
            print(info.name,info.description,info.options)
            for i in sounds.indices {
                let inst = Instrument()
                try inst.start(offline:true)
                if i==3 && !inst.hasGrand { continue }
                try inst.select(i)
                let engine = inst.engine
                let pcm = AVAudioPCMBuffer(pcmFormat:engine.manualRenderingFormat,frameCapacity:512)!
                inst.play(60,90)
                var peak = Float(0)
                for _ in 0..<30 {
                    let result = try engine.renderOffline(512,to:pcm)
                    if result == .success {
                        for i in 0..<Int(pcm.frameLength) { peak = max(peak,abs(pcm.floatChannelData![0][i])) }
                    }
                }
                inst.play(60,0)
                engine.stop()
                print(sounds[i].0,peak)
                precondition(peak > 0.0001 && peak < 1)
            }
            print("PASS • offline render")
        }
        if CommandLine.arguments.contains("--midi") {
            let input = Input()
            precondition(input.start())
            var source = MIDIEndpointRef()
            var dest = MIDIEndpointRef()
            precondition(MIDISourceCreateWithProtocol(input.client,"May Test GX61" as CFString,._1_0,&source) == 0)
            defer { MIDIEndpointDispose(source) }
            let bytes = NSMutableArray()
            precondition(MIDIDestinationCreateWithProtocol(input.client,"May Test LX706" as CFString,._1_0,&dest) { list,_ in
                for packet in list.unsafeSequence() {
                    for word in packet.sequence() {
                        DispatchQueue.main.async { bytes.add(NSNumber(value:word)) }
                    }
                }
            } == 0)
            defer { MIDIEndpointDispose(dest) }
            let out = Output()
            precondition(out.open(input.client,dest))
            precondition(input.connect(source))
            var events = [Int]()
            input.receive = { k,v,time in
                precondition(abs(clock()-time)<2)
                events += [k,v]
            }
            input.configure { n,v in precondition(out.send(n == -1 ? -64 : n,v)) }
            func send(_ words:[UInt32]) {
                var list = MIDIEventList()
                withUnsafeMutablePointer(to:&list) { ptr in
                    let pkt = MIDIEventListInit(ptr,._1_0)
                    _ = MIDIEventListAdd(ptr,MemoryLayout<MIDIEventList>.size,pkt,0,words.count,words)
                    precondition(MIDIReceivedEventList(source,ptr) == noErr)
                }
                RunLoop.current.run(until:Date().addingTimeInterval(0.5))
            }
            send([0x20903c62,0x20b0407f,0x20903c00,0x20b04000])
            print("Input:",events,"Output:",bytes)
            precondition(events == [60,98,-1,127,60,0,-1,0])
            precondition(bytes as? [UInt32] == [0x20903c62,0x20b0407f,0x20803c00,0x20b04000])
            print("PASS • virtual MIDI input → output")
            let recorder=Studio()
            recorder.record()
            input.receive=recorder.receiveMIDI
            var live=[Int]()
            input.configure { n,v in DispatchQueue.main.async { live += [n,v] } }
            precondition(input.setManualSustain(true))
            send([0x20b0407f,0x20b04000])
            precondition(live == [-1,127])
            precondition(input.setManualSustain(false))
            send([0x20903c62,0x20b07b00,0x20903e56,0x20b07800])
            precondition(live == [-1,127,-1,0,60,98,-2,123,62,86,-2,120])
            precondition(recorder.recording && recorder.active.isEmpty)
            precondition(recorder.take.filter{$0.key>=0}.map(\.key)==[60,60,62,62])
            recorder.stop()
            print("PASS • virtual MIDI pedal override and all-notes-off during capture")
        }
    }
}
