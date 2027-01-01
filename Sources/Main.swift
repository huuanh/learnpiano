import SwiftUI

struct Chip: View {
    var icon: String
    var label: String
    var color = Color.white
    var body: some View {
        HStack(spacing:8) {
            Image(systemName:icon).font(.system(size:14,weight:.medium))
            Text(label).font(.system(size:13,weight:.medium)).lineLimit(1)
        }.foregroundStyle(color).padding(.horizontal,13).frame(height:35)
            .background(.white.opacity(0.067),in:RoundedRectangle(cornerRadius:9))
    }
}

private struct PianoIcon: View {
    var body: some View {
        ZStack {
            Dusk()
            HStack(spacing:27) {
                ForEach([230,360,490,330,231],id:\.self) { h in
                    Capsule().fill(LinearGradient(colors:[.white,mint],startPoint:.top,endPoint:.bottom)).frame(width:80,height:Double(h))
                }
            }.shadow(color:panel.opacity(0.6),radius:28,y:12)
        }.frame(width:840,height:840).clipShape(RoundedRectangle(cornerRadius:194,style:.continuous))
        .frame(width:1024,height:1024)
    }
}

struct Console: View {
    @ObservedObject var s: Studio
    @State private var ports = false
    @State private var tone = false
    @State private var settings = false
    @State private var tab = 0
    func option(_ text: String, _ selected: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action:action) {
            HStack { Text(text); Spacer(); if selected { Image(systemName:"checkmark").foregroundStyle(mint) } }
                .padding(9).background(.white.opacity(selected ? 0.1 : 0.045),in:RoundedRectangle(cornerRadius:7))
        }.buttonStyle(.plain)
    }
    var connections: some View {
        VStack(alignment:.leading,spacing:10) {
            Text("Nguồn MIDI").font(.headline)
            ForEach(s.devices,id:\.0) { id,name in
                option(name,s.input.source == id) { s.choose(id); ports = false }
            }
            option("Bàn phím Mac / Chuột",s.input.source == 0) { s.choose(0); ports = false }
            Text("Cắm cáp dữ liệu vào USB Computer trên LX706 hoặc cổng USB trên GX61. Nếu có nhiều cổng GX61, chọn cổng nhận nốt.").fixedSize(horizontal:false,vertical:true).foregroundStyle(dim)
            Button("Quét lại thiết bị") { s.scan() }.foregroundStyle(mint)
        }.padding(18).frame(width:320)
    }
    var output: some View {
        VStack(alignment:.leading,spacing:9) {
            Text("Phát tiếng trên Mac").font(.headline)
            ForEach(s.hasGrand ? [3,0,1,2] : [0,1,2],id:\.self) { i in
                option(sounds[i].0,!s.external && !s.muted && s.customName == nil && s.sound==i) { s.select(i); tone = false }
            }
            Button("Mở tiếng piano SF2 / DLS · Bank 0, Preset 0…") { tone = false; s.loadBank() }.foregroundStyle(mint)
            Divider()
            option("Chỉ xem MIDI · Tắt tiếng Mac",s.muted) { s.direct(0); s.muted = true; tone = false }
            Text("LX706 tự phát tiếng khi Local Control bật. Chọn tiếng Mac nếu muốn nghe thử hoặc phát lại tại Mac.").foregroundStyle(dim).fixedSize(horizontal:false,vertical:true)
            Divider()
            Text("GX61 → MIDI Out · Kênh 1").font(.headline)
            if nektar(s.device ?? "") && !s.outs.isEmpty {
                ForEach(s.outs,id:\.0) { id,name in
                    option(name,s.external && s.output.endpoint==id) { s.direct(id); tone = false }
                }
                Text("Chọn cổng của Roland LX706. Tránh chọn cổng MIDI ảo nối ngược về đầu vào.").foregroundStyle(peach).fixedSize(horizontal:false,vertical:true)
            } else {
                Text("Cắm cả hai đàn và chọn GX61 làm nguồn để gửi nốt sang LX706.").foregroundStyle(dim).fixedSize(horizontal:false,vertical:true)
            }
        }.padding(18).frame(width:330)
    }
    var touchControls: some View {
        VStack(alignment:.leading,spacing:13) {
            HStack {
                Text("Lực phím").font(.headline)
                Spacer()
                Text("\(s.velocity)  →  \(s.mapped)").monospacedDigit().foregroundStyle(mint)
            }
            GeometryReader { g in
                let values = TouchProfile.table(mode:s.touch,profile:s.profile)
                let w=g.size.width, h=g.size.height
                Canvas { context,_ in
                    var grid=Path(), path=Path()
                    grid.move(to:CGPoint(x:0,y:h))
                    grid.addLine(to:CGPoint(x:w,y:0))
                    context.stroke(grid,with:.color(dim.opacity(0.6)),style:StrokeStyle(lineWidth:1,dash:[3,4]))
                    for i in 0...127 {
                        let pt=CGPoint(x:w*Double(i)/127,y:h*(1-Double(values[i])/127))
                        if i==0 { path.move(to:pt) } else { path.addLine(to:pt) }
                    }
                    context.stroke(path,with:.color(mint),lineWidth:2)
                    let x=w*Double(s.velocity)/127, y=h*(1-Double(s.mapped)/127)
                    context.fill(Path(ellipseIn:CGRect(x:x-4,y:y-4,width:8,height:8)),with:.color(peach))
                }
            }.frame(height:82).padding(10).background(.black.opacity(0.24),in:RoundedRectangle(cornerRadius:10))
            HStack(spacing:5) {
                ForEach(0..<3,id:\.self) { i in
                    Button { s.touch=i } label: {
                        Text(["Nhẹ","Cân bằng","Nặng"][i])
                            .frame(maxWidth:.infinity).padding(.vertical,8)
                            .foregroundStyle(i==s.touch ? mint : Color.white)
                            .background(i==s.touch ? mint.opacity(0.16) : .white.opacity(0.07),in:RoundedRectangle(cornerRadius:6))
                    }
                }
            }.disabled(s.muted)
            if let hits=s.calibration {
                Text("Bấm " + ["thật nhẹ","vừa tay","mạnh"][hits.count/5] + "  ·  \(hits.count%5)/5").foregroundStyle(peach).font(.headline)
                ProgressView(value:Double(hits.count),total:15)
                Button("Hủy hiệu chỉnh") { s.calibration=nil }
            } else {
                if let p=s.profile {
                    Text("Mốc lực đã lưu  ·  \(p.soft) / \(p.middle) / \(p.strong)").foregroundStyle(mint)
                }
                Text(s.device == nil ? "Cắm GX61 để đo lực gõ thực tế." : "Chơi 5 nốt nhẹ, 5 nốt vừa rồi 5 nốt mạnh, mỗi lần một phím.").fixedSize(horizontal:false,vertical:true).foregroundStyle(dim)
                HStack {
                    Button { s.calibrationHint=""; s.calibration=[] } label: { Chip(icon:"pianokeys",label:"Đo 15 nốt",color:mint) }.disabled(s.device == nil || s.playing || s.recording || s.muted)
                    Spacer()
                    Button("Đặt lại") { s.resetTouch() }
                }
                if !s.calibrationHint.isEmpty { Text(s.calibrationHint).fixedSize(horizontal:false,vertical:true).foregroundStyle(peach) }
            }
        }
    }
    var soundControls: some View {
        VStack(alignment:.leading,spacing:12) {
            Text(s.audio.name).font(.headline)
            Text(s.audio.description).monospacedDigit().foregroundStyle(mint)
            if s.sound==3 && s.hasGrand {
                TimelineView(.periodic(from:.now,by:1)) { _ in
                    Text("Steinway đang xử lý \(s.renderFrames) mẫu mỗi khối").font(.caption).foregroundStyle(dim)
                }
            }
            if s.audio.wireless {
                Text("Đầu ra không dây có thể gây trễ. Ưu tiên tai nghe có dây.").foregroundStyle(peach)
            } else if !s.audio.options.isEmpty {
                HStack(spacing:4) {
                    ForEach(s.audio.options,id:\.self) { n in
                        Button { s.requestBuffer(n) } label: {
                            Text("\(n)").font(.system(size:12,weight:.medium)).frame(maxWidth:.infinity).padding(.vertical,8).background(n == s.audio.frames ? mint.opacity(0.25) : .white.opacity(0.09),in:RoundedRectangle(cornerRadius:6))
                        }
                    }
                }.disabled(s.recording || s.playing)
                HStack {
                    Text(s.buffers.automatic ? "Tự động · GX61" : "Bộ đệm thiết bị").foregroundStyle(mint)
                    Spacer()
                    Button("Hoàn tác") { s.requestBuffer(0) }.disabled(!s.buffers.changed || s.recording || s.playing)
                }
                Text("Nếu rè, tăng lên 32 hoặc 64 mẫu. Chọn thủ công sẽ tắt tự động. Mây yêu cầu khôi phục bộ đệm khi thoát bình thường.").font(.caption).foregroundStyle(dim).fixedSize(horizontal:false,vertical:true)
            }
            if !s.bufferMessage.isEmpty { Text(s.bufferMessage).foregroundStyle(peach) }
            Divider()
            HStack { Text("Ấm"); Spacer(); Text("Màu âm").foregroundStyle(mint); Spacer(); Text("Sáng") }
            Slider(value:$s.color,in:-6...6,step:0.5)
            HStack { Text("Độ vang"); Spacer(); Text("\(Int(s.space))%").foregroundStyle(mint) }
            Slider(value:$s.space,in:0...45,step:1)
            Button("Về âm gốc") { s.color=0; s.space=9 }.foregroundStyle(mint)
        }.disabled(s.external || s.muted)
    }
    var controls: some View {
        VStack(alignment:.leading,spacing:15) {
            Picker("Thiết lập",selection:$tab) {
                Text("Âm thanh").tag(0)
                Text("Lực phím").tag(1)
                Text("Hiển thị").tag(2)
            }.pickerStyle(.segmented).labelsHidden()
            if tab==0 { soundControls }
            if tab==1 { touchControls }
            if tab==2 {
                Text("Bàn phím hiển thị").font(.headline)
                Picker("Số phím",selection:$s.range) {
                    ForEach(0..<3,id:\.self) { i in Text("\(ranges[i].count) phím").tag(i) }
                }.pickerStyle(.segmented).labelsHidden()
                Toggle("Hiện phím tắt Mac",isOn:$s.showKeys)
                Toggle("Đọc nốt Đô, Rê, Mi",isOn:$s.doReMi)
                Text("Khi tập bài, nhấn phím cách để nghe thử, tạm dừng hoặc phát tiếp. Khi chơi tự do, giữ phím cách để ngân tiếng. Nhấn Esc để dừng và nhả mọi nốt.").foregroundStyle(dim).fixedSize(horizontal:false,vertical:true)
            }
        }.padding(18).frame(width:365).onAppear { s.audio=AudioInfo.current() }
        .onDisappear { s.calibration=nil }
    }
    var top: some View {
        HStack(spacing:14) {
            Image(systemName:"cloud.moon.fill").symbolRenderingMode(.palette).foregroundStyle(mint,peach).font(.system(size:25))
            Text("Mây Piano").font(.system(size:20,weight:.semibold,design:.rounded))
            Spacer()
            Button { ports.toggle() } label: {
                Chip(icon:"pianokeys",label:s.device ?? "Kết nối MIDI",color:s.device == nil ? dim : mint)
            }.popover(isPresented:$ports) { connections }
            Image(systemName:"arrow.right").foregroundStyle(dim)
            Button { tone.toggle() } label: {
                Chip(icon:s.external ? "cable.connector" : s.muted ? "speaker.slash" : "waveform",label:s.route)
            }.popover(isPresented:$tone) { output }
            Spacer()
            if !s.external {
                Button { s.stop(); s.muted.toggle() } label: {
                    Image(systemName:s.muted || s.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width:22)
                }.help("Bật hoặc tắt tiếng Mac")
                Slider(value:$s.volume,in:0...1).frame(width:94).disabled(s.muted).accessibilityLabel("Âm lượng Mac")
            } else { Text("Âm lượng trên đàn").foregroundStyle(dim) }
            Button { settings.toggle() } label: {
                Image(systemName:"slider.horizontal.3").font(.system(size:17)).frame(width:32,height:32).background(.white.opacity(0.07),in:Circle())
            }.popover(isPresented:$settings) { controls }.help("Cảm giác phím và hiển thị")
        }.padding(.horizontal,26).frame(height:72).background(panel)
    }
    var scene: some View {
        ZStack(alignment:.leading) {
            Dusk()
            Lights(s:s)
            LinearGradient(colors:[Color(0x101528).opacity(0.58),Color(0x101528).opacity(0.48),.clear],startPoint:.leading,endPoint:UnitPoint(x:0.36,y:0.5))
                .allowsHitTesting(false)
            if s.practice { LessonPanel(s:s) }
            else {
                VStack(alignment:.leading,spacing:9) {
                    Text(s.demo ? "ĐANG NGHE MẪU" : s.playing ? "ĐANG PHÁT LẠI" : "CHƠI TỰ DO")
                        .font(.system(size:12,weight:.semibold)).tracking(2.4).foregroundStyle(mint)
                    Text(s.active.isEmpty ? "Chạm phím" : chord(s.active))
                        .font(.system(size:s.active.isEmpty ? 48 : 78,weight:.medium,design:.serif)).lineLimit(1).minimumScaleFactor(0.55)
                    Text(s.active.isEmpty ? (s.device == nil ? "Thử A · D · G hoặc cắm đàn qua USB" : "Bấm một phím trên đàn để bắt đầu") : s.noteText)
                        .font(.system(size:17,weight:.medium)).foregroundStyle(Color(0xe0e4f0)).lineLimit(2)
                    if !s.archiveMessage.isEmpty {Text(s.archiveMessage).font(.caption).foregroundStyle(peach)}
                }.shadow(color:.black.opacity(0.24),radius:8).frame(maxWidth:345,alignment:.leading).padding(.leading,42)
            }
            VStack {
                if !s.midiError.isEmpty || (!s.audioError.isEmpty && !s.external && !s.muted) {
                    Text(s.midiError.isEmpty ? s.audioError : s.midiError).padding(8).background(.black.opacity(0.65),in:Capsule()).foregroundStyle(peach)
                }
                Spacer()
                HStack(spacing:20) {
                    Label("\(ranges[s.range].count) phím",systemImage:"pianokeys")
                    HStack(spacing:4) {
                        Text("Lực nhấn  \(s.velocity)").monospacedDigit()
                        ForEach(0..<10,id:\.self) { i in
                            Capsule().fill(s.velocity*10 > i*127 ? mint : .white.opacity(0.23)).frame(width:3,height:12)
                        }
                    }
                    Spacer()
                    Circle().fill(s.pedal ? mint : dim.opacity(0.4)).frame(width:8,height:8)
                    Text(s.pedal ? "Pedal đang giữ" : "Pedal").padding(.leading,-13)
                }.font(.system(size:12,weight:.medium)).foregroundStyle(Color(0xdde3f3)).shadow(color:.black,radius:2).padding(.horizontal,26).padding(.bottom,15)
            }.padding(.top,12)
        }
    }
    var bottom: some View {
        HStack(spacing:13) {
            if s.practice { LessonBar(s:s) } else {
            Button { s.showLibrary=true } label: { Chip(icon:"books.vertical",label:"Học đàn",color:mint) }.disabled(s.recording || s.playing)
            Button { s.stop() } label: { Text("Ngắt nốt  ⎋").foregroundStyle(dim) }.help("Dừng mọi nốt và pedal (Esc)")
            Spacer()
            Button {
                if s.recording { s.stop() }
                else if !s.take.isEmpty && !s.saved { s.replace = true }
                else { s.record() }
            } label: { Chip(icon:s.recording ? "stop.fill" : "record.circle",label:s.recording ? "Dừng thu" : "Thu MIDI",color:Color(0xff9399)) }.disabled(s.playing)
            TimelineView(.periodic(from:.now,by:0.2)) { _ in
                let sec = Int(s.elapsed)
                Text(String(format:"%02d:%02d",sec/60,sec%60)).font(.system(size:16,weight:.medium,design:.monospaced))
            }
            Button { s.playing ? s.stop() : s.play(false) } label: {
                Chip(icon:s.playing ? "stop.fill" : "play.fill",label:s.playing ? "Dừng" : "Nghe lại",color:mint)
            }.disabled(!s.playing && (s.take.isEmpty || s.recording || s.muted))
            Button {s.showTakes=true} label:{Image(systemName:"clock.arrow.circlepath").font(.title3)}
                .disabled(s.recording || s.playing).help("Bản thu trên máy")
            Button { s.save() } label: { Image(systemName:"square.and.arrow.down").font(.title3).frame(width:27,height:35) }
                .foregroundStyle(s.take.isEmpty || s.saved || s.recording ? Color.white : peach)
                .disabled(s.take.isEmpty || s.recording || s.playing).help("Lưu bản thu .mid trước khi thoát")
            Button {
                do {
                    s.stop()
                    s.passage=Passage(try Piece.from(s.take,title:"Bài của tôi").restored())
                    s.showVideo=true
                } catch { NSAlert(error:error).runModal() }
            } label: { Chip(icon:"video.fill",label:"Xuất video",color:peach) }.disabled(s.take.isEmpty || s.playing || s.recording)
            Spacer()
            Button { s.demo ? s.stop() : s.play(true) } label: {
                Chip(icon:s.demo ? "stop.fill" : "headphones",label:s.demo ? "Dừng mẫu" : "Nghe mẫu",color:peach)
            }.disabled(s.recording || s.muted || (s.playing && !s.demo))
            }
        }.padding(.horizontal,26).frame(height:78).background(panel)
    }
    var body: some View {
        VStack(spacing:0) {
            top
            scene
            Rectangle().fill(mint.opacity(0.6)).frame(height:2)
            Keyboard(s:s).frame(height:165)
            bottom
        }.background(panel).foregroundStyle(.white).buttonStyle(.plain).tint(mint).environment(\.colorScheme,.dark)
        .sheet(isPresented:$s.showScorePage) { ScorePage(s:s) }
        .sheet(isPresented:$s.showReport,onDismiss:{s.stop()}) { PracticeReport(s:s) }
        .sheet(isPresented:$s.showTakes) { TakeHistory(s:s) }
        .sheet(isPresented:$s.showLibrary) { LibraryView(s:s) }
        .sheet(isPresented:$s.showFingers) {
            HandEditor(s.passage.piece,time:s.current?.time ?? s.passage.beats[s.passage.first].time) { s.applyFingers($0) }
        }
        .sheet(isPresented:$s.showVideo) { VideoSheet(s:s,passage:s.passage) }
        .alert("Thu bản mới?",isPresented:$s.replace) {
            Button("Hủy",role:.cancel) {}
            Button("Thu mới",role:.destructive) { s.record() }
        } message: { Text("Bản đã tự lưu vẫn có trong lịch sử. Nếu máy báo lỗi tự lưu, hãy lưu MIDI trước.") }
    }
}

@main
struct MayPiano: App {
    @StateObject var studio = Studio()
    init() {
        if CommandLine.arguments.contains("--preview") {
            let s = Studio()
            s.fixedTime = 100
            s.devices = [(1,"Impact GX61")]
            s.input.source = 1
            s.outs = [(2,"Roland LX706")]
            s.external = true
            s.output.endpoint = 2
            s.active = [48,55,60,64,67,71]
            s.velocity = 89
            s.pedal = true
            s.traces = [48,55,60,64,67,71].enumerated().map { i,n in Trail(key:n,start:97.35+Double(i)*0.33) }
            for (i,n) in [45,52,57,60,64,69,72,76].enumerated() {
                s.traces.append(Trail(key:n,start:95.63+Double(i)*0.24,end:96.15+Double(i)*0.24))
            }
            s.audio = AudioInfo(id:0,name:"Tai nghe có dây",rate:48000,frames:512,wireless:false,options:[32,64,128,256])
            s.external = false
            s.sound = 3
            let panels = ImageRenderer(content:HStack(alignment:.top,spacing:16) {
                Console(s:s).soundControls.frame(width:329).padding(18).background(panel,in:RoundedRectangle(cornerRadius:16))
                Console(s:s).touchControls.frame(width:329).padding(18).background(panel,in:RoundedRectangle(cornerRadius:16))
            }.padding(18).background(Color(0x0a0e18)).foregroundStyle(.white).buttonStyle(.plain).tint(mint).environment(\.colorScheme,.dark))
            panels.scale = 2
            try! NSBitmapImageRep(cgImage:panels.cgImage!).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"Design/GX61.png"))
            s.external = true
            let icon = ImageRenderer(content:PianoIcon())
            try! NSBitmapImageRep(cgImage:icon.cgImage!).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"Design/Mark.png"))
            for name in ["Choi","Tap"] {
                if name == "Tap" {
                    s.practice = true
                    s.passage=Passage(lessons[6])
                    s.step = 2
                    s.external = false
                    s.sound = 3
                    s.active = []
                    s.traces = []
                    s.pedal = false
                }
                let r = ImageRenderer(content:Console(s:s).frame(width:1140,height:720))
                r.scale = 1.5
                let png = NSBitmapImageRep(cgImage:r.cgImage!).representation(using:.png,properties:[:])!
                try! png.write(to:URL(fileURLWithPath:"Design/\(name).png"))
            }
            exit(0)
        }
    }
    var body: some Scene {
        Window("Mây Piano",id:"studio") {
            Console(s:studio).frame(minWidth:1030,minHeight:625)
                .onAppear { studio.setup(); studio.syncRoute(); studio.tuneGX61() }
                .onDisappear { studio.stop(); studio.savePractice(flush:true); studio.input.configure(nil); studio.buffers.restore() }
                .onReceive(NotificationCenter.default.publisher(for:NSApplication.willTerminateNotification)) { _ in studio.shutdown() }
        }.defaultSize(width:1140,height:720).windowResizability(.contentMinSize)
    }
}
