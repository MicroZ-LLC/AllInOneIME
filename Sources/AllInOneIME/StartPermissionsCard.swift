import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI
import UserNotifications

struct StartPermissionsCard: View {
    static var shownStatuses: [StartPermission: StartPermissionStatus]?

    var itemByItem = AccessibilityPane.opensItemByItem
    @State private var statuses: [StartPermission: StartPermissionStatus] = StartPermissionsCard.shownStatuses ?? [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            card
            if let status = statuses[.accessibility], status != .granted, let allowing = AccessibilityPane.allowing(itemByItem: itemByItem) {
                Text(allowing).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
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

    private var card: some View {
        VStack(spacing: 0) {
            ForEach(StartPermission.allCases, id: \.self) { permission in
                if permission != StartPermission.allCases.first { Divider().padding(.leading, 58) }
                row(permission)
            }
        }
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.secondary.opacity(0.2)))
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
                Text(permission.purpose).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            status(permission)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
    }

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
            ProgressView().controlSize(.small)
        }
    }

    private func perform(_ action: StartPermissionAction, for permission: StartPermission) {
        switch action {
        case .none:
            return
        case .promptAndOpenSettings:
            Self.promptForAccessibility()
        case .request:
            Task {
                _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
                await refresh()
            }
        case .openSettings:
            StartWindow.stayBehindSettings()
            SystemSettings.open(StartPermissions.settingsURL(for: permission))
        }
    }

    static func promptForAccessibility(afresh: Bool = false) {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        StartWindow.stayBehindSettings()
        SystemSettings.open(StartPermissions.settingsURL(for: .accessibility), afresh: afresh)
        AccessibilityStepsPanel.show()
        InputSourceAfterPassword.keepOurs()
    }

    private func refresh() async {
        if let shown = Self.shownStatuses {
            statuses = shown
            return
        }
        var notifications = StartPermissionStatus.denied
        if Self.hasNotificationCenter {
            notifications = StartPermissions.status(await UNUserNotificationCenter.current().notificationSettings().authorizationStatus)
        }
        let before = statuses[.accessibility]
        statuses = StartPermissions.status(accessibilityTrusted: AXIsProcessTrusted(), notifications: notifications)
        if let before, before != .granted, statuses[.accessibility] == .granted { StartWindow.comeBack() }
    }

    private static var hasNotificationCenter: Bool { Bundle.main.bundleURL.pathExtension == "app" }
}
