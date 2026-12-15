import AllInOneIMERime
import Foundation
import os

/// Tracks deployment after launch and the cost of creating sessions once ready.
final class RimeReadinessLogger: NSObject {
    static let shared = RimeReadinessLogger()
    private let started = Date()

    private static let signposter = OSSignposter(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "rime")

    /// Includes the first key after sync or redeploy, when the field's old session is invalid.
    static func makeSession() -> RimeSession? {
        let interval = signposter.beginInterval("Rime makeSession")
        defer { signposter.endInterval("Rime makeSession", interval) }
        return RimeService.shared.makeSession()
    }

    func start() {
        Timer.scheduledTimer(timeInterval: 0.05, target: self, selector: #selector(check(_:)), userInfo: nil, repeats: true)
    }

    @objc private func check(_ timer: Timer) {
        let elapsed = Date().timeIntervalSince(started)
        if RimeService.shared.isReady {
            timer.invalidate()
            log.info("Rime ready \(elapsed, format: .fixed(precision: 2))s after launch")
            RimeService.shared.prewarmSession()
            MainActor.assumeIsolated { LaunchWarmUp.run() }
        } else if elapsed > 300 {
            timer.invalidate()
            log.error("Rime still deploying after 300s")
        }
    }
}
