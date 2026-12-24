import AppKit
import os

extension NSWorkspace {
    @MainActor
    public func openWithoutWaiting(_ url: URL, failed: (@MainActor @Sendable () -> Void)? = nil) {
        open(url, configuration: OpenConfiguration()) { _, error in
            guard let error else { return }
            let reason = error as NSError
            fieldLog.error("opening failed: \(reason.domain, privacy: .public) \(reason.code, privacy: .public)")
            if let failed { Task { @MainActor in failed() } }
        }
    }
}
