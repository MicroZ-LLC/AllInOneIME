import AllInOneIMECore
import Foundation
import UserNotifications

enum StartPermission: CaseIterable {
    case accessibility
    case notifications

    var isRequired: Bool { self == .accessibility }

    var title: String {
        switch self {
        case .accessibility: return tr("辅助功能", "Accessibility")
        case .notifications: return tr("通知", "Notifications")
        }
    }

    var purpose: String {
        switch self {
        case .accessibility:
            return tr(
                "读取选中的文字给命令用，把结果放回原处，让面板用到的按键不传给 App，并把面板放在光标旁。",
                "Reads the selected text for commands, puts results in place of it, keeps the keys a panel takes from the app, and places the panel at the caret."
            )
        case .notifications:
            return tr("不是必需的，但 agent 或脚本做完时会通知你。", "Not required, but you get a note when an agent or a script finishes.")
        }
    }

    var symbol: String {
        switch self {
        case .accessibility: return "accessibility"
        case .notifications: return "bell.fill"
        }
    }
}

enum StartPermissionStatus: Equatable {
    case granted, notDetermined, denied
}

enum StartPermissionAction: Equatable {
    case none
    case promptAndOpenSettings
    case request
    case openSettings
}

enum StartPermissions {
    static let pollInterval: TimeInterval = 1

    static func action(for permission: StartPermission, status: StartPermissionStatus) -> StartPermissionAction {
        guard status != .granted else { return .none }
        switch permission {
        case .accessibility: return .promptAndOpenSettings
        case .notifications: return status == .notDetermined ? .request : .openSettings
        }
    }

    static func settingsURL(for permission: StartPermission) -> URL {
        let address =
            switch permission {
            case .accessibility: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
            case .notifications: "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
            }
        return URL(string: address) ?? URL(fileURLWithPath: "/System/Applications/System Settings.app")
    }

    static func status(
        accessibilityTrusted: Bool,
        notifications: StartPermissionStatus
    ) -> [StartPermission: StartPermissionStatus] {
        [.accessibility: accessibilityTrusted ? .granted : .notDetermined, .notifications: notifications]
    }

    static func status(_ authorization: UNAuthorizationStatus) -> StartPermissionStatus {
        switch authorization {
        case .notDetermined: return .notDetermined
        case .authorized, .provisional, .ephemeral: return .granted
        case .denied: return .denied
        @unknown default: return .denied
        }
    }
}
