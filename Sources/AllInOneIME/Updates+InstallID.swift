import AllInOneIMECore
import Foundation

// The install ID the update check sends (`InstallID`), kept in the input method's own defaults: Updates.swift's
// `UpdateController`, here to keep that file from growing.

extension UpdateController {
    /// This Mac's install ID for a check (`InstallID`), in these defaults (the input method's own: never synced), made on
    /// first need. None while the config turns sending it off (the one kept is forgotten too), or doesn't parse (kept:
    /// what the user chose isn't known then).
    func installID(config: Config?) -> String? {
        guard let config else { return nil }
        guard config.sendsInstallID else {
            forgetInstallID()
            return nil
        }
        if let kept = defaults.string(forKey: Self.installIDKey), InstallID.isValid(kept) { return kept }
        let made = InstallID.make()
        defaults.set(made, forKey: Self.installIDKey)
        return made
    }

    /// Sending it turned off (Settings → Privacy): the ID kept is gone; turned on again, the next check makes a new one.
    func forgetInstallID() {
        defaults.removeObject(forKey: Self.installIDKey)
    }
}
