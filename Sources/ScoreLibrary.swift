import Foundation
import CryptoKit
import PDFKit
import ImageIO
import UniformTypeIdentifiers

struct ScoreIssue: LocalizedError {
    let reason:String
    init(_ reason:String) { self.reason=reason }
    var errorDescription:String? { reason }
}

struct ScoreFile:Identifiable,Codable,Equatable {
    let id:String
    let title:String
    let format:String
    let pages:Int
    let added:Date
}

struct ScoreBatch {
    var added=[ScoreFile]()
    var duplicates=0
    var problems=[String]()
    var summary:String {
        if problems.isEmpty && duplicates==0 { return "Đã thêm \(added.count) bài." }
        return "Đã thêm \(added.count)  ·  Trùng \(duplicates)  ·  Lỗi \(problems.count)"
    }
}

struct ScoreLibrary {
    let root:URL
    init(root:URL = URL.applicationSupportDirectory.appending(path:"local.xiu.MayPiano/Sheets")) {
        self.root=root
    }
    func folder(_ item:ScoreFile)->URL { root.appending(path:item.id) }
    func source(_ item:ScoreFile)->URL { folder(item).appending(path:item.format=="PDF" ? "page.pdf" : "page.png") }
    func all() throws ->[ScoreFile] {
        let fm=FileManager.default
        guard fm.fileExists(atPath:root.path) else { return [] }
        let urls=try fm.contentsOfDirectory(at:root,includingPropertiesForKeys:nil,options:.skipsHiddenFiles)
        return urls.compactMap { url -> ScoreFile? in
            guard let data=try? Data(contentsOf:url.appending(path:"info.json")),
                  let item=try? JSONDecoder().decode(ScoreFile.self,from:data),
                  item.id==url.lastPathComponent, fm.fileExists(atPath:source(item).path) else { return nil }
            return item
        }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
    func add(_ urls:[URL])->ScoreBatch {
        var report=ScoreBatch()
        for url in urls {
            do {
                let item=try autoreleasepool { try addOne(url) }
                if let item { report.added.append(item) } else { report.duplicates+=1 }
            } catch { report.problems.append(url.lastPathComponent+" — "+error.localizedDescription) }
        }
        return report
    }
    private func addOne(_ url:URL)throws->ScoreFile? {
        let fm=FileManager.default
        let data=try Data(contentsOf:url,options:.mappedIfSafe)
        let id=SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined()
        let dest=root.appending(path:id)
        if fm.fileExists(atPath:dest.appending(path:"info.json").path) { return nil }
        try fm.createDirectory(at:root,withIntermediateDirectories:true)
        let tmp=root.appending(path:"."+UUID().uuidString)
        try fm.createDirectory(at:tmp,withIntermediateDirectories:false)
        defer { try? fm.removeItem(at:tmp) }
        let isPDF=url.pathExtension.lowercased()=="pdf"
        let pages:Int
        if isPDF {
            guard let pdf=PDFDocument(data:data), !pdf.isLocked, pdf.pageCount>0 else {
                throw ScoreIssue("PDF bị khóa hoặc không có trang đọc được.")
            }
            pages=pdf.pageCount
            try data.write(to:tmp.appending(path:"page.pdf"))
        } else {
            let options:[CFString:Any]=[kCGImageSourceCreateThumbnailFromImageAlways:true,
                                        kCGImageSourceCreateThumbnailWithTransform:true,
                                        kCGImageSourceThumbnailMaxPixelSize:5000]
            guard let input=CGImageSourceCreateWithData(data as CFData,nil),
                  let page=CGImageSourceCreateThumbnailAtIndex(input,0,options as CFDictionary),
                  let output=CGImageDestinationCreateWithURL(tmp.appending(path:"page.png") as CFURL,UTType.png.identifier as CFString,1,nil)
            else { throw ScoreIssue("Không đọc được ảnh.") }
            CGImageDestinationAddImage(output,page,nil)
            guard CGImageDestinationFinalize(output) else { throw ScoreIssue("Không lưu được ảnh.") }
            pages=1
        }
        let item=ScoreFile(id:id,title:url.deletingPathExtension().lastPathComponent,format:isPDF ? "PDF" : "Ảnh",pages:pages,added:Date())
        try JSONEncoder().encode(item).write(to:tmp.appending(path:"info.json"))
        try fm.moveItem(at:tmp,to:dest)
        return item
    }
    #if os(macOS)
    func trash(_ item:ScoreFile) throws {
        try FileManager.default.trashItem(at:folder(item),resultingItemURL:nil)
    }
    #endif
}
