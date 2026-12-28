import AllInOneIMECore
import AllInOneIMEMac
import AppKit

extension UpdateController {
    private static let manifestKey = "updateManifest", signatureKey = "updateManifestSignature"
    private static let betaKey = UpdateNotifier.offersBetaKey

    var channel: URL? { LiveConfig.current.betaUpdates ? betaManifestURL : nil }

    var settledRequest: (updater: Updater, beta: URL?) {
        var updater = updater
        updater.installID = installID(config: LiveConfig.currentIfValid)
        return (updater, channel)
    }

    func askFeeds() async -> (result: Result<Updater.Found, Error>, beta: URL?) {
        await LiveConfig.settle()
        let (updater, beta) = settledRequest
        let result = await Result { try await updater.latest(beta: beta) }
        await LiveConfig.settle()
        return (result, beta)
    }

    func openDownloadPage(for manifest: UpdateManifest) {
        Task {
            if let page = await settledDownloadPage(for: manifest) {
                NSWorkspace.shared.openWithoutWaiting(page)
            } else {
                channelChanged()
            }
        }
    }

    func settledDownloadPage(for manifest: UpdateManifest) async -> URL? {
        guard (try? await confirmChannel()) != nil else { return nil }
        return releaseNotes(for: manifest.version)
    }

    func isOffered(_ version: String?) -> Bool {
        version != nil && state.manifest?.version == version
    }

    func respond(_ action: UpdateNoticeAction, version: String?) {
        do {
            try notifier.respond(action == .update && !isOffered(version) ? .open : action)
        } catch {
            log.error("could not turn update notifications off: \(String(describing: error), privacy: .public)")
        }
    }

    var remembered: UpdateManifest? {
        guard let data = defaults.data(forKey: Self.manifestKey), let signature = defaults.data(forKey: Self.signatureKey) else { return nil }
        return try? Updater.verify(manifest: data, signature: signature, publicKey: updater.publicKey)
    }

    var remembersLeftBeta: Bool { defaults.bool(forKey: Self.betaKey) && channel == nil }

    func remember(_ found: Updater.Found) {
        let concernsBeta = found.isBeta || defaults.bool(forKey: Self.betaKey)
        if concernsBeta, let remembered, remembered.version != found.manifest.version {
            dropDownloads()
            notifier.forgetOffer()
        }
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
        guard !leaveBeta(), let remembered else { return }
        show(remembered)
    }

    @discardableResult
    func channelChanged() -> Task<Void, Never> {
        Task {
            await LiveConfig.settle()
            followChannel()
        }
    }

    nonisolated static func configParsed() {
        DispatchQueue.main.async { MainActor.assumeIsolated { shared.followParsedConfig() } }
    }

    private func followParsedConfig() {
        guard leaveBeta() else { return }
        checkAgain(userInitiated: false)
    }

    func confirmChannel() async throws {
        await LiveConfig.settle()
        if Task.isCancelled || remembersLeftBeta { throw UpdateError.cancelled }
    }

    private func followChannel() {
        defaults.removeObject(forKey: Self.successKey)
        if case .installing = state { return }
        leaveBeta()
        checksOnceFree = task != nil
        check(userInitiated: true)
    }

    func checkAgain(userInitiated: Bool) {
        let asked = userInitiated || checksOnceFree
        if asked || LiveConfig.current.checkForUpdates { check(userInitiated: asked) }
    }

    func checkKeepingTheFailure() {
        check(userInitiated: false)
        checksOnceFree = true
    }

    func wasAskedMeanwhile() -> Bool {
        defer { checksOnceFree = false }
        return checksOnceFree
    }

    func checkAfterLeaving() {
        leaveBeta()
        state = .idle
        checkAgain(userInitiated: false)
    }

    private func dropDownloads() {
        quietTask?.cancel()
        automatic.discardHeld()
    }

    @discardableResult
    private func leaveBeta() -> Bool {
        guard channel == nil else { return false }
        notifier.forgetFailedBetas()
        guard remembersLeftBeta else { return false }
        if case .installing = state { return false }
        dropDownloads()
        notifier.forgetBetas()
        for key in [Self.manifestKey, Self.signatureKey, Self.betaKey, Self.successKey] { defaults.removeObject(forKey: key) }
        beforeCheck = .idle
        switch state {
        case .downloading:
            task?.cancel()
            state = .checking
        case .available, .needsNewerSystem, .failed: state = .idle
        case .idle, .checking, .upToDate, .installing: break
        }
        return true
    }
}

extension UpdateCommands {
    static func betaManifestURL(_ arguments: [String]) -> URL? {
        guard option("--manifest-url", in: arguments) == nil, let config = try? Config.load(from: Config.defaultURL) else { return nil }
        return config.betaUpdates ? Updater.betaManifestURL : nil
    }

    static func keep(_ staged: UpdateStaging.Staged, of found: Updater.Found, _ arguments: [String]) throws -> UpdateStaging.Staged {
        guard found.isBeta, betaManifestURL(arguments) == nil else { return staged }
        try? FileManager.default.removeItem(at: staged.folder)
        printError("beta updates were turned off meanwhile; nothing was installed")
        throw UpdateError.cancelled
    }
}
