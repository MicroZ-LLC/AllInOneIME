import AllInOneIMECore
import Foundation
import UserNotifications

/// A permission the start's step 2 (0.7.7) asks for: only those the input method needs whatever is typed. The others
/// macOS asks for itself, the first time a command needs them: controlling Terminal, Notes or Messages (Automation),
/// Contacts, Reminders, the microphone and speech recognition.
enum StartPermission: CaseIterable {
    /// Reading the selection, putting results in its place, the key tap that keeps a panel's keys from the app, the
    /// caret's position for the panel: AllInOneIME works without it, but much of it doesn't.
    case accessibility
    /// The notes an agent (`AgentMonitor`), a script run in the background (`ScriptTasks`) or a new version
    /// (`SystemUpdateNotices`) posts.
    case notifications

    var isRequired: Bool { self == .accessibility }

    /// System Settings' own name for it.
    var title: String {
        switch self {
        case .accessibility: return tr("辅助功能", "Accessibility")
        case .notifications: return tr("通知", "Notifications")
        }
    }

    /// What it's for, in a line.
    var purpose: String {
        switch self {
        case .accessibility:
            return tr("读取选中的文字给命令用，把结果放回原处，让面板用到的按键不传给 App，并把面板放在光标旁。",
                      "Reads the selected text for commands, puts results in place of it, keeps the keys a panel takes from the app, and places the panel at the caret.")
        case .notifications:
            return tr("不是必需的，但 agent 或脚本做完时会通知你。", "Not required, but you get a note when an agent or a script finishes.")
        }
    }

    /// Its SF Symbol, as System Settings' sidebar draws it.
    var symbol: String {
        switch self {
        case .accessibility: return "accessibility"
        case .notifications: return "bell.fill"
        }
    }
}

/// What macOS says of a permission now.
enum StartPermissionStatus: Equatable {
    case granted, notDetermined, denied
}

/// What the step's button for a permission does.
enum StartPermissionAction: Equatable {
    /// Granted: no button.
    case none
    /// Accessibility: macOS's own prompt (`AXIsProcessTrustedWithOptions`, which also lists the app in the pane), and the
    /// pane opened, where the switch is.
    case promptAndOpenSettings
    /// Never asked: macOS asks now (`UNUserNotificationCenter.requestAuthorization`).
    case request
    /// Turned down: only the user can turn it on, in its pane.
    case openSettings
}

/// The start's permissions step, as a contract: what is asked, what each button does, where each pane is. The step
/// (`StartPermissionsCard`) reads the status again every `pollInterval` while it shows, and as the app comes back.
enum StartPermissions {
    /// How often the status is looked at again while the step shows (the user turns a switch in System Settings and
    /// comes back): about once a second.
    static let pollInterval: TimeInterval = 1

    static func action(for permission: StartPermission, status: StartPermissionStatus) -> StartPermissionAction {
        guard status != .granted else { return .none }
        switch permission {
        case .accessibility: return .promptAndOpenSettings
        case .notifications: return status == .notDetermined ? .request : .openSettings
        }
    }

    /// The permission's pane in System Settings.
    static func settingsURL(for permission: StartPermission) -> URL {
        let address = switch permission {
        case .accessibility: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        case .notifications: "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
        }
        return URL(string: address) ?? URL(fileURLWithPath: "/System/Applications/System Settings.app")
    }

    /// Each permission's status from what macOS says: Accessibility has no "denied" (a process is trusted or not yet),
    /// so not trusted is not determined; the notifications' as told (`status(_:)`).
    static func status(accessibilityTrusted: Bool,
                       notifications: StartPermissionStatus) -> [StartPermission: StartPermissionStatus] {
        [.accessibility: accessibilityTrusted ? .granted : .notDetermined, .notifications: notifications]
    }

    /// The notification center's authorization as a status (as `SystemUpdateNotices.permission` reads it).
    static func status(_ authorization: UNAuthorizationStatus) -> StartPermissionStatus {
        switch authorization {
        case .notDetermined: return .notDetermined
        case .authorized, .provisional, .ephemeral: return .granted
        case .denied: return .denied
        @unknown default: return .denied
        }
    }
}
