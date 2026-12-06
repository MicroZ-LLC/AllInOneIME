import Foundation

/// The Chinese pack updated by itself (the owner, 2026-12-05): at the app's start and on its normal update check (the
/// shell's triggers, `LanguagePackManager`), when the pack is installed (a download, or one taken over from an old app's
/// bundle) and the signed index offers a newer version this app can use (`LanguagePackLibrary.newest`: its
/// `minAppVersion` at most the app's), that version is downloaded and installed as a download the user asks for is
/// (`LanguagePackLibrary.install`: the same signature and sha256 checks, swapped into place in one step), then the
/// shell starts librime on it again. Silent: no setting of its own, nothing on screen while it runs. Not with the app's
/// network use for updates off (`Config.checkForUpdates`, the one switch there is: there is no offline mode), never for
/// a pack that isn't installed (never added, or removed by the user). The newer version is only ever swapped in for the
/// one installed (`LanguagePackLibrary.install`'s `replacing`): a pack the user removes while it downloads stays removed,
/// and that is no failure.
///
/// A failure leaves the installed pack as it was (the install never touches it before the new one is checked), logs one
/// line, and is kept (`Record`, in the packs folder: `LanguagePackStore.autoUpdateFile`): the next trigger tries again,
/// but never sooner than `retryInterval` after it. After `failuresShown` failures in a row for the same version, the
/// Doctor says the pack needs an update (`Doctor.Facts.Pack.outdated`, its fix the Download button, which installs it as
/// any download); nothing is shown before that. A success, or the version installed otherwise, ends it.
public enum LanguagePackAutoUpdate {
    /// The least time between a failed attempt and the next.
    public static let retryInterval: TimeInterval = 6 * 3600
    /// Failures in a row of one version after which the Doctor shows it.
    public static let failuresShown = 3

    static let log = CoreLog(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "packs")

    /// What a trigger came to.
    public enum Outcome: Equatable, Sendable {
        /// The app's network use for updates is off: nothing asked.
        case off
        /// The pack isn't installed: nothing asked; or it was removed while its update ran: nothing installed.
        case notInstalled
        /// A failure less than `retryInterval` ago: nothing asked.
        case waiting
        /// The index has no newer version this app can use.
        case upToDate
        /// The newer version is installed (the shell starts the engine on it again).
        case installed(LanguagePackRecord)
        /// It failed (the index couldn't be read, or the newer version not installed); the installed pack is as it was.
        case failed
    }

    /// The failures kept between triggers, per pack.
    struct Record: Codable, Equatable {
        /// The version the failures in a row were of; nil when the index couldn't be read.
        var target: String?
        var failures: Int
        /// When the last attempt failed.
        var failed: Date
    }

    /// One trigger for `pack` (an app start, the app's update check) at `now`, from `library` (its index, its key, its
    /// app version, its packs folder), with the settings `config`. Returns once what it started has ended. Runs off the
    /// main thread (it reads and writes files, and waits on the network and tar).
    @discardableResult
    public static func run(_ pack: LanguagePack = .chinesePinyin, library: LanguagePackLibrary, config: Config,
                           now: Date = Date()) async -> Outcome {
        guard config.checkForUpdates else { return .off }
        let store = library.store
        guard let installed = store.installed(pack) else { return .notInstalled }
        let kept = store.autoUpdateRecord(pack)
        if let kept, isRecent(kept.failed, now: now) { return .waiting }
        let entry: LanguagePackIndex.Entry?
        do {
            entry = library.newest(pack, in: try await library.fetchIndex())
        } catch {
            guard !Task.isCancelled else { return .failed }
            guard store.installed(pack) != nil else { return .notInstalled }  // removed meanwhile: no failure
            // No version known: counted for none (the Doctor's count is of one version's), but tried again only later.
            store.keepAutoUpdate(pack, Record(target: kept?.target, failures: kept?.failures ?? 0, failed: now))
            log.error("language pack \(pack.id): automatic update: the index couldn't be read: \(describe(error))")
            return .failed
        }
        guard let entry, SemVer.compare(entry.version, installed.version) > 0 else {
            if kept != nil { store.keepAutoUpdate(pack, nil) }
            return .upToDate
        }
        do {
            let record = try await library.install(entry, pack: pack, replacing: installed)
            store.keepAutoUpdate(pack, nil)
            log.notice("language pack \(pack.id) \(record.version) installed by the automatic update (was \(installed.version))")
            return .installed(record)
        } catch {
            // Stopped (the app quitting, the user's download or Remove): no attempt to count.
            if Task.isCancelled || (error as? LanguagePackError) == .cancelled { return .failed }
            // Removed meanwhile (the user's Remove): nothing installed, and no failure.
            if (error as? LanguagePackError) == .removed(pack.id) || store.installed(pack) == nil {
                log.notice("language pack \(pack.id): automatic update to \(entry.version) stopped: the pack was removed")
                return .notInstalled
            }
            let failures = kept?.target == entry.version ? (kept?.failures ?? 0) + 1 : 1
            store.keepAutoUpdate(pack, Record(target: entry.version, failures: failures, failed: now))
            log.error("language pack \(pack.id): automatic update to \(entry.version) failed (\(failures) in a row), "
                + "\(installed.version) kept: \(describe(error))")
            return .failed
        }
    }

    /// Whether `date` is less than `retryInterval` before `now`; one in the future (the clock set back) is long ago.
    static func isRecent(_ date: Date, now: Date) -> Bool {
        let since = now.timeIntervalSince(date)
        return since >= 0 && since < retryInterval
    }

    private static func describe(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? String(describing: error)
    }
}

extension LanguagePackStore {
    /// Where the automatic update's failures of `pack` are kept: beside its folder, never in it (the installed pack is
    /// left as it is), named as nothing else there is (`FileOps.recoverInterruptedSwaps` leaves it alone).
    func autoUpdateFile(_ pack: LanguagePack) -> URL {
        directory.appendingPathComponent(".\(pack.id).autoupdate.json")
    }

    func autoUpdateRecord(_ pack: LanguagePack) -> LanguagePackAutoUpdate.Record? {
        guard let data = try? Data(contentsOf: autoUpdateFile(pack)) else { return nil }
        return try? JSONDecoder().decode(LanguagePackAutoUpdate.Record.self, from: data)
    }

    /// Keeps `record` (nil: forgets what was kept). One that can't be written is only a retry sooner, and a row not shown.
    func keepAutoUpdate(_ pack: LanguagePack, _ record: LanguagePackAutoUpdate.Record?) {
        let file = autoUpdateFile(pack)
        guard let record else {
            try? FileManager.default.removeItem(at: file)
            return
        }
        do {
            try JSONEncoder().encode(record).write(to: file, options: .atomic)
        } catch {
            LanguagePackAutoUpdate.log.error("language pack \(pack.id): automatic update's state not kept: \(error.localizedDescription)")
        }
    }

    /// Whether the automatic update of the installed `pack` failed `LanguagePackAutoUpdate.failuresShown` times in a row
    /// for a version newer than it (`Doctor.Facts.Pack.outdated`, whose fix downloads it).
    public func autoUpdateKeepsFailing(_ pack: LanguagePack) -> Bool {
        guard let kept = autoUpdateRecord(pack), let target = kept.target, kept.failures >= LanguagePackAutoUpdate.failuresShown,
              let installed = installed(pack) else { return false }
        return SemVer.compare(target, installed.version) > 0
    }
}
