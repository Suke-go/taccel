import SwiftUI

struct NowPlayingView: View {
    @ObservedObject var player: AudioFilePlayerService
    @ObservedObject var playlist: PlaylistStore
    let item: PlaylistItem
    var analysis: SyllableAnalysisResult?
    let syncedHaptics: PlaybackHapticScheduler
    @State private var hapticsOn: Bool = true
    @State private var position: Double = 0
    @State private var timer = Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()
    var onClose: () -> Void
    var onPrev: (() -> Void)?
    var onNext: (() -> Void)?

    private var duration: Double { player.duration }

    var body: some View {
        ZStack {
            LinearGradient(colors: [.black, .gray.opacity(0.6)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                // Header
                HStack {
                    Button(action: onClose) { Image(systemName: "chevron.down").font(.title3).foregroundColor(.white) }
                    Spacer()
                    Text("Now Playing").foregroundColor(.white).opacity(0.8)
                    Spacer()
                    Image(systemName: "square.and.arrow.up").foregroundColor(.white).opacity(0.5)
                }.padding(.horizontal)

                // Artwork placeholder
                RoundedRectangle(cornerRadius: 12)
                    .fill(LinearGradient(colors: [.blue.opacity(0.7), .purple.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(maxWidth: .infinity)
                    .aspectRatio(1, contentMode: .fit)
                    .padding(.horizontal)

                // Track info
                VStack(alignment: .leading) {
                    Text(item.title)
                        .font(.title2).bold().foregroundColor(.white)
                        .lineLimit(1)
                    Text(analysis != nil ? "\(analysis!.syllableTimes.count) syllables · \(Int(duration))s" : "Not analyzed")
                        .font(.subheadline).foregroundColor(.white.opacity(0.7))
                }.padding(.horizontal)

                // Slider
                VStack {
                    Slider(value: Binding(get: {
                        position
                    }, set: { newVal in
                        position = newVal
                    }), in: 0...(duration > 0 ? duration : 1)) { Text("") } minimumValueLabel: {
                        Text(formatTime(position)).foregroundColor(.white.opacity(0.8)).font(.caption2)
                    } maximumValueLabel: {
                        Text(formatTime(duration)).foregroundColor(.white.opacity(0.8)).font(.caption2)
                    }
                    .tint(.white)
                    .padding(.horizontal)
                    .onChange(of: position) { newVal in
                        // No-op while scrubbing; apply on drag end via gesture overlay if needed
                    }
                    .gesture(DragGesture(minimumDistance: 0).onEnded { _ in
                        player.seek(to: position)
                        if hapticsOn { syncedHaptics.seek(to: position) }
                    })
                }

                // Controls row (Spotify-like)
                HStack(spacing: 28) {
                    Button { /* shuffle TBD */ } label: {
                        Image(systemName: "shuffle").foregroundColor(.white.opacity(0.7))
                    }
                    Button { onPrev?() } label: {
                        Image(systemName: "backward.fill").font(.title2).foregroundColor(.white)
                    }
                    Button {
                        if player.isPlaying {
                            player.pause(); syncedHaptics.pause()
                        } else {
                            if hapticsOn, let a = analysis { syncedHaptics.setTimeSource { player.currentTime }; syncedHaptics.loadSchedule(a.syllableTimes); syncedHaptics.start() }
                            player.play()
                        }
                    } label: {
                        Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 56))
                            .foregroundColor(.white)
                    }
                    Button { onNext?() } label: {
                        Image(systemName: "forward.fill").font(.title2).foregroundColor(.white)
                    }
                    Button { /* repeat TBD */ } label: {
                        Image(systemName: "repeat").foregroundColor(.white.opacity(0.7))
                    }
                }

                // Haptics toggle
                Toggle(isOn: $hapticsOn) {
                    Label("Synced Haptics", systemImage: "waveform.path").foregroundColor(.white)
                }
                .toggleStyle(SwitchToggleStyle(tint: .white))
                .padding(.horizontal)
                .onChange(of: hapticsOn) { on in
                    if !on { syncedHaptics.stop() }
                    else if let a = analysis {
                        syncedHaptics.setTimeSource { player.currentTime }
                        syncedHaptics.loadSchedule(a.syllableTimes)
                        if player.isPlaying { syncedHaptics.start() }
                    }
                }

                Spacer(minLength: 12)
            }
        }
        .onReceive(timer) { _ in
            position = player.currentTime
        }
        .onAppear {
            position = player.currentTime
        }
    }

    private func formatTime(_ t: Double) -> String {
        guard t.isFinite else { return "0:00" }
        let s = Int(t.rounded())
        let m = s / 60
        let r = s % 60
        return String(format: "%d:%02d", m, r)
    }
}

