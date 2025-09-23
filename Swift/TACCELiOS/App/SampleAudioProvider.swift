import Foundation

struct SampleAudio: Identifiable, Equatable {
    let id: String
    let title: String
    let url: URL

    init(url: URL) {
        self.url = url
        self.title = url.deletingPathExtension().lastPathComponent
        self.id = url.absoluteString
    }
}

enum SampleAudioProvider {
    private static let supportedExtensions = ["wav", "m4a", "mp3", "aac"]

    static func load() -> [SampleAudio] {
        let bundles: [Bundle] = [Bundle.main]
        var seen: Set<String> = []
        var items: [SampleAudio] = []

        for bundle in bundles {
            for ext in supportedExtensions {
                guard let urls = bundle.urls(forResourcesWithExtension: ext, subdirectory: nil) else { continue }
                for url in urls {
                    let key = url.absoluteString
                    if seen.contains(key) { continue }
                    seen.insert(key)
                    items.append(SampleAudio(url: url))
                }
            }
        }

        return items.sorted { lhs, rhs in
            lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        }
    }
}
