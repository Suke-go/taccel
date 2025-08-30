TACCEL iOS (SwiftUI) + C++ Core

Overview
- SwiftUI app that calls high-performance C++ via an Objective-C++ bridge.
- XcodeGen project file included; generate an Xcode project on macOS.

Requirements (macOS)
- Xcode 14+ (Swift 5.7+) or newer
- Xcode command line tools
- XcodeGen (brew install xcodegen)

Build (iOS)
- Clone this repo on macOS.
- Install XcodeGen: `brew install xcodegen`
- Generate project: `cd Swift && xcodegen generate`
- Open `TACCELiOS.xcodeproj` in Xcode.
- Set Signing: select target TACCELiOS → Signing & Capabilities → Team を自分の Apple ID に変更（Bundle ID は `com.taccel.app` を任意に変更可）
- Select a device (haptics need a real device) or a simulator (haptics won’t fire).
- Build & Run. 初回起動でマイク権限を許可。

Notes for Build
- iOS Deployment Target: 15.0（`Swift/project.yml` で変更可）
- Privacy: `NSMicrophoneUsageDescription` は `TACCELiOS/Info.plist` に設定済み。
- プロジェクトは XcodeGen で生成するため、`.xcodeproj` は Git 管理外で問題ありません（`project.yml` がソース）。

Generate and open project
1) cd Swift
2) xcodegen generate
3) Open TACCELiOS.xcodeproj in Xcode

Run
- Select an iOS Simulator or a device, then Build & Run.
 - Grant microphone permission on first run.

Notes
- The bridging header exposes C functions that wrap C++ implementation.
- C++ files live in TACCELiOS/DSP. The Objective-C++ bridge is in TACCELiOS/Bridging.
- You can expand DSP core under TACCELiOS/DSP with your algorithms and NEON optimizations.

Analyzer overview
- Real-time pipeline: bandpass (300–3000 Hz) -> rectification -> AR envelope -> adaptive baseline -> Schmitt gate with refractory, plus periodicity via normalized ACF (70–400 Hz) for voiced gating.
- Exposed features: RMS, envelope, ZCR, periodicity, voiced flag, syllable onset.
- Swift `AudioAnalyzerService` streams mic audio to the analyzer and triggers haptics on syllable onsets.
- Configure via `DspConfig` and inspect/adjust in `TACCELiOS/DSP/analyzer.hpp`.

Offline analysis
- Use the "Select Audio & Analyze" button to pick an audio file (e.g., wav/m4a/mp3) via Files.
- Two-pass pipeline:
  - Pass 1 (fast VAD): energy-based voice detection with adaptive baseline and Schmitt gating → produces voice segments without altering timeline.
  - Pass 2 (detailed): run C++ syllable detector only inside the detected voice segments to reduce compute.
- Results include duration, sample rate, syllable timestamps, and voice segments; also saved as JSON in the app Documents directory.

Haptics schedule
- Use "Play Haptics (Syllables)" to trigger haptics according to detected syllable timestamps (no audio playback yet).
- These timestamps can be used to drive synchronized haptics during future audio playback.

Audio playback + synced haptics
- The UI also includes "Play Audio + Synced Haptics" to play the selected audio and trigger haptics in sync.
- `AudioFilePlayerService` uses `AVAudioEngine + AVAudioPlayerNode` with `currentTime` derived from the node’s render clock.
- `PlaybackHapticScheduler` polls the player’s time, compensates for haptic latency (default 20 ms), and fires events when the playback crosses each timestamp.

Now Playing (Spotify-style)
- Open via Playlist item → "Open Now Playing".
- Full-screen player: large artwork placeholder, title, time slider with current/total, previous/play-pause/next, shuffle/repeat icons (placeholders), and a "Synced Haptics" toggle.
- Slider supports scrubbing; seeking re-syncs haptics.

Playlist
- Add multiple audio files to a playlist at the bottom panel.
- Per item: run analysis, view summary, and play with synced haptics.
- Analyses are saved to app Documents as JSON; per-item analysis is retained in-memory for the session.

Git: Branching / Push Flow
- Default branch: `main`
- Commit style: `feat: ...`, `fix: ...`, `docs: ...`, `chore: ...`
- Regenerate Xcode project locally with XcodeGen as needed; do not commit generated `.xcodeproj`.
