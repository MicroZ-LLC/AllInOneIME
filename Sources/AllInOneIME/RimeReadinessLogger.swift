import AllInOneIMERime
import Foundation
import os

/// Logs once when librime has finished deploying after launch (keys pass through until then).
final class RimeReadinessLogger: NSObject {
    static let shared = RimeReadinessLogger()
    private let started = Date()

    func start() {
        Timer.scheduledTimer(timeInterval: 0.05, target: self, selector: #selector(check(_:)), userInfo: nil, repeats: true)
    }

    @objc private func check(_ timer: Timer) {
        let elapsed = Date().timeIntervalSince(started)
        if RimeService.shared.isReady {
            timer.invalidate()
            log.info("Rime ready \(elapsed, format: .fixed(precision: 2))s after launch")
            MainActor.assumeIsolated { LaunchWarmUp.run() }
        } else if elapsed > 300 {
            timer.invalidate()
            log.error("Rime still deploying after 300s")
        }
    }
}
