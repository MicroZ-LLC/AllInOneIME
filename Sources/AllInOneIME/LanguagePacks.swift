import AllInOneIMECore
import AllInOneIMEMac
import AllInOneIMERime
import Foundation

@MainActor
final class LanguagePackManager: ObservableObject {
    static let shared = OffMainPublishLog.watched(LanguagePackManager())

    enum State: Equatable {
        case notInstalled
        case downloading(Double?)
        case installed(LanguagePackRecord)
        case failed(String)
    }

    @Published private(set) var states: [String: State] = [:]
    var store = LanguagePackStore()
    var library = LanguagePackLibrary()
    private var downloads: [String: Task<Void, Never>] = [:]
    private var silentUpdate: Task<Void, Never>?
    private var startedSilently = false

    private init() {}

    func state(_ pack: LanguagePack) -> State {
        if let state = states[pack.id] { return state }
        return store.installed(pack).map(State.installed) ?? .notInstalled
    }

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

    @Published private var sizes: [String: (record: LanguagePackRecord, bytes: Int64)] = [:]
    private var measuring: [String: UUID] = [:]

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
        if pack == .chinesePinyin, RimeDirectories.override != nil { return true }
        switch state(pack) {
        case .installed: return true
        case .notInstalled: return false
        case .downloading, .failed: return store.installed(pack) != nil
        }
    }

    func isUsable(_ language: Language) -> Bool {
        LanguagePack.for(language).map(isInstalled) ?? true
    }

    func usable(_ languages: [Language]) -> [Language] {
        let usable = languages.filter { isUsable($0) && !(ChineseStart.isOff && LanguagePack.for($0) == .chinesePinyin) }
        return usable.isEmpty ? [.english] : usable
    }

    func turnedOff(_ pack: LanguagePack, why: String) {
        states[pack.id] = .failed(why)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            MainActor.assumeIsolated { AllInOneIMEInputController.showLooseNotice(why, long: true) }
        }
    }

    func failureTitle(_ pack: LanguagePack) -> String {
        if ChineseStart.isOff, pack == .chinesePinyin {
            return tr("\(pack.name.text(chinese: true))语言包已暂时停用", "The \(pack.name.en) language pack is off for now")
        }
        return tr("\(pack.name.text(chinese: true))语言包没有下载成功", "The \(pack.name.en) language pack didn't download")
    }

    func launch() {
        if isInstalled(.chinesePinyin) {
            RimeStartup.start(by: .launch)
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

    private func keepChineseInSettings() {
        guard !FileManager.default.fileExists(atPath: Config.defaultURL.path) else { return }
        var config = Config.fresh
        config.setOrder([Language.chinese, .english])
        do { try config.writeIfMissing() } catch {
            log.error("could not write the settings: \(String(describing: error), privacy: .public)")
        }
    }

    func download(_ pack: LanguagePack, done: (@MainActor () -> Void)? = nil) {
        guard downloads[pack.id] == nil else { return }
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
        guard !Task.isCancelled, case let .installed(record) = outcome else { return }
        let pack = LanguagePack.chinesePinyin
        if downloads[pack.id] == nil { states[pack.id] = .installed(record) }
        startEngine(pack)
    }

    func remove(_ pack: LanguagePack) {
        if pack == .chinesePinyin { silentUpdate?.cancel() }
        do {
            try store.remove(pack)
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

enum RimeStartup {
    private static let deployedKey = "rimeDeployedPack"

    @MainActor
    static func start(by asker: ChineseStart.Asker = .user) {
        guard let shared = RimeDirectories.shared else {
            log.fault("Chinese pack missing; pinyin input disabled")
            return
        }
        let store = LanguagePackStore()
        let record = store.installed(.chinesePinyin)
        let deployed = "\(record?.version ?? "?")|\(record?.sha256 ?? record?.source.rawValue ?? "")|\(shared.path)"
        let start = RimeService.shared.isStarted ? .normal : ChineseStart.begin(pack: deployed, by: asker)
        guard start != .skipped else { return }
        do {
            try store.linkCode(.chinesePinyin, from: RimeDirectories.code, userDir: RimeDirectories.user)
        } catch {
            log.error("could not link the Rime scripts: \(String(describing: error), privacy: .public)")
        }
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
        do {
            try store.linkData(.chinesePinyin, from: nil, names: PinyinScheme.quickData)
        } catch {
            log.error("could not unlink Quick's data: \(String(describing: error), privacy: .public)")
        }
        do {
            try store.linkData(.chinesePinyin, from: RimeDirectories.auxCode, names: ShapeCode.appTables)
        } catch {
            log.error("could not link the shape codes' tables: \(String(describing: error), privacy: .public)")
        }
        let fuzzy = LiveConfig.currentIfValid.flatMap {
            RimeFuzzy.write($0.fuzzyPinyin, characters: $0.typedChinese, scheme: $0.typedPinyin, shapeCode: $0.typedShapeCode)
        }
        let listed = fuzzy != nil && RimeFuzzy.schemaListWritten
        let packChanged = UserDefaults.standard.string(forKey: deployedKey) != deployed
        if RimeService.shared.isStarted {
            RimeService.shared.redeploy()
        } else {
            do {
                try RimeService.shared.start(
                    sharedDataDir: shared, userDataDir: RimeDirectories.user, logDir: RimeDirectories.logs,
                    fullCheck: fuzzy == .written || fuzzy == .removed || listed || packChanged || start == .rebuilding, openCCDir: RimeDirectories.openCC)
                RimeReadinessLogger.shared.start()
            } catch {
                log.fault("could not start Rime: \(String(describing: error), privacy: .public)")
                ChineseStart.endedWithoutCrash()
                return
            }
        }
        UserDefaults.standard.set(deployed, forKey: deployedKey)
    }
}
