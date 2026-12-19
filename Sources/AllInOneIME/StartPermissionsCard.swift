import AllInOneIMECore
import AppKit
import SwiftUI
import UserNotifications

/// The start's step 2 (0.7.7), one card: a row for each `StartPermission`, its icon, name and what it's for, and on the
/// right its status, live: a green checkmark once allowed, else the button that asks for it (`StartPermissions.action`).
/// The status is read as the step shows, again every `StartPermissions.pollInterval` while it does (the task ends as the
/// step is left), and as the app comes back to the front (from System Settings, where a switch was turned).
struct StartPermissionsCard: View {
    /// What the start's images show instead of what macOS says (`--settings-image … start=2`); nil: macOS's.
    static var shownStatuses: [StartPermission: StartPermissionStatus]?

    @State private var statuses: [StartPermission: StartPermissionStatus] = [:]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(StartPermission.allCases, id: \.self) { permission in
                if permission != StartPermission.allCases.first { Divider().padding(.leading, 58) }
                row(permission)
            }
        }
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.secondary.opacity(0.2)))
        .task {
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(for: .seconds(StartPermissions.pollInterval))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification).receive(on: RunLoop.main)) { _ in
            Task { await refresh() }
        }
    }

    private func row(_ permission: StartPermission) -> some View {
        HStack(spacing: 12) {
            Image(systemName: permission.symbol)
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 7).fill(permission == .accessibility ? Color.blue : Color.red))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(permission.title).fontWeight(.semibold)
                    badge(required: permission.isRequired)
                }
                // Whole, however many lines it takes (English's Accessibility line takes three at this width).
                Text(permission.purpose).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            status(permission)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
    }

    /// Required (Accessibility) or Optional (notifications).
    private func badge(required: Bool) -> some View {
        let color = required ? Color.accentColor : Color.secondary
        return Text(required ? tr("必需", "Required") : tr("可选", "Optional"))
            .font(.caption.weight(.medium)).foregroundStyle(color)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .background(Capsule().fill(color.opacity(0.15)))
    }

    @ViewBuilder
    private func status(_ permission: StartPermission) -> some View {
        if let status = statuses[permission] {
            let action = StartPermissions.action(for: permission, status: status)
            if action == StartPermissionAction.none {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).foregroundStyle(.green)
                    .help(tr("已允许", "Allowed")).accessibilityLabel(tr("已允许", "Allowed"))
            } else {
                Button(permission == .accessibility ? tr("允许", "Allow") : tr("打开", "Turn On")) { perform(action, for: permission) }
            }
        } else {
            ProgressView().controlSize(.small)  // the first look, a moment
        }
    }

    /// The button's `action`: macOS's prompt or request where it has one (each asks once), the pane where the switch is.
    private func perform(_ action: StartPermissionAction, for permission: StartPermission) {
        switch action {
        case .none:
            return
        case .promptAndOpenSettings:
            // The prompt also lists AllInOneIME in the pane, with its switch off, so it can be turned on there.
            let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
            NSWorkspace.shared.open(StartPermissions.settingsURL(for: permission))
        case .request:
            Task {
                _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
                await refresh()
            }
        case .openSettings:
            NSWorkspace.shared.open(StartPermissions.settingsURL(for: permission))
        }
    }

    /// What macOS says of each now (Accessibility at once; the notifications' asked of the notification center, off the
    /// main thread), or the images' sample.
    private func refresh() async {
        if let shown = Self.shownStatuses {
            statuses = shown
            return
        }
        var notifications = StartPermissionStatus.denied
        if Self.hasNotificationCenter {
            notifications = StartPermissions.status(await UNUserNotificationCenter.current().notificationSettings().authorizationStatus)
        }
        statuses = StartPermissions.status(accessibilityTrusted: AXIsProcessTrusted(), notifications: notifications)
    }

    /// Whether this process has a notification center: only an app does (`UNUserNotificationCenter.current()` throws in
    /// a bare executable, a build run from .build or a test's child). Without one, notifications show as turned down:
    /// the button opens their pane, and nothing is asked here.
    private static var hasNotificationCenter: Bool { Bundle.main.bundleURL.pathExtension == "app" }
}
