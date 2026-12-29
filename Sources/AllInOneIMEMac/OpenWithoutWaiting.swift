import AppKit
import os

extension NSWorkspace {
    @MainActor
    public func openWithoutWaiting(_ url: URL, in application: URL? = nil, failed: (@MainActor @Sendable () -> Void)? = nil,
                                   opened: (@MainActor @Sendable () -> Void)? = nil) {
        let done: @Sendable (NSRunningApplication?, (any Error)?) -> Void = { _, error in
            guard let error else {
                if let opened { Task { @MainActor in opened() } }
                return
            }
            let reason = error as NSError
            fieldLog.error("opening failed: \(reason.domain, privacy: .public) \(reason.code, privacy: .public)")
            if let failed { Task { @MainActor in failed() } }
        }
        guard let application else { return open(url, configuration: OpenConfiguration(), completionHandler: done) }
        open([url], withApplicationAt: application, configuration: OpenConfiguration(), completionHandler: done)
    }
}
