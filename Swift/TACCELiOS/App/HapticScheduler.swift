import Foundation

final class HapticScheduler {
    private var timer: DispatchSourceTimer?
    private var start: Date?
    private var index: Int = 0
    private var schedule: [Double] = []

    func play(times: [Double]) {
        stop()
        schedule = times.sorted()
        index = 0
        start = Date()
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: .milliseconds(5))
        timer.setEventHandler { [weak self] in self?.tick() }
        timer.resume()
        self.timer = timer
    }

    func stop() {
        timer?.cancel(); timer = nil
        start = nil; index = 0; schedule.removeAll()
    }

    private func tick() {
        guard let start = start, index < schedule.count else { stop(); return }
        let elapsed = Date().timeIntervalSince(start)
        while index < schedule.count && elapsed >= schedule[index] {
            Haptics.impact(.rigid)
            index += 1
        }
        if index >= schedule.count { stop() }
    }
}

