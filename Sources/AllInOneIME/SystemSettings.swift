import AllInOneIMEMac
import AppKit

@MainActor
enum SystemSettings {
    struct Window {
        let owner: pid_t
        let layer: Int
        let number: Int
    }

    private static let bundleID = "com.apple.systempreferences"

    static func open(_ url: URL, afresh: Bool = false) {
        guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first,
              afresh || hasSheet(windowsOnScreen(), of: running.processIdentifier), running.terminate() else {
            NSWorkspace.shared.openWithoutWaiting(url)
            return
        }
        Task {
            for _ in 0..<30 where !running.isTerminated { try? await Task.sleep(for: .milliseconds(100)) }
            NSWorkspace.shared.openWithoutWaiting(url)
        }
    }

    nonisolated static func hasSheet(_ windows: [Window], of app: pid_t) -> Bool {
        windows.filter { $0.owner == app && $0.layer == 0 }.count > 1
    }

    nonisolated static func covers(_ number: Int, in windows: [Window], of app: pid_t) -> Bool {
        guard let ours = windows.firstIndex(where: { $0.number == number }) else { return false }
        return windows[..<ours].contains { $0.owner == app && $0.layer == 0 }
    }

    static func covers(_ window: NSWindow) -> Bool {
        guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first else { return false }
        return covers(window.windowNumber, in: windowsOnScreen(), of: running.processIdentifier)
    }

    private static func windowsOnScreen() -> [Window] {
        let listed = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        return (listed ?? []).compactMap { window in
            guard let owner = window[kCGWindowOwnerPID as String] as? pid_t,
                  let layer = window[kCGWindowLayer as String] as? Int,
                  let number = window[kCGWindowNumber as String] as? Int else { return nil }
            return Window(owner: owner, layer: layer, number: number)
        }
    }
}
