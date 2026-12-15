import AllInOneIMECore
import AllInOneIMEMac
import AllInOneIMERime
import Foundation

/// The language packs on this Mac (`LanguagePackStore`) and their downloads, for the settings and the
/// input controllers. Starts librime once the Chinese pack is there (at launch, or when a download
/// finishes); until then Chinese isn't an input mode and controllers type English (`LatinEngine`).
@MainActor
final class LanguagePackManager: ObservableObject {
    static let shared = OffMainPublishLog.watched(LanguagePackManager())

    enum State: Equatable {
        case notInstalled
        /// The share downloaded so far (0…1); nil while asking the library for its index.
        case downloading(Double?)
        case installed(LanguagePackRecord)
        case failed(String)
    }

    @Published private(set) var states: [String: State] = [:]
    var store = LanguagePackStore()
    var library = LanguagePackLibrary()
    private var downloads: [String: Task<Void, Never>] = [:]
    /// The Chinese pack's automatic update under way (`updateSilently`): one at a time, never beside a download.
    private var silentUpdate: Task<Void, Never>?
    /// Whether one has started since launch (the app's update check at launch starts one too: `launch` then asks for
    /// the signed index no second time).
    private var startedSilently = false

    private init() {}

    func state(_ pack: LanguagePack) -> State {
        if let state = states[pack.id] { return state }
        return store.installed(pack).map(State.installed) ?? .notInstalled
    }

    /// The Korean and Hindi packs' tables, read once per installed version (nil without the pack).
    func hangulTables() -> HangulTables? { tables(.koreanHangul, cache: &hangulCache, load: HangulTables.load) }
    func hindiTables() -> HindiTables? { tables(.hindiPhonetic, cache: &hindiCache, load: HindiTables.load) }

    private var hangulCache: (record: LanguagePackRecord, tables: HangulTables)?
    private var hindiCache: (record: LanguagePackRecord, tables: HindiTables)?

    private func tables<T>(_ pack: LanguagePack, cache: inout (record: LanguagePackRecord, tables: T)?,
                           load: (URL) throws -> T) -> T? {
        guard case let .installed(record) = state(pack) else { return nil }
        if let cache, cache.record == record { return cache.tables }
        do {
            let tables = try load(store.folder(pack))
            cache = (record, tables)
            return tables
        } catch {
            log.error("\(pack.id, privacy: .public) unreadable: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    /// Each installed pack's size on disk as last measured, with its record then (`sizeText`).
    @Published private var sizes: [String: (record: LanguagePackRecord, bytes: Int64)] = [:]
    /// Each pack's measurement under way, by a token of its own: one the pack was removed since (its folder moved away
    /// as it walked it, a partial size) is never kept, nor shown for the same version installed again (`remove`).
    private var measuring: [String: UUID] = [:]

    /// An installed pack's size on disk, as Settings shows it: measured off the main thread (`LanguagePackStore.size`
    /// walks the pack's thousands of files, and a view's body asks each time it is drawn), once per installed version;
    /// "…" until it is.
    func sizeText(_ pack: LanguagePack) -> String {
        guard case let .installed(record) = state(pack) else { return "…" }
        if let size = sizes[pack.id], size.record == record { return ByteCountFormatter.string(fromByteCount: size.bytes, countStyle: .file) }
        guard measuring[pack.id] == nil else { return "…" }
        let (store, token) = (store, UUID())
        measuring[pack.id] = token
        DispatchQueue.global(qos: .utility).async {
            let bytes = store.size(pack)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let packs = LanguagePackManager.shared
                    guard packs.measuring[pack.id] == token else { return }
                    packs.measuring[pack.id] = nil
                    packs.sizes[pack.id] = (record, bytes)
                }
            }
        }
        return "…"
    }

    func isInstalled(_ pack: LanguagePack) -> Bool {
        // The self-test's own data (`--rime-data`) stands in for the Chinese pack.
        if pack == .chinesePinyin, RimeDirectories.override != nil { return true }
        switch state(pack) {
        case .installed: return true
        case .notInstalled: return false
        // An update or repair on its way, or one that failed (`Doctor.Facts.Pack.outdated`'s or `damaged`'s fix): the pack
        // it replaces types on.
        case .downloading, .failed: return store.installed(pack) != nil
        }
    }

    /// Whether `language` can be typed now: English always, others once their pack is installed.
    func isUsable(_ language: Language) -> Bool {
        LanguagePack.for(language).map(isInstalled) ?? true
    }

    /// `languages` without those whose pack isn't installed (yet); English when none is left.
    func usable(_ languages: [Language]) -> [Language] {
        let usable = languages.filter(isUsable)
        return usable.isEmpty ? [.english] : usable
    }

    // MARK: Launch

    /// At launch: starts the engines of the installed packs. An upgrade from a version that bundled the
    /// Chinese data, whose user typed Chinese, without the pack (the installer takes the old app's copy
    /// over; `make install` and a missing copy end up here): downloads it once, unasked, so pinyin comes back.
    func launch() {
        if isInstalled(.chinesePinyin) {
            RimeStartup.start()
            // A newer pack, looked for once the input method has started (as the update check is: `UpdateController`),
            // unless the update check at launch has looked already.
            DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
                guard let self, !self.startedSilently else { return }
                self.updateSilently()
            }
            return
        }
        guard LanguagePackMigration.wantsChinese(rimeUserFolder: RimeDirectories.user) else { return }
        keepChineseInSettings()
        log.notice("Chinese pack missing for a user who had Chinese: downloading it")
        download(.chinesePinyin)
    }

    /// A user from before packs with no settings file typed Chinese by default; a new install now starts
    /// in English, so their settings are written with Chinese as it was.
    private func keepChineseInSettings() {
        guard !FileManager.default.fileExists(atPath: Config.defaultURL.path) else { return }
        var config = Config.fresh
        config.setOrder([Language.chinese, .english])
        // Looked for again with the write: a file made meanwhile (an English word learned) stays.
        do { try config.writeIfMissing() } catch {
            log.error("could not write the settings: \(String(describing: error), privacy: .public)")
        }
    }

    // MARK: Download and remove

    /// Starts downloading `pack` (nothing if it's already on its way); `done` runs once it's installed
    /// and its engine is starting.
    func download(_ pack: LanguagePack, done: (@MainActor () -> Void)? = nil) {
        guard downloads[pack.id] == nil else { return }
        // The user's download goes first: an automatic update under way stops (not counted as failed).
        if pack == .chinesePinyin { silentUpdate?.cancel() }
        states[pack.id] = .downloading(nil)
        let library = library
        downloads[pack.id] = Task { [weak self] in
            do {
                let record = try await library.install(pack) { share in
                    Task { @MainActor in
                        guard let self, case .downloading = self.states[pack.id] else { return }
                        self.states[pack.id] = .downloading(share)
                    }
                }
                guard let self else { return }
                self.downloads[pack.id] = nil
                self.states[pack.id] = .installed(record)
                log.notice("language pack \(pack.id, privacy: .public) \(record.version, privacy: .public) installed")
                self.startEngine(pack)
                done?()
            } catch {
                guard let self else { return }
                self.downloads[pack.id] = nil
                let cancelled = Task.isCancelled || (error as? LanguagePackError) == .cancelled
                self.states[pack.id] = cancelled ? nil : .failed((error as? LocalizedError)?.errorDescription ?? "\(error)")
                log.error("language pack \(pack.id, privacy: .public) not installed: \(String(describing: error), privacy: .public)")
            }
        }
    }

    func cancel(_ pack: LanguagePack) {
        downloads[pack.id]?.cancel()
    }

    // MARK: Automatic update

    /// The Chinese pack's newer version installed in the background, if the signed index offers one this app can use
    /// (`LanguagePackAutoUpdate`, the core's: the update check's switch, the pack installed, a failure's six hours, all
    /// there): at launch and on the app's update check (`UpdateController.check`). Silent: `states` stays as it is (its
    /// pack `.installed`), nothing on screen; installed, librime starts on it again (`RimeStartup.start`: a redeploy,
    /// typing not interrupted). Only by the installed input method (not a build run from elsewhere, nor the self-test),
    /// never beside a download the user started, all of it off the main thread but the engine's start.
    func updateSilently() {
        let pack = LanguagePack.chinesePinyin
        guard silentUpdate == nil, downloads[pack.id] == nil, RimeDirectories.override == nil,
              UpdateController.shared.checksInBackground, let config = LiveConfig.currentIfValid else { return }
        startedSilently = true
        let library = library
        silentUpdate = Task.detached(priority: .utility) {
            guard UpdateLocations.runningIsInstalled else {
                await LanguagePackManager.shared.updatedSilently(nil)
                return
            }
            let outcome = await LanguagePackAutoUpdate.run(pack, library: library, config: config)
            await LanguagePackManager.shared.updatedSilently(outcome)
        }
    }

    private func updatedSilently(_ outcome: LanguagePackAutoUpdate.Outcome?) {
        silentUpdate = nil
        // Stopped meanwhile by the user's download (which shows and starts its own) or Remove (the pack stays removed).
        guard !Task.isCancelled, case let .installed(record) = outcome else { return }
        let pack = LanguagePack.chinesePinyin
        // A download the user started meanwhile has its own state; else the new version, as `state` would read it.
        if downloads[pack.id] == nil { states[pack.id] = .installed(record) }
        startEngine(pack)
    }

    /// Deletes an installed pack. librime keeps what it has loaded until the input method restarts, but
    /// nothing uses it any more: its language is no longer usable.
    func remove(_ pack: LanguagePack) {
        // The automatic update under way stops (the core's only ever swaps one in for the installed pack, too): a pack the
        // user removed never comes back.
        if pack == .chinesePinyin { silentUpdate?.cancel() }
        do {
            try store.remove(pack)
            // Known gone: `state` answers so, never reading its install.json again on the main thread.
            (states[pack.id], sizes[pack.id], measuring[pack.id]) = (.notInstalled, nil, nil)
            log.notice("language pack \(pack.id, privacy: .public) removed")
        } catch {
            states[pack.id] = .failed((error as? LocalizedError)?.errorDescription ?? "\(error)")
        }
        NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
    }

    private func startEngine(_ pack: LanguagePack) {
        if pack == .chinesePinyin { RimeStartup.start() }
        NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
    }
}

/// Starts librime on the Chinese pack: the app's own Lua linked into the pack's `lua/` beside rime-ice's scripts (the
/// pack's since its 1.1.0), Zhuyin's and Wubi's data too, and the shape codes' tables beside the pack's own (Quick's data
/// is the pack's), the fuzzy pinyin patch written (the characters too, with the app's OpenCC data for them; for the
/// Shuangpin scheme, Zhuyin, Wubi or Quick typed with as well, listed to deploy), and a full check when the pack changed
/// since the last deployment. With a pack from before 1.1.0, each of rime-ice's Lua modules its schemas, or the user's own
/// schemas and patches in the Rime user folder, name gets the app's stand-in, which does nothing (`LuaStandIn`, placed by
/// `linkCode`).
/// Deploys again if it was running already (the pack was installed anew in the same folder: a download, or the
/// automatic update).
enum RimeStartup {
    private static let deployedKey = "rimeDeployedPack"

    @MainActor
    static func start() {
        guard let shared = RimeDirectories.shared else {
            log.fault("Chinese pack missing; pinyin input disabled")
            return
        }
        let store = LanguagePackStore()
        // The app's own Lua into the pack's lua/, file by file, and its stand-ins for the modules the pack has no script
        // for (a pack from before 1.1.0), those the user's own patches name too; the whole-folder link of 0.7.6's builds goes.
        do {
            try store.linkCode(.chinesePinyin, from: RimeDirectories.code, userDir: RimeDirectories.user)
        } catch {
            log.error("could not link the Rime scripts: \(String(describing: error), privacy: .public)")
        }
        // Zhuyin's and Wubi's data beside the pack's, before their patches are written (they read the schema).
        do {
            try store.linkData(.chinesePinyin, from: RimeDirectories.zhuyin, names: PinyinScheme.zhuyinData)
        } catch {
            log.error("could not link Zhuyin's data: \(String(describing: error), privacy: .public)")
        }
        do {
            try store.linkData(.chinesePinyin, from: RimeDirectories.wubi, names: PinyinScheme.wubiData)
        } catch {
            log.error("could not link Wubi's data: \(String(describing: error), privacy: .public)")
        }
        // Quick's data is the pack's own (since its 1.1.0): links an earlier build made to the app's copy go, its files stay.
        do {
            try store.linkData(.chinesePinyin, from: nil, names: PinyinScheme.quickData)
        } catch {
            log.error("could not unlink Quick's data: \(String(describing: error), privacy: .public)")
        }
        // The shape codes' tables too (`ShapeCode.appTables`), each beside the pack's own (its Cangjie table), before the
        // patch is written (it has their filter only when they're there).
        do {
            try store.linkData(.chinesePinyin, from: RimeDirectories.auxCode, names: ShapeCode.appTables)
        } catch {
            log.error("could not link the shape codes' tables: \(String(describing: error), privacy: .public)")
        }
        // Fuzzy pinyin's patch, with the characters, by the config file as it parses: while it doesn't, the patch stays
        // as it is (the defaults aren't the user's pairs or characters), and is written once it does (`RimeFuzzy.follow`).
        let fuzzy = LiveConfig.currentIfValid.flatMap {
            RimeFuzzy.write($0.fuzzyPinyin, characters: $0.typedChinese, scheme: $0.typedPinyin, shapeCode: $0.typedShapeCode)
        }
        // The Shuangpin scheme's schema listed anew (or no longer): compiled with the rest.
        let listed = fuzzy != nil && RimeFuzzy.schemaListWritten
        let record = store.installed(.chinesePinyin)
        let deployed = "\(record?.version ?? "?")|\(record?.sha256 ?? record?.source.rawValue ?? "")|\(shared.path)"
        let packChanged = UserDefaults.standard.string(forKey: deployedKey) != deployed
        if RimeService.shared.isStarted {
            RimeService.shared.redeploy()
        } else {
            do {
                try RimeService.shared.start(
                    sharedDataDir: shared, userDataDir: RimeDirectories.user, logDir: RimeDirectories.logs,
                    fullCheck: fuzzy == .written || fuzzy == .removed || listed || packChanged, openCCDir: RimeDirectories.openCC)
                RimeReadinessLogger.shared.start()
            } catch {
                log.fault("could not start Rime: \(String(describing: error), privacy: .public)")
                return
            }
        }
        UserDefaults.standard.set(deployed, forKey: deployedKey)
    }
}
