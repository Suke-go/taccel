import Foundation

final class PlaybackHapticScheduler {
    private var timer: DispatchSourceTimer?
    private var events: [Double] = [] // seconds relative to playback start
    private var lastTime: Double = 0
    private var idx: Int = 0
    private var timeSource: (() -> Double)?
    var latencyCompensation: Double = 0.02 // seconds to compensate haptic latency

    func setTimeSource(_ source: @escaping () -> Double) {
        timeSource = source
    }

    func loadSchedule(_ times: [Double]) {
        events = times.sorted()
        idx = 0
        lastTime = currentTime()
        fastForwardIndex(to: lastTime)
    }

    func start() {
        stop()
        lastTime = currentTime()
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: .milliseconds(10))
        timer.setEventHandler { [weak self] in self?.tick() }
        timer.resume()
        self.timer = timer
    }

    func pause() { stop() }

    func stop() {
        timer?.cancel(); timer = nil
    }

    func seek(to time: Double) {
        lastTime = time
        fastForwardIndex(to: time)
    }

    private func currentTime() -> Double { timeSource?() ?? 0 }

    private func fastForwardIndex(to time: Double) {
        // Move idx to the first event strictly after time
        if events.isEmpty { idx = 0; return }
        var lo = 0, hi = events.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if events[mid] <= time { lo = mid + 1 } else { hi = mid }
        }
        idx = lo
    }

    private func tick() {
        let now = currentTime()
        let t0 = min(lastTime, now)
        let t1 = max(lastTime, now)
        let fireBefore = t1 + latencyCompensation
        // Fire all events e where t0 < e <= fireBefore
        while idx < events.count {
            let e = events[idx]
            if e <= t0 { idx += 1; continue }
            if e <= fireBefore {
                Haptics.impact(.rigid)
                idx += 1
            } else {
                break
            }
        }
        lastTime = now
    }
}

