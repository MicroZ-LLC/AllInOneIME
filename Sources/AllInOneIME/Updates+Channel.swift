import AllInOneIMECore
import AllInOneIMEMac
import Foundation

extension UpdateController {
    private static let manifestKey = "updateManifest", signatureKey = "updateManifestSignature", betaKey = "updateManifestIsBeta"

    var channel: URL? { LiveConfig.current.betaUpdates ? betaManifestURL : nil }

    var remembered: UpdateManifest? {
        guard let data = defaults.data(forKey: Self.manifestKey), let signature = defaults.data(forKey: Self.signatureKey) else { return nil }
        return try? Updater.verify(manifest: data, signature: signature, publicKey: updater.publicKey)
    }

    var remembersLeftBeta: Bool { channel == nil && defaults.bool(forKey: Self.betaKey) }

    func remember(_ found: Updater.Found) {
        defaults.set(found.data, forKey: Self.manifestKey)
        defaults.set(found.signature, forKey: Self.signatureKey)
        defaults.set(found.isBeta, forKey: Self.betaKey)
    }

    func releaseNotes(for version: String) -> URL {
        guard let manifest = remembered, manifest.version == version, let notes = manifest.notesURL.flatMap(URL.init(string:)),
              notes.scheme == "https" else { return Self.releasesPage }
        return notes
    }

    func showRemembered() {
        guard !remembersLeftBeta, let remembered else { return }
        show(remembered)
    }

    func channelChanged() {
        _ = LiveConfig.current
        LiveConfig.whenRead { [weak self] in self?.followChannel() }
    }

    private func followChannel() {
        defaults.removeObject(forKey: Self.successKey)
        if case .installing = state { return }
        if case .downloading = state { return }
        if remembersLeftBeta { leaveBeta() }
        check(userInitiated: true)
    }

    private func leaveBeta() {
        for key in [Self.manifestKey, Self.signatureKey, Self.betaKey] { defaults.removeObject(forKey: key) }
        notifier.forget()
        switch state {
        case .available, .needsNewerSystem, .failed: state = .idle
        case .idle, .checking, .upToDate, .downloading, .installing: break
        }
    }
}

extension UpdateCommands {
    static func betaManifestURL(_ arguments: [String]) -> URL? {
        guard option("--manifest-url", in: arguments) == nil, let config = try? Config.load(from: Config.defaultURL) else { return nil }
        return config.betaUpdates ? Updater.betaManifestURL : nil
    }
}
