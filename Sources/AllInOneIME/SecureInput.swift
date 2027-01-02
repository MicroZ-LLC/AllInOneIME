import AppKit
import Carbon
import InputMethodKit

enum SecureInput {
    nonisolated(unsafe) static var probe: () -> (() -> pid_t)? = {
        guard IsSecureEventInputEnabled() else { return nil }
        return {
            let session = CGSessionCopyCurrentDictionary() as? [String: Any]
            guard let pid = session?["kCGSSessionSecureInputPID"] as? NSNumber else { return -1 }
            return pid_t(truncating: pid)
        }
    }

    static var isOn: Bool { probe() != nil }

    static func ownerPID() -> pid_t? { probe()?() }

    static let terminals: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "dev.warp.Warp-Stable",
        "dev.warp.Warp-Preview", "net.kovidgoyal.kitty", "org.alacritty", "com.github.wez.wezterm",
        "co.zeit.hyper", "org.tabby", "com.raphaelamorim.rio", "dev.commandline.waveterm",
    ]

    static let passwordAgents: Set<String> = ["com.apple.SecurityAgent", "com.apple.loginwindow"]

    nonisolated(unsafe) static var frontmost: () -> pid_t? = { NSWorkspace.shared.frontmostApplication?.processIdentifier }

    nonisolated(unsafe) static var bundleID: (pid_t) -> String? = { NSRunningApplication(processIdentifier: $0)?.bundleIdentifier }

    static func asksOnlyForPasswords(_ app: String) -> Bool { app.hasPrefix("com.apple.LocalAuthentication") }

    static func blocksComposing(_ client: IMKTextInput?) -> Bool {
        let target = client?.bundleIdentifier()
        if let target, asksOnlyForPasswords(target) { return true }
        guard let pid = ownerPID() else { return false }
        if let target, terminals.contains(target) || passwordAgents.contains(target) { return true }
        guard pid > 0, let owner = bundleID(pid), let target else { return true }
        return owner == target || !terminals.contains(owner) && frontmost() == pid
    }

    static func ownerDescription() -> String {
        guard let pid = ownerPID() else { return "off" }
        let name = pid > 0 ? bundleID(pid) ?? "pid \(pid)" : "unknown"
        return "held by \(name)"
    }
}
