import AllInOneIMECore
import AllInOneIMEMac
import UserNotifications

@MainActor
final class SystemUpdateNotices: UpdateNoticePoster {
    static let shared = SystemUpdateNotices()
    nonisolated static let category = "update-available"
    nonisolated static let userInfoKey = "update", versionKey = "updateVersion"
    nonisolated private static let prefix = "update-"

    func permission() async -> UpdateNoticePermission {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: return .notAsked
        case .authorized, .provisional, .ephemeral: return .allowed
        case .denied: return .denied
        @unknown default: return .denied
        }
    }

    func askPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func post(_ notice: UpdateNotice) async {
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        content.title = notice.title
        content.body = String(notice.body.prefix(240))
        content.sound = .default
        content.userInfo = [Self.userInfoKey: notice.kind.rawValue, Self.versionKey: notice.version]
        if notice.kind == .available {
            center.setNotificationCategories([UNNotificationCategory(identifier: Self.category, actions: [
                UNNotificationAction(identifier: UpdateNoticeAction.update.rawValue, title: tr("更新", "Update"), options: []),
                UNNotificationAction(identifier: UpdateNoticeAction.dontShowAgain.rawValue, title: tr("不再提示", "Don't Show Again"), options: []),
            ], intentIdentifiers: [])])
            content.categoryIdentifier = Self.category
        }
        do {
            try await center.add(UNNotificationRequest(identifier: "\(Self.prefix)\(notice.kind.rawValue)-\(notice.version)", content: content, trigger: nil))
            log.notice("update notification: \(notice.kind.rawValue, privacy: .public) \(notice.version, privacy: .public)")
        } catch {
            log.error("could not post the update notification: \(String(describing: error), privacy: .public)")
        }
    }

    func withdraw() { Self.removeDelivered() }

    nonisolated private static func removeDelivered() {
        UNUserNotificationCenter.current().getDeliveredNotifications { delivered in
            let ids = delivered.map(\.request.identifier).filter { $0.hasPrefix(prefix) }
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
        }
    }

    nonisolated static func action(_ identifier: String) -> UpdateNoticeAction? {
        if identifier == UNNotificationDefaultActionIdentifier { return .open }
        return UpdateNoticeAction(rawValue: identifier).flatMap { $0 == .open ? nil : $0 }
    }
}
