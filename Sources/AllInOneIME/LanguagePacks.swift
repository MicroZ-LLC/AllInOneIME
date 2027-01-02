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
    @Published private(set) var offersSentenceModel = false
    var store = LanguagePackStore()
    var library = LanguagePackLibrary()
    private var downloads: [String: (turn: UUID, task: Task<Void, Never>)] = [:]
    private var silentUpdate: Task<Void, Never>?
    private var silentTurn: (pack: LanguagePack, task: Task<Void, Never>)?
    private var startedSilently = false
    private var waitsForQuiet = false
    private var whyOff = ""
    private nonisolated static let silentPacks = [LanguagePack.chinesePinyin, .koreanHangul, .hindiPhonetic]
    private nonisolated static let quietCheck: Duration = .seconds(60)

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

    static func failedTitle(_ pack: LanguagePack, installed: Bool) -> String {
        let name = pack.name.text(chinese: true)
        if installed, isOff(pack) { return tr("\(name)语言包已暂时停用", "The \(pack.name.en) language pack is off for now") }
        return installed ? tr("\(name)语言包没有更新成功", "The \(pack.name.en) language pack wasn't updated")
            : tr("\(name)语言包没有下载成功", "The \(pack.name.en) language pack didn't download")
    }

    func askForAddOns(of pack: LanguagePack) async {
        guard pack.addOns.contains(.chineseSentences) else { return }
        do {
            offersSentenceModel = try await library.offersAuthorFile(of: .chineseSentences)
        } catch {
            log.error("could not ask for the add-ons: \(String(describing: error), privacy: .public)")
        }
    }

    func isUsable(_ language: Language) -> Bool {
        LanguagePack.for(language).map(isInstalled) ?? true
    }

    func usable(_ languages: [Language]) -> [Language] {
        let usable = languages.filter { isUsable($0) && !Self.isOff($0) }
        return usable.isEmpty ? [.english] : usable
    }

    static func isOff(_ language: Language) -> Bool { LanguagePack.for(language).map(isOff) ?? false }

    static func isOff(_ pack: LanguagePack) -> Bool { pack == .chinesePinyin && RimeStartup.isOff }

    func turnedOff(_ pack: LanguagePack, why: String) {
        whyOff = why
        states[pack.id] = .failed(why)
    }

    fileprivate func staysOff(_ pack: LanguagePack) {
        guard states[pack.id] != .notInstalled else { return }
        states[pack.id] = .failed(whyOff)
    }

    fileprivate func turnedOnAgain(_ pack: LanguagePack) {
        if case .failed = states[pack.id] { states[pack.id] = nil }
        NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
    }

    func launch() {
        settleLastSwitch()
        updateAfterTheStart()
        if isInstalled(.chinesePinyin) { return RimeStartup.start(askedByUser: false) }
        guard LanguagePackMigration.wantsChinese(rimeUserFolder: RimeDirectories.user) else { return }
        keepChineseInSettings()
        log.notice("Chinese pack missing for a user who had Chinese: downloading it")
        download(.chinesePinyin)
    }

    private func updateAfterTheStart() {
        guard Self.silentPacks.contains(where: isInstalled) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
            guard let self, !self.startedSilently else { return }
            self.updateSilently()
        }
    }

    private func settleLastSwitch() {
        guard RimeDirectories.override == nil, UpdateLocations.runningIsInstalled else { return }
        if store.settle(.chinesePinyin) {
            log.notice("the last switch of the Chinese pack was cut off: the earlier pack is back")
            RimeStartup.checkEverythingAtNextStart()
        }
        let store = store
        DispatchQueue.global(qos: .utility).async { store.clearLeftovers() }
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
        if Self.isOff(pack), isInstalled(pack) {
            RimeStartup.start()
            done?()
            return
        }
        let earlier = downloads[pack.id]?.task
        guard earlier?.isCancelled != false else { return }
        let (turn, takesBackARemoval) = (UUID(), states[pack.id] == .notInstalled && store.installed(pack) != nil)
        states[pack.id] = .downloading(nil)
        downloads[pack.id] = (turn, Task { [weak self] in
            await earlier?.value
            await self?.silentUpdateStopped(pack)
            guard let self else { return }
            do {
                let record = try await installed(pack, orKept: takesBackARemoval)
                if ended(pack, turn, .success(record)) { done?() }
            } catch {
                ended(pack, turn, .failure(error))
            }
        })
    }

    private func installed(_ pack: LanguagePack, orKept kept: Bool) async throws -> LanguagePackRecord {
        if case let .installed(record) = states[pack.id] { return record }
        if kept, let record = store.installed(pack) { return record }
        try Task.checkCancellation()
        return try await LanguagePackAutoUpdate.install(pack, library: library, shell: shell(pack)) { share in
            Task { @MainActor in
                let packs = LanguagePackManager.shared
                if case .downloading = packs.states[pack.id] { packs.states[pack.id] = .downloading(share) }
            }
        }
    }

    @discardableResult
    private func ended(_ pack: LanguagePack, _ turn: UUID, _ result: Result<LanguagePackRecord, Error>) -> Bool {
        let (isLast, isWanted) = (downloads[pack.id]?.turn == turn, states[pack.id] != .notInstalled)
        if isLast { downloads[pack.id] = nil }
        switch result {
        case let .success(record):
            log.notice("language pack \(pack.id, privacy: .public) \(record.version, privacy: .public) installed")
            guard isWanted else { return false }
            states[pack.id] = .installed(record)
            if Self.isOff(pack) { RimeStartup.start() }
            NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
            return isLast
        case let .failure(error):
            let cancelled = Task.isCancelled || (error as? LanguagePackError) == .cancelled
            if isLast, isWanted { states[pack.id] = cancelled ? nil : .failed(error.localizedDescription) }
            log.error("language pack \(pack.id, privacy: .public) not installed: \(String(describing: error), privacy: .public)")
            return false
        }
    }

    func cancel(_ pack: LanguagePack) {
        downloads[pack.id]?.task.cancel()
    }

    var isTransferring: Bool {
        (silentUpdate != nil && !waitsForQuiet) || !downloads.isEmpty
    }

    func updateSilently() {
        guard silentUpdate == nil, RimeDirectories.override == nil, UpdateController.shared.checksInBackground else { return }
        startedSilently = true
        silentUpdate = Task.detached(priority: .utility) {
            let packs = LanguagePackManager.shared
            if UpdateLocations.runningIsInstalled {
                for pack in Self.silentPacks { await packs.startSilentTurn(pack)?.value }
            }
            await packs.silentUpdateEnded()
        }
    }

    private func startSilentTurn(_ pack: LanguagePack) -> Task<Void, Never>? {
        guard downloads[pack.id] == nil, let config = LiveConfig.currentIfValid else { return nil }
        let (library, shell) = (library, shell(pack))
        let task = Task.detached(priority: .utility) {
            let outcome = await LanguagePackAutoUpdate.run(pack, library: library, config: config, shell: shell)
            await LanguagePackManager.shared.updatedSilently(pack, outcome)
        }
        silentTurn = (pack, task)
        return task
    }

    private func updatedSilently(_ pack: LanguagePack, _ outcome: LanguagePackAutoUpdate.Outcome) {
        (silentTurn, waitsForQuiet) = (nil, false)
        guard case let .installed(record) = outcome, states[pack.id] != .notInstalled, !Self.isOff(pack) else { return }
        states[pack.id] = .installed(record)
    }

    private func silentUpdateEnded() {
        (silentUpdate, waitsForQuiet) = (nil, false)
    }

    private func silentUpdateStopped(_ pack: LanguagePack) async {
        guard let running = silentTurn, running.pack == pack else { return }
        running.task.cancel()
        await running.task.value
    }

    private func shell(_ pack: LanguagePack) -> LanguagePackShell {
        let trial: @Sendable () async -> Bool = { await PackTrial.types() }
        return LanguagePackShell(
            config: { await MainActor.run { LiveConfig.currentIfValid } },
            untilQuiet: { try await LanguagePackManager.shared.untilQuiet() },
            types: pack == .chinesePinyin ? trial : nil,
            reload: { await LanguagePackManager.shared.reload(pack) },
            freeBytes: { folder in
                let room = try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
                return [room?.volumeAvailableCapacityForImportantUsage, room?.volumeAvailableCapacity.map(Int64.init)].compactMap { $0 }.max()
            })
    }

    private func untilQuiet() async throws -> Bool {
        var waited = false
        while !isQuiet() {
            waited = true
            try await Task.sleep(for: Self.quietCheck, tolerance: .seconds(15))
        }
        return waited
    }

    private func isQuiet() -> Bool {
        waitsForQuiet = true
        let updates = UpdateController.shared
        if case .installing = updates.state { return false }
        guard updates.quiet().isQuiet(now: ProcessInfo.processInfo.systemUptime) else { return false }
        waitsForQuiet = false
        return true
    }

    private func reload(_ pack: LanguagePack) {
        if pack == .chinesePinyin {
            RimeStartup.start()
        } else if states[pack.id] != .notInstalled {
            states[pack.id] = store.installed(pack).map(State.installed) ?? .notInstalled
        }
        if pack == .chineseSentences { startRimeIfInstalled() }
        NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
    }

    func remove(_ pack: LanguagePack) {
        downloads[pack.id]?.task.cancel()
        guard downloads[pack.id] != nil || silentTurn?.pack == pack else { return removeNow(pack) }
        states[pack.id] = .notInstalled
        Task {
            while let running = downloads[pack.id]?.task { await running.value }
            await silentUpdateStopped(pack)
            if states[pack.id] == .notInstalled { removeNow(pack) }
        }
    }

    private func removeNow(_ pack: LanguagePack) {
        if pack == .chinesePinyin || pack == .chineseSentences { SentenceModel.followForReadAhead(sharedData: nil) }
        do {
            try store.remove(pack)
            (states[pack.id], sizes[pack.id], measuring[pack.id]) = (.notInstalled, nil, nil)
            log.notice("language pack \(pack.id, privacy: .public) removed")
            removeAddOns(of: pack)
        } catch {
            states[pack.id] = .failed(error.localizedDescription)
            if isInstalled(.chinesePinyin) { SentenceModel.followForReadAhead(sharedData: RimeDirectories.shared) }
        }
        if pack == .chineseSentences { startRimeIfInstalled() }
        NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
    }

    private func removeAddOns(of pack: LanguagePack) {
        for addOn in pack.addOns {
            let isOnDisk = FileManager.default.fileExists(atPath: store.folder(addOn).path)
            if isOnDisk || downloads[addOn.id] != nil { remove(addOn) }
        }
    }

    private func startRimeIfInstalled() {
        if isInstalled(.chinesePinyin) { RimeStartup.start() }
    }
}

enum RimeStartup {
    private static let deployedKey = "rimeDeployedPack"

    static func checkEverythingAtNextStart() {
        UserDefaults.standard.removeObject(forKey: deployedKey)
    }

    struct CrashGuard {
        var begin: @MainActor (_ pack: String, _ askedByUser: Bool) -> EngineStartGuard.Start
        var failed: @MainActor () -> Void
    }

    @MainActor static var crashGuard: CrashGuard?
    @MainActor private(set) static var isOff = false

    private static func linkWhatThePackLacks(_ store: LanguagePackStore) {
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
        do {
            let model = store.installed(.chineseSentences).map { _ in store.folder(.chineseSentences) }
            try store.linkData(.chinesePinyin, from: model, names: [SentenceModel.fileName])
        } catch {
            log.error("could not link the sentence model: \(String(describing: error), privacy: .public)")
        }
    }

    @MainActor
    static func start(askedByUser: Bool = true) {
        guard let shared = RimeDirectories.shared else {
            log.fault("Chinese pack missing; pinyin input disabled")
            return
        }
        let store = LanguagePackStore()
        let record = store.installed(.chinesePinyin)
        let deployed = "\(record?.version ?? "?")|\(record?.sha256 ?? record?.source.rawValue ?? "")|\(shared.path)"
        let start = RimeService.shared.isStarted ? .normal : crashGuard?.begin(deployed, askedByUser) ?? .normal
        guard start != .skipped else {
            isOff = true
            return
        }
        linkWhatThePackLacks(store)
        SentenceModel.followForReadAhead(sharedData: shared)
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
                crashGuard?.failed()
                if isOff { LanguagePackManager.shared.staysOff(.chinesePinyin) }
                return
            }
        }
        if isOff {
            isOff = false
            LanguagePackManager.shared.turnedOnAgain(.chinesePinyin)
        }
        UserDefaults.standard.set(deployed, forKey: deployedKey)
    }
}
