import Foundation
import AVFoundation

struct VoiceSegment: Codable, Equatable {
    let start: Double // seconds in original timeline
    let end: Double   // seconds in original timeline
}

struct SyllableAnalysisResult: Codable, Identifiable {
    let id = UUID()
    let fileName: String
    let duration: Double
    let sampleRate: Double
    let syllableTimes: [Double]
    let voiceSegments: [VoiceSegment]
    let createdAt: Date
}

final class OfflineAnalyzerService: ObservableObject {
    @Published var isAnalyzing: Bool = false
    @Published var progress: Double = 0.0
    @Published var lastResult: SyllableAnalysisResult?

    func analyze(url: URL, saveJSON: Bool = true, completion: ((SyllableAnalysisResult) -> Void)? = nil) {
        guard !isAnalyzing else { return }
        isAnalyzing = true
        progress = 0.0
        lastResult = nil

        DispatchQueue.global(qos: .userInitiated).async {
            self.runAnalysis(url: url, saveJSON: saveJSON, completion: completion)
        }
    }

    private func runAnalysis(url: URL, saveJSON: Bool, completion: ((SyllableAnalysisResult) -> Void)?) {
        var securityScoped = false
        if url.startAccessingSecurityScopedResource() { securityScoped = true }
        defer { if securityScoped { url.stopAccessingSecurityScopedResource() } }

        do {
            let file = try AVAudioFile(forReading: url)
            let inputFormat = file.processingFormat
            let sr = inputFormat.sampleRate
            let outputFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sr, channels: 1, interleaved: false)!

            let totalFrames = max(1, file.length)
            let chunk: AVAudioFrameCount = 4096

            // Pass 1: fast VAD to collect voice segments (preserve original timeline)
            let segments = self.voiceSegments(url: url, inputFormat: inputFormat, outputFormat: outputFormat, chunk: chunk, totalFrames: totalFrames)
            DispatchQueue.main.async { self.progress = 0.5 }

            // Pass 2: run syllable detection only within voiced segments
            var syllableTimes: [Double] = []
            do {
                file.framePosition = 0
                let converter = AVAudioConverter(from: inputFormat, to: outputFormat)!
                var processedFrames: AVAudioFramePosition = 0
                var segIdx = 0
                let handle = dsp_create_analyzer(sr)
                defer { if let h = handle { dsp_free_analyzer(h) } }
                if var h = handle {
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

                let inputBuffer = AVAudioPCMBuffer(pcmFormat: inputFormat, frameCapacity: chunk)!
                var inputDone = false
                while true {
                    let outBuffer = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: chunk)!
                    var localError: NSError?
                    let ok = converter.convert(to: outBuffer, error: &localError) { inPackets, outStatus -> AVAudioBuffer? in
                        if inputDone { outStatus.pointee = .endOfStream; return nil }
                        do {
                            try file.read(into: inputBuffer, frameCount: min(inPackets, chunk))
                        } catch {
                            outStatus.pointee = .endOfStream
                            inputDone = true
                            return nil
                        }
                        if inputBuffer.frameLength == 0 {
                            outStatus.pointee = .endOfStream
                            inputDone = true
                            return nil
                        }
                        outStatus.pointee = .haveData
                        return inputBuffer
                    }
                    if !ok || outBuffer.frameLength == 0 { break }

                    let frames = Int(outBuffer.frameLength)
                    let ptr = outBuffer.floatChannelData!.pointee
                    var bufStart = processedFrames
                    var idx = 0

                    while idx < frames && segIdx < segments.count {
                        let seg = segments[segIdx]
                        let segStart = AVAudioFramePosition(seg.start * sr)
                        let segEnd = AVAudioFramePosition(seg.end * sr)
                        let bufEnd = bufStart + AVAudioFramePosition(frames)

                        if bufEnd <= segStart {
                            // buffer entirely before segment
                            break
                        }
                        if bufStart >= segEnd {
                            // move to next segment
                            segIdx += 1
                            continue
                        }

                        // Overlap range within this buffer
                        let ovStart = max(bufStart, segStart)
                        let ovEnd = min(bufEnd, segEnd)
                        let startOffset = Int(ovStart - bufStart)
                        let ovFrames = Int(ovEnd - ovStart)

                        // Reset analyzer at the beginning of a segment
                        if ovStart == segStart, let h = handle { dsp_analyzer_reset(h) }

                        // Process overlap in smaller steps for better onset timing
                        let step = 256
                        var j = 0
                        while j < ovFrames {
                            let take = min(step, ovFrames - j)
                            if let h = handle {
                                var feats = DspFeatures(rms: 0, envelope: 0, zcr: 0, periodicity: 0, voiced: 0, syllableOnset: 0)
                                let p = ptr.advanced(by: startOffset + j)
                                _ = dsp_analyzer_process(h, p, Int32(take), &feats)
                                if feats.syllableOnset != 0 {
                                    let onsetSample = ovStart + AVAudioFramePosition(j)
                                    let t = Double(onsetSample) / sr
                                    syllableTimes.append(t)
                                }
                            }
                            j += take
                        }

                        // Advance within buffer
                        idx = Int(ovEnd - bufStart)
                        bufStart = bufStart + AVAudioFramePosition(idx)

                        // If ended at segment end, move to next
                        if ovEnd >= segEnd { segIdx += 1 }
                    }

                    processedFrames += AVAudioFramePosition(frames)
                    let prog = 0.5 + 0.5 * min(1.0, Double(processedFrames) / Double(totalFrames))
                    DispatchQueue.main.async { self.progress = prog }
                }
            }

            let duration = Double(totalFrames) / sr
            let result = SyllableAnalysisResult(
                fileName: url.lastPathComponent,
                duration: duration,
                sampleRate: sr,
                syllableTimes: syllableTimes,
                voiceSegments: segments,
                createdAt: Date()
            )

            if saveJSON { self.save(result: result) }
            DispatchQueue.main.async {
                self.lastResult = result
                self.isAnalyzing = false
                completion?(result)
            }
        } catch {
            DispatchQueue.main.async {
                self.isAnalyzing = false
            }
            print("Offline analysis error: \(error)")
        }
    }

    private func save(result: SyllableAnalysisResult) {
        do {
            let data = try JSONEncoder().encode(result)
            let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            let fileName = "analysis_\(Int(result.createdAt.timeIntervalSince1970))_\(result.fileName).json"
            let outURL = dir.appendingPathComponent(fileName)
            try data.write(to: outURL, options: .atomic)
            print("Saved analysis: \(outURL)")
        } catch {
            print("Failed to save analysis JSON: \(error)")
        }
    }
    }

    // MARK: - Fast VAD pass (energy + Schmitt + hangover)
    private func voiceSegments(url: URL, inputFormat: AVAudioFormat, outputFormat: AVAudioFormat, chunk: AVAudioFrameCount, totalFrames: AVAudioFramePosition) -> [VoiceSegment] {
        var segs: [VoiceSegment] = []
        do {
            let file = try AVAudioFile(forReading: url)
            file.framePosition = 0
            let converter = AVAudioConverter(from: inputFormat, to: outputFormat)!
            let sr = outputFormat.sampleRate
            let win = 256 // ~5.3 ms @ 48k
            let hiFactor = 2.5
            let loFactor = 1.6
            let minHi: Double = 0.005
            let minLo: Double = 0.003
            let hangoverSec = 0.12
            let hangFrames = AVAudioFramePosition(hangoverSec * sr)

            var baseline: Double = 0.01
            let a: Double = 0.001 // slow EWMA

            var processed: AVAudioFramePosition = 0
            var inVoice = false
            var segStart: AVAudioFramePosition = 0
            var hang: AVAudioFramePosition = 0

            let inputBuffer = AVAudioPCMBuffer(pcmFormat: inputFormat, frameCapacity: chunk)!
            var inputDone = false
            while true {
                let outBuffer = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: chunk)!
                var localError: NSError?
                let ok = converter.convert(to: outBuffer, error: &localError) { inPackets, outStatus -> AVAudioBuffer? in
                    if inputDone { outStatus.pointee = .endOfStream; return nil }
                    do {
                        try file.read(into: inputBuffer, frameCount: min(inPackets, chunk))
                    } catch {
                        outStatus.pointee = .endOfStream
                        inputDone = true
                        return nil
                    }
                    if inputBuffer.frameLength == 0 {
                        outStatus.pointee = .endOfStream
                        inputDone = true
                        return nil
                    }
                    outStatus.pointee = .haveData
                    return inputBuffer
                }
                if !ok || outBuffer.frameLength == 0 { break }

                let frames = Int(outBuffer.frameLength)
                let ptr = outBuffer.floatChannelData!.pointee
                var idx = 0
                while idx < frames {
                    let take = min(win, frames - idx)
                    var s2: Double = 0
                    var zc = 0
                    var prev = ptr[idx]
                    for i in 0..<take {
                        let v = ptr[idx + i]
                        s2 += Double(v) * Double(v)
                        if (v >= 0 && prev < 0) || (v < 0 && prev >= 0) { zc += 1 }
                        prev = v
                    }
                    let rms = sqrt(s2 / Double(take))
                    baseline = (1 - a) * baseline + a * min(rms, 0.1)
                    let hi = max(minHi, baseline * hiFactor)
                    let lo = max(minLo, baseline * loFactor)
                    let isVoice = rms > (inVoice ? lo : hi)

                    let frameStart = processed + AVAudioFramePosition(idx)
                    let frameEnd = frameStart + AVAudioFramePosition(take)

                    if isVoice {
                        if !inVoice { inVoice = true; segStart = frameStart }
                        hang = hangFrames
                    } else if inVoice {
                        if hang > 0 { hang -= AVAudioFramePosition(take) } else { inVoice = false; segs.append(VoiceSegment(start: Double(segStart)/sr, end: Double(frameStart)/sr)) }
                    }

                    idx += take
                }

                processed += AVAudioFramePosition(frames)
                let prog = 0.5 * min(1.0, Double(processed) / Double(totalFrames))
                DispatchQueue.main.async { self.progress = prog }
            }

            if inVoice {
                segs.append(VoiceSegment(start: Double(segStart)/sr, end: Double(processed)/sr))
            }
        } catch {
            print("VAD pass error: \(error)")
        }
        return segs
    }
}
