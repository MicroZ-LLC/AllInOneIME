import AppKit
import Carbon
import InputMethodKit

/// Secure event input is a session-wide flag: password fields, terminals' "Secure Keyboard Entry",
/// sudo prompts and the lock screen turn it on. macOS reports only one owner process and may
/// attribute it to loginwindow, so the owner can't always be trusted.
///
/// Policy: while it is on, nothing is ever sent to the model (InputController checks that before
/// every conversion). Local composing is also turned off in the app that reports owning it, in
/// terminals (their password prompts don't restrict input sources), and when the owner is unknown.
enum SecureInput {
    /// This Mac's secure event input, the one place it is read (`isOn`, `ownerPID`, `blocksComposing` go by it): nil
    /// when it's off; when it's on, how to ask which process turned it on (-1 when macOS doesn't tell), asked only when
    /// the owner is wanted. The tests' children replace it: the Mac that runs them may hold secure input itself (its
    /// lock screen's password field), which isn't theirs.
    nonisolated(unsafe) static var probe: () -> (() -> pid_t)? = {
        guard IsSecureEventInputEnabled() else { return nil }
        return {
            let session = CGSessionCopyCurrentDictionary() as? [String: Any]
            guard let pid = session?["kCGSSessionSecureInputPID"] as? NSNumber else { return -1 }
            return pid_t(truncating: pid)
        }
    }

    static var isOn: Bool { probe() != nil }

    /// Process that turned on secure event input: nil when off, -1 when on but the owner is unknown.
    static func ownerPID() -> pid_t? { probe()?() }

    /// Terminal apps, by bundle ID. A terminal runs every line it's given, so output goes in as one line there
    /// (InputController.isTerminal); ⌘V is left to it (`pastesIntoDraft`), and nothing is composed in it during
    /// secure input. A terminal inside an editor (VS Code, Cursor, JetBrains) has the editor's bundle ID, so it
    /// can't be told apart from the editor.
    static let terminals: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "dev.warp.Warp-Stable",
        "dev.warp.Warp-Preview", "net.kovidgoyal.kitty", "org.alacritty", "com.github.wez.wezterm",
        "co.zeit.hyper", "org.tabby", "com.raphaelamorim.rio", "dev.commandline.waveterm",
    ]

    /// True when nothing should be composed for `client` (keys then go to the app as typed).
    static func blocksComposing(_ client: IMKTextInput?) -> Bool {
        guard let pid = ownerPID() else { return false }
        let target = client?.bundleIdentifier()
        if let target, terminals.contains(target) { return true }
        guard pid > 0,
              let owner = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier,
              let target
        else { return true }  // can't tell who owns it: be safe
        return owner == target
    }

    static func ownerDescription() -> String {
        guard let pid = ownerPID() else { return "off" }
        let name = pid > 0 ? NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "pid \(pid)" : "unknown"
        return "held by \(name)"
    }
}
