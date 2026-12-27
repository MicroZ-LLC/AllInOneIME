import AllInOneIMECore
import Carbon
import Foundation

public struct MacChordTakers: MagicChordTakers {
    public var systemHotkeys: @Sendable () -> (copied: [SymbolicHotkey], preferences: [SymbolicHotkey])
    public var launchers: @Sendable () -> [LauncherHotkey]
    public var language: @Sendable () -> String

    public init(
        systemHotkeys: @escaping @Sendable () -> (copied: [SymbolicHotkey], preferences: [SymbolicHotkey]),
        launchers: @escaping @Sendable () -> [LauncherHotkey], language: @escaping @Sendable () -> String
    ) {
        self.systemHotkeys = systemHotkeys
        self.launchers = launchers
        self.language = language
    }

    public static var system: MacChordTakers {
        MacChordTakers(
            systemHotkeys: { (copied: copiedHotkeys(), preferences: preferenceHotkeys()) },
            launchers: { LauncherHotkeys.installed() }, language: { UIText.language })
    }

    public func takers(of chord: KeyShortcut) -> [MagicChordTaker] {
        var found: [MagicChordTaker] = []
        let hotkeys = systemHotkeys()
        if let ids = SymbolicHotkeys.takenIDs(chord, copied: hotkeys.copied, preferences: hotkeys.preferences) {
            if ids.isEmpty {
                found.append(MagicChordTaker(kind: .system, name: ""))
            } else {
                let language = language()
                let names = ids.map { SymbolicHotkeys.displayName(id: $0, language: language) }
                let words = InterfaceWords(language: language), and = words.tr("和", "and")
                let joiner = words.chinese ? and : " \(and) "
                found.append(MagicChordTaker(kind: .systemHotkey(ids: ids), name: names.joined(separator: joiner)))
            }
        }
        let code = MacKeyboard.keyCode(usage: chord.usage) ?? chord.keyCode
        let wanted = chord.modifiers.intersection(SymbolicHotkeys.kinds)
        for launcher in launchers() where launcher.keyCode == code && launcher.modifiers.intersection(SymbolicHotkeys.kinds) == wanted {
            found.append(MagicChordTaker(kind: .app(bundleID: launcher.bundleID), name: launcher.name))
        }
        return found
    }

    static func copiedHotkeys() -> [SymbolicHotkey] {
        var array: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&array) == noErr, let entries = array?.takeRetainedValue() as? [[String: Any]] else { return [] }
        return SymbolicHotkeys.fromCopied(entries)
    }

    static func preferenceHotkeys() -> [SymbolicHotkey] {
        SymbolicHotkeys.fromPreferences(SystemSymbolicHotkeyWriter.allHotkeys())
    }
}
