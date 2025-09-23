import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var audioService = AudioAnalyzerService()
    @StateObject private var offline = OfflineAnalyzerService()
    @StateObject private var playlist = PlaylistStore()
    @StateObject private var player = AudioFilePlayerService()
    @State private var rmsValue: Double = 0
    @State private var count: Int = 1024
    @State private var showImporter = false
    @State private var showPlaylistImporter = false
    @State private var importError: String?
    @State private var hapticScheduler = HapticScheduler()
    @State private var syncedHaptics = PlaybackHapticScheduler()
    @State private var selectedURL: URL?
    @State private var nowPlayingItem: PlaylistItem?
    @State private var showNowPlaying: Bool = false
    @State private var sampleAudios: [SampleAudio] = SampleAudioProvider.load()

    var body: some View {
        VStack(spacing: 16) {
            Text("TACCEL iOS PoC")
                .font(.largeTitle)
                .bold()

            Text("RMS: \(rmsValue, specifier: "%.6f")")
                .font(.title2)

            Stepper("Sample Count: \(count)", value: $count, in: 64...16384, step: 64)

            VStack(spacing: 8) {
                Text("Live Voiced: \(audioService.lastFeatures.voiced == 1 ? "Yes" : "No")")
                Text("Envelope: \(audioService.lastFeatures.envelope, specifier: "%.4f")  Periodicity: \(audioService.lastFeatures.periodicity, specifier: "%.3f")")
                Text("ZCR: \(audioService.lastFeatures.zcr, specifier: "%.3f")  RMS: \(audioService.lastFeatures.rms, specifier: "%.4f")")
            }

            HStack(spacing: 12) {
                Button("Start Mic + Analyze") { audioService.start() }
                    .buttonStyle(.borderedProminent)
                Button("Stop") { audioService.stop() }
                    .buttonStyle(.bordered)
                Button("Test Haptic") { Haptics.impact(.medium) }
                    .buttonStyle(.bordered)
            }

            Divider().padding(.vertical, 8)

            VStack(alignment: .leading, spacing: 8) {
                Text("Offline Analysis (Audio File)").font(.title2).bold()
                HStack(spacing: 12) {
                    Button("Select Audio & Analyze") { showImporter = true }
                        .buttonStyle(.borderedProminent)
                    if let res = offline.lastResult {
                        Text("\(res.fileName) · \(res.duration, specifier: "%.1f")s · \(res.voiceSegments.count) voice segments · \(res.syllableTimes.count) syllables")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                }

                if !sampleAudios.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Bundled Sample Audio")
                            .font(.title3)
                            .bold()
                        ForEach(sampleAudios) { sample in
                            SampleAudioRow(
                                sample: sample,
                                analyze: { analyzeSample(sample) },
                                addToPlaylist: { addSampleToPlaylist(sample) }
                            )
                        }
                    }
                    .padding(.vertical, 4)
                }

                if let res = offline.lastResult {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(0..<res.syllableTimes.count, id: \.self) { idx in
                                let t = res.syllableTimes[idx]
                                Text("\(idx+1). \(t, specifier: "%.3f") s")
                                    .font(.callout)
                            }
                        }
                    }.frame(maxHeight: 200)

                    HStack(spacing: 12) {
                        Button("Play Haptics (Syllables)") {
                            hapticScheduler.play(times: res.syllableTimes)
                        }
                        .buttonStyle(.bordered)
                        Button("Stop Haptics") { hapticScheduler.stop() }
                            .buttonStyle(.bordered)
                    }

                    HStack(spacing: 12) {
                        Button("Play Audio + Synced Haptics") {
                            guard let url = selectedURL else { return }
                            do { try player.load(url: url) } catch { print("Load error: \(error)"); return }
                            syncedHaptics.setTimeSource { player.currentTime }
                            syncedHaptics.loadSchedule(res.syllableTimes)
                            player.play()
                            syncedHaptics.start()
                        }
                        .buttonStyle(.borderedProminent)

                        Button("Stop Audio") {
                            player.stop()
                            syncedHaptics.stop()
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }

            Spacer()
        }
        .padding()
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.audio]) { result in
            switch result {
            case .success(let url):
                selectedURL = url
                offline.analyze(url: url, saveJSON: true)
            case .failure(let err):
                importError = err.localizedDescription
            }
        }
        .fileImporter(isPresented: $showPlaylistImporter, allowedContentTypes: [.audio]) { result in
            switch result {
            case .success(let url):
                playlist.add(url: url)
            case .failure(let err):
                importError = err.localizedDescription
            }
        }
        .overlay(alignment: .center) {
            if offline.isAnalyzing {
                ZStack {
                    Color.black.opacity(0.35).ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView(value: offline.progress)
                            .progressViewStyle(.linear)
                            .frame(width: 240)
                        Text("Analyzing... \(Int(offline.progress * 100))%")
                            .foregroundColor(.white)
                    }
                    .padding(16)
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            // Playlist Section
            VStack(alignment: .leading, spacing: 8) {
                Divider().padding(.vertical, 4)
                HStack {
                    Text("Playlist").font(.headline)
                    Spacer()
                    Button("Add To Playlist") { showPlaylistImporter = true }
                        .buttonStyle(.bordered)
                }
                if playlist.items.isEmpty {
                    Text("No items yet. Add audio files to build a playlist.")
                        .foregroundColor(.secondary)
                        .font(.footnote)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(playlist.items) { item in
                                HStack(alignment: .center, spacing: 8) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title).font(.subheadline)
                                        if let a = item.analysis {
                                            Text("\(a.duration, specifier: "%.1f")s · \(a.voiceSegments.count) segments · \(a.syllableTimes.count) syllables")
                                                .foregroundColor(.secondary).font(.caption)
                                        } else {
                                            Text("Not analyzed").foregroundColor(.secondary).font(.caption)
                                        }
                                    }
                                    Spacer()
                                    Button("Analyze") {
                                        offline.analyze(url: item.url, saveJSON: true) { res in
                                            playlist.setAnalysis(for: item.id, result: res)
                                        }
                                    }
                                    .buttonStyle(.bordered)
                                    Button("Play + Sync") {
                                        guard let a = item.analysis else { return }
                                        do { try player.load(url: item.url) } catch { print("Load error: \(error)"); return }
                                        syncedHaptics.setTimeSource { player.currentTime }
                                        syncedHaptics.loadSchedule(a.syllableTimes)
                                        player.play()
                                        syncedHaptics.start()
                                    }
                                    .buttonStyle(.borderedProminent)
                                    Button("Open Now Playing") {
                                        prepareNowPlaying(item)
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                    }.frame(maxHeight: 220)
                }
            }
            .padding([.horizontal, .bottom])
            .background(.thinMaterial)
        }
        .sheet(isPresented: $showNowPlaying) {
            if let item = nowPlayingItem {
                NowPlayingView(
                    player: player,
                    playlist: playlist,
                    item: item,
                    analysis: item.analysis,
                    syncedHaptics: syncedHaptics,
                    onClose: { showNowPlaying = false },
                    onPrev: { playPrev() },
                    onNext: { playNext() }
                )
            }
        }
    }

    private func computeRMS() {
        // Generate a test sine wave buffer
        let n = count
        let freq = 440.0
        let sr = 48000.0
        let twoPi = 2.0 * Double.pi
        var samples = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / sr
            samples[i] = Float(sin(twoPi * freq * t) * 0.5)
        }

        let value = samples.withUnsafeBufferPointer { ptr -> Double in
            guard let base = ptr.baseAddress else { return 0 }
            return dsp_compute_rms(base, Int32(ptr.count))
        }
        rmsValue = value
    }
}
// MARK: - Now Playing helpers
extension ContentView {
    private func analyzeSample(_ sample: SampleAudio) {
        selectedURL = sample.url
        offline.analyze(url: sample.url, saveJSON: true)
    }

    private func addSampleToPlaylist(_ sample: SampleAudio) {
        let analysis = (selectedURL == sample.url) ? offline.lastResult : nil
        playlist.add(url: sample.url, analysis: analysis, allowDuplicates: false)
    }

    private func prepareNowPlaying(_ item: PlaylistItem) {
        do { try player.load(url: item.url) } catch { print("Load error: \(error)"); return }
        if let a = item.analysis {
            syncedHaptics.setTimeSource { player.currentTime }
            syncedHaptics.loadSchedule(a.syllableTimes)
        }
        nowPlayingItem = item
        selectedURL = item.url
        showNowPlaying = true
    }

    private func playNext() {
        guard let current = nowPlayingItem, let idx = playlist.items.firstIndex(of: current) else { return }
        let nextIdx = (idx + 1) % max(playlist.items.count, 1)
        if playlist.items.indices.contains(nextIdx) { prepareNowPlaying(playlist.items[nextIdx]) }
    }

    private func playPrev() {
        guard let current = nowPlayingItem, let idx = playlist.items.firstIndex(of: current) else { return }
        let prevIdx = (idx - 1 + playlist.items.count) % max(playlist.items.count, 1)
        if playlist.items.indices.contains(prevIdx) { prepareNowPlaying(playlist.items[prevIdx]) }
    }
}

private struct SampleAudioRow: View {
    let sample: SampleAudio
    let analyze: () -> Void
    let addToPlaylist: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(sample.title)
                .font(.headline)
            HStack(spacing: 12) {
                Button("Analyze") { analyze() }
                    .buttonStyle(.borderedProminent)
                Button("Add to Playlist") { addToPlaylist() }
                    .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.secondarySystemBackground))
        )
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
