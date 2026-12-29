import AllInOneIMERime
import Foundation
import os

final class RimeReadinessLogger: NSObject {
    static let shared = RimeReadinessLogger()
    private let started = Date()
    private var isSlow = false

    private static let signposter = OSSignposter(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "rime")

    static func makeSession() -> RimeSession? {
        let interval = signposter.beginInterval("Rime makeSession")
        defer { signposter.endInterval("Rime makeSession", interval) }
        return RimeService.shared.makeSession()
    }

    func start() { ask(every: 0.05) }

    private func ask(every interval: TimeInterval) {
        Timer.scheduledTimer(timeInterval: interval, target: self, selector: #selector(check(_:)), userInfo: nil, repeats: true)
    }

    @objc private func check(_ timer: Timer) {
        let elapsed = Date().timeIntervalSince(started)
        if RimeService.shared.isReady {
            timer.invalidate()
            log.info("Rime ready \(elapsed, format: .fixed(precision: 2))s after launch")
            RimeService.shared.prewarmSession()
            ChineseCrashGuard.workedSoon()
            MainActor.assumeIsolated { LaunchWarmUp.run() }
        } else if elapsed > 300, !isSlow {
            timer.invalidate()
            isSlow = true
            log.error("Rime still deploying after 300s")
            ask(every: 5)
        }
    }
}
