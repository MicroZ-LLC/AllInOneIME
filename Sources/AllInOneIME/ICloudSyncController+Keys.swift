import AllInOneIMECore
import Foundation

extension ICloudSyncController {
    /// Marks that this Mac's keys may be in iCloud Keychain (absent: they were last all in the login keychain), beside
    /// the sync record, so the self-test's is its own: written "moving" before turning key sync on moves anything, "done"
    /// once every key moved, and the accounts left when turning it off didn't copy every key back (`KeySync.Marker`).
    var keysSyncedURL: URL { KeySync.Marker.url(besides: engine.stateURL) }

    /// What the keys-synced marker says: nil when there is none. A marker of an earlier build (empty) is `done`.
    typealias KeysSynced = KeySync.Marker

    var keysSynced: KeysSynced? { KeySync.Marker.read(at: keysSyncedURL) }

    /// The config as the file has it now, nil while it doesn't parse (`LiveConfig.latest`, which every key reads; the
    /// self-test's own file read anew), and whether it is: not while a change to a large file is still being read off
    /// the main thread. What turning key sync off goes by on the main thread (`keySyncAtOnce`). A file that doesn't parse
    /// changes nothing, as on the queue.
    private var configIfValid: (config: Config?, settled: Bool) {
        engine.configURL == Config.defaultURL ? LiveConfig.latest : (LiveConfig.read(engine.configURL)?.config, true)
    }

    /// The marker's file changed only under this lock: Remove… (`dropFromCopyBack`) may come from any thread.
    private nonisolated static let markerLock = NSLock()

    /// The marker at `url` set (nil: removed); false when it couldn't be written.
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

    /// A copy-back that left `remaining`: the marker (the list it started from) lists those alone, but never one taken
    /// off the list meanwhile (`dropFromCopyBack`; the marker gone: all of them were). When this can't be written, the
    /// list before stays: it has these accounts too.
    nonisolated static func narrowCopyBack(to remaining: [String], at url: URL) {
        markerLock.withLock {
            guard case let .copyingBack(listed)? = KeySync.Marker.read(at: url) else { return }
            let left = remaining.filter(listed.contains)
            _ = writeMarker(left.isEmpty ? nil : .copyingBack(left), at: url)
        }
    }

    /// Remove… took `account` off this Mac, or a save wrote it here, while key sync was off: off the accounts the
    /// copy-back still has to copy, so that the retry doesn't bring the removed key back, nor write iCloud Keychain's
    /// over the one saved here (the marker goes with the last one).
    nonisolated static func dropFromCopyBack(_ account: String, at url: URL) {
        markerLock.withLock {
            guard case let .copyingBack(accounts)? = KeySync.Marker.read(at: url), accounts.contains(account) else { return }
            let left = accounts.filter { $0 != account }
            _ = writeMarker(left.isEmpty ? nil : .copyingBack(left), at: url)
        }
    }

    /// The accounts Remove… took off this Mac, or a save wrote here, while a key sync asked for (`keySyncAtOnce`: at
    /// launch, by every run, also one asked for while another goes on, and by Remove from iCloud…) hasn't been run by a
    /// run that started after it and settled (`KeySyncAsks`), or since a run that couldn't make the copy-back's list
    /// (`unsettled`: iCloud Keychain locked at login, the config unreadable; the marker still says "moving" or "done", so
    /// `dropFromCopyBack` has no list to take them off): a copy-back that only then lists what to copy (from "moving" or
    /// "done": key sync turned off while a round ran, or while the input method wasn't running) leaves them out
    /// (`startCopyBack`), as `dropFromCopyBack` takes them off a list already written. Kept until a run settles, the list
    /// made without them or none to make, and no longer: a key removed here long before key sync is turned on and off
    /// again is copied back as any other. In this process's memory only: after a run that couldn't list, a key removed
    /// here and the input method quit before the next run is copied back by it.
    private nonisolated static let changedHere = Locked(initialState: KeySyncAsks())

    /// What `KeySync.Stores.whenRemovedHere` is told with, for the marker at `url`: the account off the copy-back's list
    /// (`dropFromCopyBack`), and remembered for one that hasn't made its list yet (`changedHere`).
    private nonisolated static func removedHere(markerURL url: URL) -> @Sendable (String) -> Void {
        { account in
            changedHere.withLock { if $0.remembers { $0.accounts.insert(account) } }
            dropFromCopyBack(account, at: url)
        }
    }

    /// A run of `applyKeySync` ended, `settled` or not (the copy-back's list still to be made by a later one), that started
    /// after the key syncs asked for up to `ask`: until one settles, with none asked for after it started, what is removed
    /// or saved here goes on being remembered (`changedHere`).
    private nonisolated static func keySyncRan(settled: Bool, covering ask: Int) {
        changedHere.withLock {
            $0.unsettled = !settled
            if settled { $0.covered = max($0.covered, ask) }
            if !$0.remembers { $0.accounts = [] }
        }
    }

    /// A copy-back from "moving" or "done" about to start: the marker lists `accounts` (every synced one), but for those
    /// removed or saved on this Mac since it was asked for (`changedHere`). The list written; nil when it couldn't be.
    private nonisolated static func startCopyBack(_ accounts: [String], at url: URL) -> [String]? {
        markerLock.withLock {
            let changed = changedHere.withLock { $0.accounts }
            let listed = accounts.filter { !changed.contains($0) }
            return writeMarker(.copyingBack(listed), at: url) ? listed : nil
        }
    }

    /// API keys and passwords through iCloud Keychain as the config says (`ICloudSyncSettings.syncsKeys`), when it changed
    /// (in Settings, through the Assistant, while the input method wasn't running): turned on, the login keychain's keys
    /// move into iCloud Keychain; turned off, the synced ones are copied back into the login keychain and left in iCloud
    /// Keychain for the other Macs (`KeySync.Stores.turn`). The marker (`keysSynced`) says "moving" before turning on
    /// moves a key (nothing moves when it can't be written), and "done" once every key moved; turning off copies the
    /// synced keys back whenever there is a marker, even one left "moving" (keys moved before a move stopped are in iCloud
    /// Keychain alone), and removes it only once every key is copied. Before a copy-back that starts from "moving" or
    /// "done" copies a key, the marker lists every synced account ("copying back", `KeySync.Stores.listCopyBack`); when
    /// that list can't be made or written, nothing is copied back (the routing as it was: the login keychain's already
    /// when `keySyncAtOnce` asked for it), to be tried again on the next run. A move that failed, or left a key behind
    /// (one that couldn't be read, whose copy didn't read back as written, whose replaced copy couldn't be kept, or that
    /// would have gone over a key that couldn't be read), is tried again on the next run; a copy-back that throws midway keeps its list, and one that left keys behind lists their accounts:
    /// it is tried again for the listed accounts alone (Remove… or a save on this Mac takes one off the list). At launch
    /// (`atLaunch`) with key sync on, the move is made even when the marker says "done": a key left behind for its first
    /// use, or one an earlier version saved in the login keychain since, moves then. When the config can't be read (a
    /// typo while editing it by hand), nothing changes: no move, no copy-back, the routing as it was.
    func applyKeySync(atLaunch: Bool = false) {
        guard let keys else { return }
        Self.applyKeySync(keys, configURL: engine.configURL, markerURL: keysSyncedURL, atLaunch: atLaunch)
    }

    /// `keySyncAtOnce` (unless the caller has just asked it: `run`, before it looks whether a run goes on), then
    /// `applyKeySync` on the sync queue (`queue`), ahead of the run it is asked with: the keychain and the config file
    /// are never waited on on the main thread, where typing is. At launch, by every run that starts, and by Remove from
    /// iCloud…. The copy-back stays on the queue.
    func keySyncOnQueue(atLaunch: Bool = false, askedAtOnce: Bool = false) {
        guard let keys else { return }
        if !askedAtOnce { keySyncAtOnce() }
        let (configURL, markerURL) = (engine.configURL, keysSyncedURL)
        queue.async { Self.applyKeySync(keys, configURL: configURL, markerURL: markerURL, atLaunch: atLaunch) }
    }

    /// A key sync asked for, at once on the main thread, before anything waits for the sync queue (a round going on, a
    /// retry, a slow keychain): every run asks first, also one that only asks for another run once the one going on ends
    /// (`run`), and so does Remove from iCloud…. Key sync turned off (the config as `LiveConfig` has it; a file that
    /// doesn't parse changes nothing), the routed store is the login keychain's from now on, as in 0.7.5, and a move
    /// asked for before can't turn it on again (`KeySync.Stores.turnOff`): a save or Remove… right after never touches
    /// iCloud Keychain, whose keys stay for the other Macs. And from now, not from when the queue gets to it, a key
    /// removed or saved here is remembered for a copy-back still to list what it copies (`changedHere`). The config file
    /// is written before this is asked (Settings saves it first), so a run on the queue that reads it after this sees it.
    func keySyncAtOnce() {
        guard let keys else { return }
        Self.changedHere.withLock { $0.asked += 1 }
        keys.whenRemovedHere(Self.removedHere(markerURL: keysSyncedURL))
        turnOffIfOff(keys)
    }

    /// Key sync turned off in the config: the routed store the login keychain's from now on. Never by the settings as
    /// they were before a change the config file is still being read for (a large file, read off the main thread): that
    /// change may be the one turning it off, so it is looked at again once the read is in.
    private func turnOffIfOff(_ keys: KeySync.Stores) {
        let (config, settled) = configIfValid
        guard settled else { return LiveConfig.whenRead { [weak self] in self?.turnOffIfOff(keys) } }
        if config?.iCloudSync.syncsKeys == false { keys.turnOff() }
    }

    /// `applyKeySync` with `keys`, the config file at `configURL` and the marker at `markerURL`: any thread. The key syncs
    /// asked for so far and the keys' moment (`KeySync.Stores.now`) noted first, before the config and the marker are
    /// read: the move leaves as it is an account changed here since, and doesn't turn key sync on when it was turned off
    /// since (`keySyncAtOnce`); what was removed or saved here meanwhile, and until the next run, is kept until a run has
    /// made the copy-back's list without it, or found none to make (`keySyncRan`).
    private nonisolated static func applyKeySync(_ keys: KeySync.Stores, configURL: URL, markerURL url: URL, atLaunch: Bool) {
        let ask = changedHere.withLock { $0.asked }, moment = keys.now()
        let settled = moveKeys(keys, configURL: configURL, markerURL: url, atLaunch: atLaunch, since: moment)
        keySyncRan(settled: settled, covering: ask)
    }

    /// `applyKeySync`'s moves, asked for at `moment`. False when a copy-back's list may still have to be made by a later
    /// run (the config couldn't be read, iCloud Keychain's keys couldn't be listed, the list couldn't be written): the
    /// accounts changed here meanwhile (`changedHere`) are still to be left out of it.
    private nonisolated static func moveKeys(_ keys: KeySync.Stores, configURL: URL, markerURL url: URL, atLaunch: Bool,
                                             since moment: KeySync.Stores.Moment) -> Bool {
        keys.whenRemovedHere(removedHere(markerURL: url))
        guard let config = try? Config.load(from: configURL) else {
            log.error("keys left as they are: the config can't be read")
            return false
        }
        let wanted = config.iCloudSync.syncsKeys
        let marker = markerLock.withLock { KeySync.Marker.read(at: url) }
        guard wanted ? marker != .done || atLaunch || !keys.syncing : marker != nil else {
            // Turned on only when it wasn't turned off since the config was read (`keySyncAtOnce`, on the main thread).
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
                log.error("keys not all moved \(wanted ? "into" : "out of", privacy: .public) iCloud Keychain, tried again later: \(moves.waiting.count) unreadable, \(moves.mismatched.count) left as they were")
                return true
            }
            markKeysSynced(wanted ? .done : nil, at: url)
            log.notice("keys \(wanted ? "sync through iCloud Keychain" : "stay in the login keychain", privacy: .public): \(moves.moved.count) moved, \(moves.superseded.count) newer already, \(moves.setAside.count) replaced copies kept")
        } catch is KeySync.TurnedOff {
            // Turned off since the config was read: nothing moved; the run asked for with it copies back what there is.
            // A marker that wasn't there isn't left "moving": no key went into iCloud Keychain.
            if marker == nil { markKeysSynced(nil, at: url) }
            log.notice("keys not moved into iCloud Keychain: key sync was turned off meanwhile")
        } catch {
            log.error("keys not moved \(wanted ? "into" : "out of", privacy: .public) iCloud Keychain: \(String(describing: error), privacy: .public)")
        }
        return true
    }

    /// What a copy-back copies (`KeySync.Stores.turn`'s `only`): a retry's list (the marker's), or, from "moving" or
    /// "done", every synced account, listed in the marker before any is copied back, so that one copied before the
    /// copy-back throws, then removed here, isn't copied back again by the retry; but for one removed or saved here since
    /// this was asked for (`startCopyBack`). Nil when it can't be listed or written: nothing is copied back then.
    private nonisolated static func copyBackList(_ keys: KeySync.Stores, marker: KeysSynced?, at url: URL) -> Set<String>? {
        if case let .copyingBack(accounts)? = marker { return Set(accounts) }
        let accounts: [String]
        do {
            accounts = try keys.listCopyBack()
        } catch {
            log.error("keys not copied back out of iCloud Keychain, tried again later: its keys can't be listed: \(String(describing: error), privacy: .public)")
            return nil
        }
        return startCopyBack(accounts, at: url).map(Set.init)
    }
}

/// What `ICloudSyncController.changedHere` keeps: the key syncs asked for (`keySyncAtOnce`), the last of them a run that
/// settled had started after (`keySyncRan`), whether the last run couldn't make the copy-back's list, and the accounts
/// removed or saved here meanwhile.
private struct KeySyncAsks {
    var asked = 0, covered = 0
    var unsettled = false
    var accounts: Set<String> = []

    /// Whether a key removed or saved here now is remembered: a key sync asked for that no run settled since, or a run
    /// that didn't settle.
    var remembers: Bool { asked > covered || unsettled }
}
