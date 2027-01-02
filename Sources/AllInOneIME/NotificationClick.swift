import Foundation
import UserNotifications

@MainActor
enum NotificationClick {
    private static let timeToReopen: TimeInterval = 2
    private static var last = -TimeInterval.infinity

    static func note() { last = ProcessInfo.processInfo.systemUptime }

    static func takesReopen() -> Bool {
        defer { last = -.infinity }
        return ProcessInfo.processInfo.systemUptime - last < timeToReopen
    }
}

extension AgentMonitor {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        let (id, result) = (info["agent"] as? String, info[ScriptTasks.resultKey] as? String)
        let goesBack = info[Self.goesBackKey] as? Bool == true
        let update = info[SystemUpdateNotices.userInfoKey] is String ? SystemUpdateNotices.action(response.actionIdentifier) : nil
        let version = info[SystemUpdateNotices.versionKey] as? String
        DispatchQueue.main.async {
            if id != nil || result != nil { MainActor.assumeIsolated { NotificationClick.note() } }
            if let id { MainActor.assumeIsolated { AgentMonitor.shared.follow(id, goesBack: goesBack) } }
            if let result { MainActor.assumeIsolated { ScriptTasks.shared.openResult(file: result) } }
            if let update { MainActor.assumeIsolated { UpdateController.shared.respond(update, version: version) } }
            completionHandler()
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
