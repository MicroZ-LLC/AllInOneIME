import AllInOneIMECore
import Foundation

extension UpdateController {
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

    func forgetInstallID() {
        defaults.removeObject(forKey: Self.installIDKey)
    }
}
