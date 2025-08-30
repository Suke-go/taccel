import Foundation
import AVFoundation

final class AudioFilePlayerService: ObservableObject {
    private(set) var engine = AVAudioEngine()
    private(set) var player = AVAudioPlayerNode()
    private var file: AVAudioFile?
    private var securityScoped = false
    private var offsetSec: Double = 0 // start offset for scheduled segment
    @Published private(set) var isPlaying: Bool = false

    init() {
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: nil)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
    }

    func load(url: URL) throws {
        // Release previous
        stop()
        if url.startAccessingSecurityScopedResource() { securityScoped = true }
        self.file = try AVAudioFile(forReading: url)
        self.offsetSec = 0
    }

    func play() {
        guard let file = file else { return }
        if !engine.isRunning {
            do { try engine.start() } catch { print("Engine start error: \(error)"); return }
        }
        player.stop()
        let sr = file.processingFormat.sampleRate
        let startFrame = max(0, AVAudioFramePosition(offsetSec * sr))
        let remaining = max(0, file.length - startFrame)
        player.scheduleSegment(file, startingFrame: startFrame, frameCount: AVAudioFrameCount(remaining), at: nil) { [weak self] in
            DispatchQueue.main.async { self?.isPlaying = false }
        }
        player.play()
        isPlaying = true
    }

    func pause() {
        // Capture current time as new offset, then stop
        offsetSec = currentTime
        player.stop()
        isPlaying = false
    }

    func stop() {
        player.stop()
        engine.pause()
        isPlaying = false
        offsetSec = 0
        if securityScoped { file?.url.stopAccessingSecurityScopedResource(); securityScoped = false }
        file = nil
    }

    var currentTime: Double {
        guard let file = file else { return 0 }
        if isPlaying, let nodeTime = player.lastRenderTime, let playerTime = player.playerTime(forNodeTime: nodeTime) {
            let t = Double(playerTime.sampleTime) / playerTime.sampleRate
            return offsetSec + t
        } else {
            return offsetSec
        }
    }

    var duration: Double {
        guard let file = file else { return 0 }
        return Double(file.length) / file.processingFormat.sampleRate
    }

    var isLoaded: Bool { file != nil }

    func seek(to seconds: Double) {
        guard let _ = file else { return }
        let wasPlaying = isPlaying
        offsetSec = max(0, seconds)
        if wasPlaying {
            play()
        }
    }
}
