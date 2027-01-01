import AllInOneIMEMac
import AppKit

@MainActor
enum SystemSettings {
    struct Window {
        let owner: pid_t
        let layer: Int
    }

    private static let bundleID = "com.apple.systempreferences"

    static func open(_ url: URL) {
        guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first,
              hasSheet(windowsOnScreen(), of: running.processIdentifier), running.terminate() else {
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

    private static func windowsOnScreen() -> [Window] {
        let listed = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        return (listed ?? []).compactMap { window in
            guard let owner = window[kCGWindowOwnerPID as String] as? pid_t,
                  let layer = window[kCGWindowLayer as String] as? Int else { return nil }
            return Window(owner: owner, layer: layer)
        }
    }
}
