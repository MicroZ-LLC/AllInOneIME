import AllInOneIMECore
import AppKit
import UserNotifications

struct AgentMonitorHost {
    var load: @MainActor (_ key: String) -> Data? = { UserDefaults.standard.data(forKey: $0) }
    var store: @MainActor (Data, _ key: String) -> Void = { UserDefaults.standard.set($0, forKey: $1) }
    var askToNotify: @MainActor () -> Void = {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }
    var notify: @MainActor (UNNotificationRequest, _ accepted: @escaping @MainActor () -> Void) -> Void = { request, accepted in
        UNUserNotificationCenter.current().add(request) { @Sendable error in
            guard error == nil else { return log.error("a notification about a background task wasn't accepted") }
            DispatchQueue.main.async { MainActor.assumeIsolated { accepted() } }
        }
    }
    var openTerminal: @Sendable (_ command: [String], _ directory: String?,
                                 _ isOver: @escaping @Sendable () -> Bool) async throws -> Bool = {
        try await AgentMonitor.openTerminal($0, in: $1, unless: $2)
    }
    var now: @MainActor () -> Date = { Date() }
    var forgetsOldEvery: TimeInterval = 3600
    var timeForResult = AgentResultAtCaret.timeForResult
}

extension AgentMonitor {
    enum AgentError: Error, LocalizedError {
        case notStarted(String)
        case failed(String)

        var errorDescription: String? {
            switch self {
            case let .notStarted(output):
                return tr("Claude Code 没能在后台开始：", "Claude Code didn't start in the background: ") + output
            case let .failed(message): return message
            }
        }
    }
}
