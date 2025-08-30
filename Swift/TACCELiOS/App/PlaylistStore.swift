import Foundation

struct PlaylistItem: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    var title: String { url.lastPathComponent }
    var analysis: SyllableAnalysisResult?
}

final class PlaylistStore: ObservableObject {
    @Published var items: [PlaylistItem] = []

    func add(url: URL) {
        let item = PlaylistItem(url: url, analysis: nil)
        items.append(item)
    }

    func remove(at offsets: IndexSet) { items.remove(atOffsets: offsets) }

    func setAnalysis(for id: UUID, result: SyllableAnalysisResult) {
        if let idx = items.firstIndex(where: { $0.id == id }) {
            items[idx].analysis = result
        }
    }
}

