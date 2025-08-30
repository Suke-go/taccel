import AVFoundation
import Foundation

final class AudioAnalyzerService: ObservableObject {
    @Published var lastFeatures: DspFeatures = .init(rms: 0, envelope: 0, zcr: 0, periodicity: 0, voiced: 0, syllableOnset: 0)
    private var engine: AVAudioEngine?
    private var handle: DSPHandle?

    func start() {
        if engine != nil { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetooth])
        try? session.setActive(true, options: [])

        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.inputFormat(forBus: 0)
        let sr = Double(format.sampleRate)

        self.handle = dsp_create_analyzer(sr)
        if var h = self.handle {
            var cfg = DspConfig(
                bandpassLoHz: 300,
                bandpassHiHz: 3000,
                envAttackMs: 8,
                envReleaseMs: 80,
                periodicityThreshold: 0.35,
                onsetHighFactor: 2.2,
                onsetLowFactor: 1.3,
                refractoryMs: 120
            )
            _ = dsp_analyzer_set_config(h, &cfg)
        }

        let frameCount: AVAudioFrameCount = 1024
        input.installTap(onBus: 0, bufferSize: frameCount, format: format) { [weak self] buffer, _ in
            guard let self = self else { return }
            buffer.frameLength = min(buffer.frameLength, frameCount)
            let n = Int(buffer.frameLength)
            guard let channel = buffer.floatChannelData?.pointee else { return }
            var feats = DspFeatures(rms: 0, envelope: 0, zcr: 0, periodicity: 0, voiced: 0, syllableOnset: 0)
            _ = dsp_analyzer_process(self.handle, channel, Int32(n), &feats)

            DispatchQueue.main.async {
                self.lastFeatures = feats
                if feats.syllableOnset != 0 {
                    Haptics.impact(.rigid)
                }
            }
        }
        do { try engine.start() } catch { print("Engine start error: \(error)") }
        self.engine = engine
    }

    func stop() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        if let h = handle {
            dsp_analyzer_reset(h)
            dsp_free_analyzer(h)
        }
        handle = nil
    }
}
