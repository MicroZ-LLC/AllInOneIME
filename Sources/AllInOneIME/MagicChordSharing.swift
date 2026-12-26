import AllInOneIMECore
import AllInOneIMEMac
import Foundation

enum MagicChordSharing {
    static let key = "magicChordSharedWithUnknownApp"

    static func remember(_ chord: KeyShortcut?, in defaults: UserDefaults = .standard) {
        guard let chord, let flags = AllInOneIMEInputController.tapFlags(chord.modifiers) else { return defaults.removeObject(forKey: key) }
        defaults.set(name(AllInOneIMEInputController.tapKeyCode(chord), flags), forKey: key)
    }

    static func shares(_ chord: (keyCode: Int64, flags: UInt64), in defaults: UserDefaults = .standard) -> Bool {
        defaults.string(forKey: key) == name(chord.keyCode, chord.flags)
    }

    private static func name(_ keyCode: Int64, _ flags: UInt64) -> String { "\(keyCode)-\(flags)" }
}
