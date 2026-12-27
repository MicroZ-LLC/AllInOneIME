import AllInOneIMEMac
import AppKit

@MainActor
enum LaunchReconnect {
    static func schedule() {
        for delay in PostedKeys.reconnectDelays {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { MainActor.assumeIsolated { reconnect() } }
        }
    }

    private static func reconnect() {
        let posted = PostedKeys.reconnectApps(isSelected: { InputSourceRegistrar.currentSourceID() == InputSourceRegistrar.sourceID },
                                              mayPost: { CGPreflightPostEventAccess() },
                                              flags: CGEventSource.flagsState(.combinedSessionState),
                                              post: { $0.post(tap: .cgSessionEventTap) })
        log.notice("launch: the app in front \(posted ? "asked" : "not asked", privacy: .public) to connect before the first key")
    }
}
