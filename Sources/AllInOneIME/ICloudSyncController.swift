import AllInOneIMECore
import AllInOneIMEMac
import AllInOneIMERime
import AppKit
import CoreGraphics

@MainActor
final class ICloudSyncController: ObservableObject {
    static let shared = OffMainPublishLog.watched(ICloudSyncController())

    enum Status: Equatable {
        case off
        case unavailable
        case syncing
        case synced(Date)
        case waiting
        case failed(String)
    }

    @Published private(set) var status: Status = .off
    @Published private(set) var lastSync: Date?
    @Published private(set) var driveAvailable = true
    @Published private(set) var folderExists = false
    @Published private(set) var refused: [String: ICloudSync.Problem] = [:]
    @Published private(set) var questionsError: String?
    @Published private(set) var running = false

    var engine = ICloudSyncEngine(folder: .iCloudDrive(), environment: liveEnvironment, machineID: MachineIdentity.syncID)
    var syncRime: @MainActor (URL) -> Bool = { folder in
        guard let user = RimeService.shared.userDataDir, RimeService.shared.isReady else { return false }
        do {
            try RimeSync.setSyncDir(folder, userDataDir: user)
        } catch {
            log.error("iCloud sync: could not set Rime's sync folder: \(String(describing: error), privacy: .public)")
            return false
        }
        return RimeService.shared.syncUserData()
    }
    var stopRime: @MainActor (URL) -> Void = { folder in
        guard let user = RimeService.shared.userDataDir else { return }
        _ = try? RimeSync.removeSyncDir(ifItIs: folder, userDataDir: user)
    }
    var resetRimeInstallation: @MainActor () -> Void = {
        guard let user = RimeService.shared.userDataDir else { return }
        if (try? RimeSync.resetInstallationID(userDataDir: user)) == true {
            log.notice("iCloud sync: copied from another Mac; Rime gets an installation id of its own")
        }
    }
    var secondsSinceKey: () -> TimeInterval = { RecentInput.shared.secondsSinceKey }
    var composing: @MainActor () -> Bool = { AllInOneIMEInputController.activeController?.composer.isComposing ?? false }
    var applyChanges: @MainActor (ICloudSyncEngine.Report) -> Void = { ICloudSyncController.applyLive($0) }
    var keys: KeySync.Stores? = KeySync.system

    let queue = DispatchQueue(label: "AllInOneIME.iCloudSync", qos: .utility)
    private var started = false
    private var pending: DispatchWorkItem?
    private var again = false
    private var watchers: [DispatchSourceFileSystemObject] = []
    private struct Watched: Hashable {
        var path: String
        var inode: UInt64?
    }
    private var watched: [Watched] = []
    private var poll: Timer?
    private var rimeTimer: Timer?
    private var lastRimeSync: Date?
    private var rimeWanted = false
    private var rimeSyncDirSet: Bool?
    private var lookingForLearnedWords = false
    private var sample = false

    static let rimeResetKey = "iCloudSyncResetRimeInstallation"
    static let debounce: TimeInterval = 5
    static let pollInterval: TimeInterval = 5 * 60
    static let rimeInterval: TimeInterval = 30 * 60
    static let rimeIdle: TimeInterval = 30

    nonisolated static var liveEnvironment: ICloudSync.Environment {
        ICloudSync.Environment(
            keySource: { APIKeys.source($0) }, savedHost: { APIKeys.savedHost($0) },
            awsProfiles: { AWSSharedConfig.profileNames() },
            offeredProviders: Provider.offered, interfaceLanguages: InterfaceLanguage.shipped())
    }

    private var config: Config {
        engine.configURL == Config.defaultURL ? LiveConfig.current : LiveConfig.read(engine.configURL)?.config ?? .default
    }

    private var settings: ICloudSyncSettings { config.iCloudSync }

    private var rimeFolder: URL { engine.folder.url.appendingPathComponent(ICloudSync.rimeFolder) }

    func start() {
        guard !started, !sample else { return }
        started = true
        keySyncOnQueue(atLaunch: true)
        rewatch()
        poll = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { _ in
            MainActor.assumeIsolated { ICloudSyncController.shared.runIfOn() }
        }
        rimeTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            MainActor.assumeIsolated { ICloudSyncController.shared.rimeIfDue() }
        }
        rimeWanted = true
        schedule(after: 3)
    }

    func changed() {
        keySyncAtOnce()
        schedule(after: Self.debounce)
    }

    func syncNow() {
        run()
        let on = settings
        if on.enabled, on.learnedWords { syncLearnedWords() }
    }

    private func schedule(after delay: TimeInterval) {
        pending?.cancel()
        let work = DispatchWorkItem { MainActor.assumeIsolated { ICloudSyncController.shared.run() } }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func runIfOn() {
        if settings.enabled { run() }
    }

    func run() {
        pending?.cancel()
        pending = nil
        guard !sample else { return }
        QuestionHistoryStore.finishForgetAtLaunch()
        keySyncAtOnce()
        guard !running else {
            again = true
            return
        }
        running = true
        var engine = self.engine
        engine.writeConfig = { (config: Config, old: Config, keys: Set<String>, url: URL) throws -> Set<String> in
            let written = try ICloudSync.writeConfig(config, readAs: old, keys: keys, at: url)
            if !written.isEmpty {
                DispatchQueue.main.async { NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil) }
            }
            return written
        }
        keySyncOnQueue(askedAtOnce: true)
        queue.async {
            let on = ((try? Config.load(from: engine.configURL)) ?? .default).iCloudSync
            let available = engine.folder.isAvailable
            let report = engine.run()
            let state = ICloudSync.State.load(from: engine.stateURL)
            let exists = engine.folder.exists
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    ICloudSyncController.shared.finish(report, state: state, settings: on, available: available, exists: exists)
                }
            }
        }
    }

    private func finish(
        _ report: ICloudSyncEngine.Report, state: ICloudSync.State, settings on: ICloudSyncSettings,
        available: Bool, exists: Bool
    ) {
        running = false
        driveAvailable = available
        folderExists = exists
        lastSync = state.lastSync
        refused = report.refused
        questionsError = report.questionsError
        switch report.outcome {
        case .off: status = .off
        case .unavailable: status = .unavailable
        case .synced: status = .synced(state.lastSync ?? Date())
        case .waiting: status = .waiting
        case let .failed(message):
            status = .failed(message)
            log.error("iCloud sync failed: \(message, privacy: .public)")
        }
        if !(on.enabled && on.learnedWords), rimeSyncDirSet != false {
            stopRime(rimeFolder)
            rimeSyncDirSet = false
        }
        if report.newMachine { UserDefaults.standard.set(true, forKey: Self.rimeResetKey) }
        for (key, problem) in report.rejected.sorted(by: { $0.key < $1.key }) {
            log.notice("iCloud sync: \(key, privacy: .public) from iCloud not applied: \(problem.rawValue, privacy: .public)")
        }
        if !report.replacedCommands.isEmpty {
            log.notice(
                "iCloud sync: custom commands merged; iCloud's of the same name kept over this Mac's: \(report.replacedCommands.joined(separator: ", "), privacy: .public)"
            )
        }
        if !report.unconfirmedCommands.isEmpty {
            log.notice("iCloud sync: \(report.unconfirmedCommands.count) suggestions command(s) from another Mac to allow in Settings")
            let text = Self.unconfirmedNotice(report.unconfirmedCommands)
            if let field = AllInOneIMEInputController.activeController {
                field.showNotice(text, client: nil, long: true)
            } else {
                AllInOneIMEInputController.showLooseNotice(text, long: true)
            }
        }
        if report.joining.contains(.settings), report.configKeys.contains("redaction") {
            log.notice("iCloud sync: joining took the switches for hiding sensitive information from iCloud")
        }
        if report.joining.contains(.hiddenWords), report.configKeys.contains("redaction") {
            log.notice("iCloud sync: joining merged the hidden words with iCloud's")
        }
        if let aside = report.setAside {
            log.error("iCloud sync: a file in iCloud couldn't be read; set aside as \(aside, privacy: .public)")
        }
        if let aside = report.questionsSetAside {
            log.error("iCloud sync: the recent questions on this Mac couldn't be read; set aside as \(aside, privacy: .public)")
        }
        if let error = report.questionsError {
            log.error("iCloud sync: recent questions not set aside, tried again next time: \(error, privacy: .private)")
        }
        if !report.applied.isEmpty || !report.uploaded.isEmpty {
            log.notice("iCloud sync: \(report.applied.count) in, \(report.uploaded.count) out")
        }
        if !report.configKeys.isEmpty || report.jargonChanged || report.questionsChanged { applyChanges(report) }
        rewatch()
        if on.enabled, on.learnedWords, lastRimeSync == nil { rimeWanted = true }
        if again {
            again = false
            run()
        }
    }

    func syncLearnedWords(timed: Bool = false) {
        guard !sample, !lookingForLearnedWords else { return }
        let on = settings
        guard on.enabled, on.learnedWords else { return }
        lookingForLearnedWords = true
        let (folder, rimeFolder) = (engine.folder, rimeFolder)
        queue.async {
            let available = folder.isAvailable
            if available { try? FileManager.default.createDirectory(at: rimeFolder, withIntermediateDirectories: true) }
            let asked = available ? folder.downloadAll(in: ICloudSync.rimeFolder) : nil
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.lookingForLearnedWords = false
                    guard let asked, self.stillWanted(folder.url) else { return }
                    self.rimeSyncDirSet = true
                    guard asked == 0, !self.composing(), !timed || self.secondsSinceKey() >= Self.rimeIdle else {
                        self.rimeWanted = true
                        if asked > 0 {
                            log.notice("iCloud sync: learned words wait for \(asked, privacy: .public) file(s) to come from iCloud")
                        }
                        return
                    }
                    self.syncRimeNow()
                }
            }
        }
    }

    private func stillWanted(_ folder: URL) -> Bool {
        let (now, settled) = engine.configURL == Config.defaultURL ? LiveConfig.latest : (config, true)
        guard settled else {
            rimeWanted = true
            return false
        }
        let on = (now ?? .default).iCloudSync
        guard on.enabled, on.learnedWords, engine.folder.url == folder else {
            log.notice("iCloud sync: learned words not synced: turned off, or the folder changed, meanwhile")
            return false
        }
        return true
    }

    private func syncRimeNow() {
        if UserDefaults.standard.bool(forKey: Self.rimeResetKey), RimeService.shared.userDataDir != nil {
            resetRimeInstallation()
            UserDefaults.standard.removeObject(forKey: Self.rimeResetKey)
        }
        if syncRime(rimeFolder) {
            lastRimeSync = Date()
            rimeWanted = false
            log.notice("iCloud sync: learned words synced with Rime")
        }
    }

    private func rimeIfDue() {
        let on = settings
        guard on.enabled, on.learnedWords else { return }
        let due = rimeWanted || lastRimeSync.map { Date().timeIntervalSince($0) >= Self.rimeInterval } ?? true
        guard due, secondsSinceKey() >= Self.rimeIdle, !composing() else { return }
        syncLearnedWords(timed: true)
    }

    func removeFromICloud(done: @escaping @MainActor (String?) -> Void) {
        keySyncOnQueue()
        stopRime(rimeFolder)
        rimeSyncDirSet = false
        let engine = self.engine
        queue.async {
            var failure: String?
            do {
                try engine.folder.remove()
                engine.forget()
            } catch {
                failure = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            let exists = engine.folder.exists
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let sync = ICloudSyncController.shared
                    sync.folderExists = exists
                    if failure == nil {
                        sync.lastSync = nil
                        sync.lastRimeSync = nil
                        sync.status = .off
                    }
                    done(failure)
                }
            }
        }
    }

    func questionsCleared() {
        let engine = self.engine, now = Date()
        queue.async { engine.recordQuestionsClear(at: now) }
        changed()
    }

    func questionsForgotten() {
        markForgottenNow()
        engine.forgetQuestionsSeen { error in
            guard let error = error.map({ $0 as NSError }) else { return }
            log.error(
                "iCloud sync: the mark of the recent questions' deletion wasn't written (\(error.domain, privacy: .public) \(error.code))")
            DispatchQueue.main.async { MainActor.assumeIsolated { ICloudSyncController.shared.changed() } }
        }
    }

    private func markForgottenNow() {
        let mark = engine.stateURL.deletingLastPathComponent().appendingPathComponent("questions-forgotten")
        guard FileManager.default.fileExists(atPath: engine.stateURL.path) || settings.enabled else { return }
        do {
            try SystemFileOps.createPrivateFolder(at: mark.deletingLastPathComponent())
            try Data(ICloudSync.dateText(Date()).utf8).write(to: mark, options: .atomic)
        } catch {
            log.notice("iCloud sync: the mark of the recent questions' deletion is left to the file queue (\((error as NSError).code))")
        }
    }

    func canTurnOn() -> Bool {
        driveAvailable = engine.folder.isAvailable
        return driveAvailable
    }

    var facts: Doctor.Facts.ICloudSyncFacts {
        var facts = Doctor.Facts.ICloudSyncFacts()
        let on = settings
        facts.enabled = on.enabled
        guard on.enabled else { return facts }
        facts.available = engine.folder.isAvailable
        let state = ICloudSync.State.load(from: engine.stateURL)
        facts.lastSync = state.lastSync
        if case let .failed(message) = status {
            facts.lastError = message
        } else if let questionsError {
            facts.lastError = tr("最近的问题没能同步：\(questionsError)", "Recent questions didn't sync: \(questionsError)")
        }
        facts.waiting = status == .waiting
        facts.refused = state.rejected.mapValues(\.problem)
        facts.checked = Date()
        return facts
    }

    func show(status: Status, lastSync: Date?, folderExists: Bool = true) {
        sample = true
        self.status = status
        self.lastSync = lastSync
        self.folderExists = folderExists
        driveAvailable = true
    }

    private func rewatch() {
        let config = self.config
        var folders = [engine.configURL.deletingLastPathComponent().path]
        if config.iCloudSync.enabled {
            folders.append(config.jargonURL.deletingLastPathComponent().path)
            folders.append(engine.questionsURL.deletingLastPathComponent().path)
            folders.append(engine.folder.exists ? engine.folder.url.path : engine.folder.url.deletingLastPathComponent().path)
        }
        let keys = Array(Set(folders)).sorted().map { path -> Watched in
            var info = stat()
            return Watched(path: path, inode: stat(path, &info) == 0 ? UInt64(info.st_ino) : nil)
        }
        guard keys != watched else { return }
        watchers.forEach { $0.cancel() }
        watchers = keys.compactMap { key in
            let fd = open(key.path, O_EVTONLY)
            guard fd >= 0 else { return nil }
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
            source.setEventHandler {
                MainActor.assumeIsolated {
                    ICloudSyncController.shared.changed()
                    ClaudeSessionMac.followConfig()
                }
            }
            source.setCancelHandler { close(fd) }
            source.resume()
            return source
        }
        watched = keys
    }

    static func unconfirmedNotice(_ names: [String]) -> String {
        let prefix = LiveConfig.current.commandPrefix
        let listed = names.map { prefix + $0 }.joined(separator: tr("、", ", "))
        let page = SettingsPage.commands.title
        return names.count == 1
            ? tr(
                "来自另一台 Mac 的建议命令 \(listed)：在设置 →「\(page)」里允许之前，它在这台 Mac 上什么都不运行",
                "\(listed), a suggestions command from another Mac, runs nothing on this Mac until you allow it in Settings → \(page)")
            : tr(
                "来自另一台 Mac 的建议命令 \(listed)：在设置 →「\(page)」里允许之前，它们在这台 Mac 上什么都不运行",
                "\(listed), suggestions commands from another Mac, run nothing on this Mac until you allow them in Settings → \(page)")
    }

    static func applyLive(_ report: ICloudSyncEngine.Report) {
        let config = LiveConfig.current
        NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
        if report.configKeys.contains("menuBarIcon") { MenuBarIcon.shared.apply(config.menuBarIcon) }
        if report.configKeys.contains("fuzzyPinyin") || report.configKeys.contains("chineseCharacters")
            || report.configKeys.contains("pinyinScheme")
            || report.configKeys.contains("shapeCode"), let valid = LiveConfig.currentIfValid
        {
            RimeFuzzy.apply(valid.fuzzyPinyin, characters: valid.typedChinese, scheme: valid.typedPinyin, shapeCode: valid.typedShapeCode)
        }
        if report.configKeys.contains("uiLanguage") {
            UIText.choice = config.uiLanguage
            SettingsWindow.shared.updateTitle()
        }
        if report.configKeys.contains("inputLanguages") {
            let packs = LanguagePackManager.shared
            for language in config.inputLanguages where !packs.isUsable(language) {
                if let pack = LanguagePack.for(language) { packs.download(pack) }
            }
        }
    }
}
