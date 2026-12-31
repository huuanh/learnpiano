import Foundation

// Every take has its own file. A crash can only interrupt a pending snapshot,
// never truncate the previous atomic write or overwrite a different recording.
final class TakeArchive {
    struct Entry: Identifiable {
        let id:URL
        let date:Date
    }
    let folder:URL
    private let writer=DispatchQueue(label:"piano.take.writer",qos:.utility)
    init(folder:URL = URL.applicationSupportDirectory.appending(path:"local.xiu.MayPiano/Takes")) {
        self.folder=folder
    }
    func newFile()->URL { folder.appending(path:UUID().uuidString+".json") }
    func entries() throws -> [Entry] {
        try writer.sync {
            let fm=FileManager.default
            guard fm.fileExists(atPath:folder.path) else {return []}
            return try fm.contentsOfDirectory(at:folder,includingPropertiesForKeys:[.contentModificationDateKey],
                                                options:.skipsHiddenFiles).compactMap { url in
                guard url.pathExtension=="json", UUID(uuidString:url.deletingPathExtension().lastPathComponent) != nil,
                      let date=try? url.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate else {return nil}
                return Entry(id:url,date:date)
            }.sorted { $0.date>$1.date }
        }
    }
    func write(_ events:[Event],to file:URL,final:Bool,failed:@escaping ()->Void) {
        guard events.contains(where:{$0.key>=0 && $0.value>0}) else {return}
        let save = { [folder] in
            do {
                try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
                try JSONEncoder().encode(events).write(to:file,options:.atomic)
            } catch { DispatchQueue.main.async { failed() } }
        }
        if final { writer.sync(execute:save) }
        else { writer.async { save() } }
    }
    func remove(_ entry:Entry) throws {
        try writer.sync { try FileManager.default.removeItem(at:entry.id) }
    }
    func read(_ entry:Entry) throws -> [Event] {
        var events=try writer.sync {
            try JSONDecoder().decode([Event].self,from:Data(contentsOf:entry.id))
        }
        var held=Set<Int>(), last=0.0
        for e in events {
            guard (-1...127).contains(e.key),(0...127).contains(e.value),
                  e.time.isFinite,e.time>=last,e.time<1e9 else {throw StudyError.unsupported}
            if e.key == -1 ? e.value>=64 : e.value>0 {held.insert(e.key)}
            else {held.remove(e.key)}
            last=e.time
        }
        guard events.contains(where:{$0.key>=0 && $0.value>0}) else {throw StudyError.empty}
        // A checkpoint taken while keys or pedal are held has no note-offs yet.
        for key in held.sorted() { events.append(Event(time:last+0.25,key:key,value:0)) }
        return events
    }
}

import SwiftUI

struct TakeHistory:View {
    @ObservedObject var s:Studio
    @State private var entries=[TakeArchive.Entry]()
    @State private var pending:TakeArchive.Entry?
    @State private var errorText=""
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Text("Bản thu trên máy").font(.title2.bold())
                Spacer()
                Button("Đóng"){ s.showTakes=false }
            }
            Text("Mở một bản để nghe, lưu MIDI hoặc chuyển thành bài tập.").font(.subheadline)
            if entries.isEmpty { Text("Chưa có bản thu.").foregroundStyle(.secondary) }
            List(entries) { entry in
                HStack {
                    Button {
                        do { try s.openTake(entry); s.showTakes=false }
                        catch {errorText="Không thể mở bản thu này."}
                    } label:{
                        Label(entry.date.formatted(date:.abbreviated,time:.standard),systemImage:"waveform")
                            .frame(maxWidth:.infinity,minHeight:42,alignment:.leading).contentShape(Rectangle())
                    }
                    Button(role:.destructive) { pending=entry } label:{
                        Image(systemName:"trash").frame(width:40,height:42)
                    }.accessibilityLabel("Xóa bản thu")
                }.buttonStyle(.borderless)
            }.listStyle(.plain)
            if !errorText.isEmpty { Text(errorText).foregroundStyle(.orange) }
        }.padding(20)
        #if os(macOS)
        .frame(width:460,height:420)
        #endif
        .onAppear { reload() }
        .alert("Xóa bản thu này khỏi máy?",isPresented:Binding(get:{pending != nil},set:{if !$0 {pending=nil}}),presenting:pending) { entry in
            Button("Xóa",role:.destructive) {
                do {try s.deleteTake(entry);reload()}
                catch {errorText="Không thể xóa bản thu."}
            }
            Button("Hủy",role:.cancel){}
        } message:{ entry in Text(entry.date.formatted(date:.abbreviated,time:.standard)) }
    }
    private func reload() {
        do { entries=try s.archive?.entries() ?? [] }
        catch {errorText="Không đọc được danh sách bản thu."}
    }
}
