import SwiftUI
import PDFKit

struct MinhWorkbook: View {
    @ObservedObject var studio: Studio
    @State private var exercises: [WorkbookExercise] = []
    @State private var selected: WorkbookExercise?
    @State private var error = ""
    private let resources = Bundle.main.bundleURL.appending(path: "Contents/Resources/PianoThayMinh")

    private func practice(_ exercise: WorkbookExercise) {
        do {
            let piece = try exercise.piece(in: resources)
            selected = nil
            studio.begin(piece)
        } catch {
            self.error = "Không mở được bài tập \(exercise.title). \(error.localizedDescription)"
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 6) {
                ForEach(Array(exercises.enumerated()), id: \.element.id) { index, exercise in
                    HStack(spacing: 12) {
                        Button {
                            if exercise.referenceOnly == true { selected = exercise }
                            else { practice(exercise) }
                        } label: {
                            HStack(spacing: 14) {
                                Text(String(format: "%02d", index + 1)).monospacedDigit().foregroundStyle(mint)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(exercise.title).font(.headline)
                                    Text("\(exercise.lesson) · \(exercise.pageLabel)").font(.caption).foregroundStyle(dim)
                                }
                                Spacer()
                                if let bar = studio.savedBars[exercise.id] {
                                    Label("Ô \(bar)", systemImage: "bookmark.fill").font(.caption)
                                }
                                Text(exercise.referenceOnly == true ? "Xem đề" : "Tập").foregroundStyle(mint)
                            }.contentShape(Rectangle())
                        }
                        if exercise.referenceOnly != true {
                            Button { selected = exercise } label: {
                                Image(systemName: "doc.richtext").frame(width: 28, height: 30)
                            }.accessibilityLabel("Xem bản in \(exercise.title)").help("Xem bản in")
                        }
                    }
                    .buttonStyle(.plain).padding(12)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
                }
            }
        }
        .onAppear {
            do {
                exercises = try WorkbookExercise.catalog(in: resources)
            } catch { self.error = "Không mở được mục lục Piano thầy Minh. \(error.localizedDescription)" }
        }
        .sheet(item: $selected) { exercise in
            WorkbookPage(title: exercise.title, url: resources.appending(path: exercise.id + ".pdf"),
                         canPlay: exercise.referenceOnly != true, barsToCheck: exercise.barsToCheck ?? []) { practice(exercise) }
        }
        .alert("Piano thầy Minh", isPresented: Binding(get: { !error.isEmpty }, set: { if !$0 { error = "" } })) {
            Button("Đóng", role: .cancel) {}
        } message: { Text(error) }
    }
}

private struct WorkbookPage: View {
    let title: String
    let url: URL
    let canPlay: Bool
    let barsToCheck: [String]
    let practice: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var viewer = PDFView()

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button("Quay lại") { dismiss() }
                Text(title).font(.headline)
                Spacer()
                Button { viewer.zoomOut(nil) } label: { Image(systemName: "minus.magnifyingglass") }
                Button { viewer.zoomIn(nil) } label: { Image(systemName: "plus.magnifyingglass") }
                if canPlay { Button("Tập bài này", action: practice).buttonStyle(.borderedProminent) }
            }
            if !barsToCheck.isEmpty {
                Text("Bản tập nhận dạng tự động. Đối chiếu các ô \(barsToCheck.joined(separator: ", ")) với bản in.")
                    .font(.caption).frame(maxWidth: .infinity, alignment: .leading)
            }
            PageView(url: url, view: viewer)
        }.padding().frame(minWidth: 625, minHeight: 535)
    }
}
