import Foundation

struct WorkbookExercise: Decodable, Identifiable {
    let id: String
    let title: String
    let lesson: String
    let bookPage: Int
    let pages: Int
    let referenceOnly: Bool?
    let barsToCheck: [String]?
    var pageLabel: String {
        pages == 1 ? "Trang \(bookPage)" : "Trang \(bookPage)–\(bookPage + pages - 1)"
    }

    let rightFingers: [Int]?
    let leftFingers: [Int]?

    static func catalog(in folder: URL) throws -> [Self] {
        let data = try Data(contentsOf: folder.appending(path: "index.json"))
        return try JSONDecoder().decode([Self].self, from: data)
    }

    func piece(in folder: URL) throws -> Piece {
        let data = try Data(contentsOf: folder.appending(path: id + ".json"))
        let score = try JSONDecoder().decode(SheetScore.self, from: data)
        var piece = try score.piece(title)
        piece.catalogID = id
        for (lane, fingers) in [(1, rightFingers), (2, leftFingers)] {
            guard let fingers else { continue }
            let indices = piece.notes.indices.filter { piece.notes[$0].lane == lane }
            guard fingers.count == indices.count else { throw StudyError.unsupported }
            for (index, finger) in zip(indices, fingers) {
                piece.notes[index].printedFinger = finger
            }
        }
        if rightFingers != nil || leftFingers != nil { piece.notes = Fingering.analyze(piece.notes) }
        return piece
    }
}
