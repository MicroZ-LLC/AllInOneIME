import AllInOneIMECore
import Foundation

extension ICloudSyncController {
    var keysSyncedURL: URL { KeySync.Marker.url(besides: engine.stateURL) }

    typealias KeysSynced = KeySync.Marker

    var keysSynced: KeysSynced? { KeySync.Marker.read(at: keysSyncedURL) }

    private var configIfValid: (config: Config?, settled: Bool) {
        engine.configURL == Config.defaultURL ? LiveConfig.latest : (LiveConfig.read(engine.configURL)?.config, true)
    }

    private nonisolated static let markerLock = NSLock()

    @discardableResult
    private nonisolated static func markKeysSynced(_ state: KeysSynced?, at url: URL) -> Bool {
        markerLock.withLock { writeMarker(state, at: url) }
    }

    private nonisolated static func writeMarker(_ state: KeysSynced?, at url: URL) -> Bool {
        let fm = FileManager.default
        guard let state else {
            try? fm.removeItem(at: url)
            return true
        }
        do {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(state.text.utf8).write(to: url, options: .atomic)
            return true
        } catch {
            log.error("keys-synced marker not written: \(String(describing: error), privacy: .public)")
            return false
        }
    }

    nonisolated static func narrowCopyBack(to remaining: [String], at url: URL) {
        markerLock.withLock {
            guard case let .copyingBack(listed)? = KeySync.Marker.read(at: url) else { return }
            let left = remaining.filter(listed.contains)
            _ = writeMarker(left.isEmpty ? nil : .copyingBack(left), at: url)
        }
    }

    nonisolated static func dropFromCopyBack(_ account: String, at url: URL) {
        markerLock.withLock {
            guard case let .copyingBack(accounts)? = KeySync.Marker.read(at: url), accounts.contains(account) else { return }
            let left = accounts.filter { $0 != account }
            _ = writeMarker(left.isEmpty ? nil : .copyingBack(left), at: url)
        }
    }

    private nonisolated static let changedHere = Locked(initialState: KeySyncAsks())

    private nonisolated static func removedHere(markerURL url: URL) -> @Sendable (String) -> Void {
        { account in
            changedHere.withLock { if $0.remembers { $0.accounts.insert(account) } }
            dropFromCopyBack(account, at: url)
        }
    }

    private nonisolated static func keySyncRan(settled: Bool, covering ask: Int) {
        changedHere.withLock {
            $0.unsettled = !settled
            if settled { $0.covered = max($0.covered, ask) }
            if !$0.remembers { $0.accounts = [] }
        }
    }

    private nonisolated static func startCopyBack(_ accounts: [String], at url: URL) -> [String]? {
        markerLock.withLock {
            let changed = changedHere.withLock { $0.accounts }
            let listed = accounts.filter { !changed.contains($0) }
            return writeMarker(.copyingBack(listed), at: url) ? listed : nil
        }
    }

    func applyKeySync(atLaunch: Bool = false) {
        guard let keys else { return }
        Self.applyKeySync(keys, configURL: engine.configURL, markerURL: keysSyncedURL, atLaunch: atLaunch)
    }

    func keySyncOnQueue(atLaunch: Bool = false, askedAtOnce: Bool = false) {
        guard let keys else { return }
        if !askedAtOnce { keySyncAtOnce() }
        let (configURL, markerURL) = (engine.configURL, keysSyncedURL)
        queue.async { Self.applyKeySync(keys, configURL: configURL, markerURL: markerURL, atLaunch: atLaunch) }
    }

    func keySyncAtOnce() {
        guard let keys else { return }
        Self.changedHere.withLock { $0.asked += 1 }
        keys.whenRemovedHere(Self.removedHere(markerURL: keysSyncedURL))
        turnOffIfOff(keys)
    }

    private func turnOffIfOff(_ keys: KeySync.Stores) {
        let (config, settled) = configIfValid
        guard settled else { return LiveConfig.whenRead { [weak self] in self?.turnOffIfOff(keys) } }
        if config?.iCloudSync.syncsKeys == false { keys.turnOff() }
    }

    private nonisolated static func applyKeySync(_ keys: KeySync.Stores, configURL: URL, markerURL url: URL, atLaunch: Bool) {
        let ask = changedHere.withLock { $0.asked }, moment = keys.now()
        let settled = moveKeys(keys, configURL: configURL, markerURL: url, atLaunch: atLaunch, since: moment)
        keySyncRan(settled: settled, covering: ask)
    }

    private nonisolated static func moveKeys(
        _ keys: KeySync.Stores, configURL: URL, markerURL url: URL, atLaunch: Bool,
        since moment: KeySync.Stores.Moment
    ) -> Bool {
        keys.whenRemovedHere(removedHere(markerURL: url))
        guard let config = try? Config.load(from: configURL) else {
            log.error("keys left as they are: the config can't be read")
            return false
        }
        let wanted = config.iCloudSync.syncsKeys
        let marker = markerLock.withLock { KeySync.Marker.read(at: url) }
        guard wanted ? marker != .done || atLaunch || !keys.syncing : marker != nil else {
            if keys.syncing != wanted, !keys.start(syncing: wanted, since: moment) {
                log.notice("key sync not turned on: it was turned off meanwhile")
            }
            return true
        }
        if wanted, !markKeysSynced(.moving, at: url) { return true }
        var only: Set<String>?
        if !wanted {
            guard let listed = copyBackList(keys, marker: marker, at: url) else { return false }
            only = listed
        }
        do {
            let moves = try keys.turn(syncing: wanted, only: only, since: moment)
            guard moves.isComplete else {
                if !wanted { Self.narrowCopyBack(to: moves.remaining, at: url) }
                log.error(
                    "keys not all moved \(wanted ? "into" : "out of", privacy: .public) iCloud Keychain, tried again later: \(moves.waiting.count) unreadable, \(moves.mismatched.count) left as they were"
                )
                return true
            }
            markKeysSynced(wanted ? .done : nil, at: url)
            log.notice(
                "keys \(wanted ? "sync through iCloud Keychain" : "stay in the login keychain", privacy: .public): \(moves.moved.count) moved, \(moves.superseded.count) newer already, \(moves.setAside.count) replaced copies kept"
            )
        } catch is KeySync.TurnedOff {
            if marker == nil { markKeysSynced(nil, at: url) }
            log.notice("keys not moved into iCloud Keychain: key sync was turned off meanwhile")
        } catch {
            log.error(
                "keys not moved \(wanted ? "into" : "out of", privacy: .public) iCloud Keychain: \(String(describing: error), privacy: .public)"
            )
        }
        return true
    }

    private nonisolated static func copyBackList(_ keys: KeySync.Stores, marker: KeysSynced?, at url: URL) -> Set<String>? {
        if case let .copyingBack(accounts)? = marker { return Set(accounts) }
        let accounts: [String]
        do {
            accounts = try keys.listCopyBack()
        } catch {
            log.error(
                "keys not copied back out of iCloud Keychain, tried again later: its keys can't be listed: \(String(describing: error), privacy: .public)"
            )
            return nil
        }
        return startCopyBack(accounts, at: url).map(Set.init)
    }
}

private struct KeySyncAsks {
    var asked = 0, covered = 0
    var unsettled = false
    var accounts: Set<String> = []

    var remembers: Bool { asked > covered || unsettled }
}
