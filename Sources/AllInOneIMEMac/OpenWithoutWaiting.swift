import AppKit
import os

extension NSWorkspace {
    @MainActor
    public func openWithoutWaiting(_ url: URL, failed: (@MainActor @Sendable () -> Void)? = nil,
                                   opened: (@MainActor @Sendable () -> Void)? = nil) {
        open(url, configuration: OpenConfiguration()) { _, error in
            guard let error else {
                if let opened { Task { @MainActor in opened() } }
                return
            }
            let reason = error as NSError
            fieldLog.error("opening failed: \(reason.domain, privacy: .public) \(reason.code, privacy: .public)")
            if let failed { Task { @MainActor in failed() } }
        }
    }
}
