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

    static func blocksComposing(_ client: IMKTextInput?) -> Bool {
        guard let pid = ownerPID() else { return false }
        let target = client?.bundleIdentifier()
        if let target, terminals.contains(target) { return true }
        guard pid > 0,
              let owner = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier,
              let target
        else { return true }
        return owner == target
    }

    static func ownerDescription() -> String {
        guard let pid = ownerPID() else { return "off" }
        let name = pid > 0 ? NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "pid \(pid)" : "unknown"
        return "held by \(name)"
    }
}
