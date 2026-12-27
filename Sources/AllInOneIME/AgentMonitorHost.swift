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
                                 _ isOver: @escaping @Sendable () -> Bool) async throws -> Bool = { command, directory, isOver in
        try await withCheckedThrowingContinuation { ended in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try TerminalLauncher.launch(command, name: "claude-open", directory: directory, unless: isOver) { ended.resume(returning: $0) }
                } catch {
                    ended.resume(throwing: error)
                }
            }
        }
    }
    var now: @MainActor () -> Date = { Date() }
    var forgetsOldEvery: TimeInterval = 3600
    var timeForResult = AgentResultAtCaret.timeForResult
}
