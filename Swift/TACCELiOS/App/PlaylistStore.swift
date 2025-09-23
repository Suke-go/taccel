import Foundation

struct PlaylistItem: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    var title: String { url.lastPathComponent }
    var analysis: SyllableAnalysisResult?

    init(url: URL, analysis: SyllableAnalysisResult? = nil) {
        self.url = url
        self.analysis = analysis
    }
}

final class PlaylistStore: ObservableObject {
    @Published var items: [PlaylistItem] = []

    func add(url: URL, analysis: SyllableAnalysisResult? = nil, allowDuplicates: Bool = true) {
        if !allowDuplicates, items.contains(where: { $0.url == url }) { return }
        let item = PlaylistItem(url: url, analysis: analysis)
        items.append(item)
    }

    func remove(at offsets: IndexSet) { items.remove(atOffsets: offsets) }

    func setAnalysis(for id: UUID, result: SyllableAnalysisResult) {
        if let idx = items.firstIndex(where: { $0.id == id }) {
            items[idx].analysis = result
        }
    }
}
