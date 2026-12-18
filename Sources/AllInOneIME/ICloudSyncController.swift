import AllInOneIMECore
import AllInOneIMEMac
import AllInOneIMERime
import AppKit
import CoreGraphics

/// Sync through iCloud in the running input method (`ICloudSyncEngine`, `ICloudSync`): it runs when the input method
/// starts, about 5 s after the config (or the jargon list, the recent questions) changes on this Mac, when iCloud changes
/// the shared folder (watched, and looked at every 5 minutes besides), and on Sync Now. The learned words are Rime's
/// user-dictionary sync (`RimeService.syncUserData`): when the input method starts, every 30 minutes, and on Sync Now; as
/// it drops the sessions for a moment, the timed ones wait until no key has been pressed for half a minute and nothing is
/// being composed.
///
/// Runs go on a serial queue of their own, never the main thread (a folder event or a poll never holds up typing); only
/// writing the config file hops to the main thread, as Settings writes it there. What comes in is written the way
/// Settings → Assistant writes it, so the input method and Settings read it again (`allInOneIMEConfigChanged`); what needs more than
/// reading (the menu bar icon, fuzzy pinyin, the interface language, a language pack) is applied here. The published state
/// is the main thread's.
@MainActor
final class ICloudSyncController: ObservableObject {
    static let shared = OffMainPublishLog.watched(ICloudSyncController())

    enum Status: Equatable {
        case off
        /// iCloud Drive isn't there.
        case unavailable
        case syncing
        case synced(Date)
        case waiting
        case failed(String)
    }

    @Published private(set) var status: Status = .off
    @Published private(set) var lastSync: Date?
    /// iCloud Drive is there and can be written (as of the last look).
    @Published private(set) var driveAvailable = true
    /// The AllInOneIME folder is in iCloud Drive ("Remove from iCloud…" is offered).
    @Published private(set) var folderExists = false
    /// Values from iCloud not applied here, by key.
    @Published private(set) var refused: [String: ICloudSync.Problem] = [:]
    /// Why the last run couldn't sync the recent questions (their file here isn't a questions file and couldn't be set
    /// aside: the core's `Report.questionsError`), the rest synced; nil when they synced or wait for nothing of theirs.
    @Published private(set) var questionsError: String?
    /// A run is going on (on the sync queue).
    @Published private(set) var running = false

    /// What the runs use: iCloud Drive and the user's files; the self-test gives temporary ones.
    var engine = ICloudSyncEngine(folder: .iCloudDrive(), environment: liveEnvironment, machineID: MachineIdentity.syncID)
    /// Rime's sync with `sync_dir` set to `folder` (the self-test's Rime runs in a folder of its own); false when Rime
    /// couldn't start it now.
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
    /// Rime's `sync_dir` taken out again (sync or learned words turned off), only when it is `folder`, the one set here.
    var stopRime: @MainActor (URL) -> Void = { folder in
        guard let user = RimeService.shared.userDataDir else { return }
        _ = try? RimeSync.removeSyncDir(ifItIs: folder, userDataDir: user)
    }
    /// This Mac's record was copied from another Mac (Migration Assistant): Rime makes a new installation id too.
    var resetRimeInstallation: @MainActor () -> Void = {
        guard let user = RimeService.shared.userDataDir else { return }
        if (try? RimeSync.resetInstallationID(userDataDir: user)) == true {
            log.notice("iCloud sync: copied from another Mac; Rime gets an installation id of its own")
        }
    }
    /// Seconds since a key was last pressed anywhere (the timed Rime syncs wait for a pause in typing).
    var secondsSinceKey: () -> TimeInterval = { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) }
    /// Something is being composed in a text field (the timed Rime syncs wait for it to end).
    var composing: @MainActor () -> Bool = { AllInOneIMEInputController.activeController?.composer.isComposing ?? false }
    /// The things a run changed that need more than reading the config again (the self-test records them).
    var applyChanges: @MainActor (ICloudSyncEngine.Report) -> Void = { ICloudSyncController.applyLive($0) }
    /// The keychain's stores when this build is entitled to iCloud Keychain's items (`KeySync.system`, the one
    /// `Platform.mac` installed), else nil: keys aren't synced. The self-test gives in-memory ones, or none.
    var keys: KeySync.Stores? = KeySync.system

    let queue = DispatchQueue(label: "AllInOneIME.iCloudSync", qos: .utility)
    private var started = false
    private var pending: DispatchWorkItem?
    /// Another run was asked for while one was going on.
    private var again = false
    private var watchers: [DispatchSourceFileSystemObject] = []
    /// A folder watched, by its path and file number: one deleted and made again is watched anew.
    private struct Watched: Hashable {
        var path: String
        var inode: UInt64?
    }
    private var watched: [Watched] = []
    private var poll: Timer?
    private var rimeTimer: Timer?
    private var lastRimeSync: Date?
    private var rimeWanted = false
    /// Whether Rime's `sync_dir` may be ours (nil: not known yet, at start): taken out once sync or the learned words go off.
    private var rimeSyncDirSet: Bool?
    /// The learned words' folder is being looked at on the sync queue (`syncLearnedWords`).
    private var lookingForLearnedWords = false
    /// Shown, not live: the settings images (`show`).
    private var sample = false

    /// This Mac's sync record was copied from another Mac: Rime's installation id is made anew before its next sync.
    static let rimeResetKey = "iCloudSyncResetRimeInstallation"
    static let debounce: TimeInterval = 5
    static let pollInterval: TimeInterval = 5 * 60
    static let rimeInterval: TimeInterval = 30 * 60
    static let rimeIdle: TimeInterval = 30

    /// The checks' view of this Mac: where each provider's key comes from (the keychain item's attributes, never the
    /// key; one from the login shell counts only for a base URL it goes to, as in Settings), the AWS profiles, the
    /// providers offered.
    nonisolated static var liveEnvironment: ICloudSync.Environment {
        ICloudSync.Environment(keySource: { APIKeys.source($0) }, savedHost: { APIKeys.savedHost($0) },
                               awsProfiles: { AWSSharedConfig.profileNames() },
                               offeredProviders: Provider.offered, interfaceLanguages: InterfaceLanguage.shipped())
    }

    /// The config file as it is now (`LiveConfig`: parsed again only once the file changed, as every key reads it), the
    /// defaults while it doesn't parse; the self-test's own file, which isn't the input method's, read anew each time.
    private var config: Config {
        engine.configURL == Config.defaultURL ? LiveConfig.current : LiveConfig.read(engine.configURL)?.config ?? .default
    }

    /// The setting as the config file has it now (`config`).
    private var settings: ICloudSyncSettings { config.iCloudSync }

    /// Rime's sync folder in the shared one.
    private var rimeFolder: URL { engine.folder.url.appendingPathComponent(ICloudSync.rimeFolder) }

    /// When the input method starts: the keys where key sync wants them, on the sync queue (while it's on, the silent
    /// pass: the login keychain's keys moved into iCloud Keychain, as turning it on does), watches, timers and a first run
    /// a moment later (Rime's once it's ready).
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

    /// A file it watches changed (or Settings saved): a run in about 5 s, later changes pushing it back. Key sync turned
    /// off in the config (by hand, through the Assistant) takes effect now, as by Settings' switch (`keySyncAtOnce`).
    func changed() {
        keySyncAtOnce()
        schedule(after: Self.debounce)
    }

    /// Sync Now (and the switches in Settings): at once, the learned words too.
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

    /// One run on the sync queue (one more after it when asked for meanwhile), and what it changed applied.
    func run() {
        pending?.cancel()
        pending = nil
        guard !sample else { return }
        // A forget of the recent questions an earlier launch left under way: begun before any run reads them.
        QuestionHistoryStore.finishForgetAtLaunch()
        // Key sync turned off takes effect now, also while a run goes on (this one then waits for it to end).
        keySyncAtOnce()
        guard !running else {
            again = true
            return
        }
        running = true
        var engine = self.engine
        // The config file is written on the sync queue, under the lock Settings and its Assistant write it under (a key
        // Settings changed since the run read the file is left as Settings wrote it); they and the input method are told
        // on the main thread.
        engine.writeConfig = { (config: Config, old: Config, keys: Set<String>, url: URL) throws -> Set<String> in
            let written = try ICloudSync.writeConfig(config, readAs: old, keys: keys, at: url)
            if !written.isEmpty { DispatchQueue.main.async { NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil) } }
            return written
        }
        // The keys where key sync wants them first, on the sync queue too: the keychain and the config file wait there.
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

    private func finish(_ report: ICloudSyncEngine.Report, state: ICloudSync.State, settings on: ICloudSyncSettings,
                        available: Bool, exists: Bool) {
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
        // Rime's installation id is made anew before its next sync (Rime may not be running now).
        if report.newMachine { UserDefaults.standard.set(true, forKey: Self.rimeResetKey) }
        for (key, problem) in report.rejected.sorted(by: { $0.key < $1.key }) {
            log.notice("iCloud sync: \(key, privacy: .public) from iCloud not applied: \(problem.rawValue, privacy: .public)")
        }
        if !report.replacedCommands.isEmpty {
            log.notice("iCloud sync: custom commands merged; iCloud's of the same name kept over this Mac's: \(report.replacedCommands.joined(separator: ", "), privacy: .public)")
        }
        // Suggestions commands from another Mac that run nothing here until allowed (decision 26): said once, as they come.
        if !report.unconfirmedCommands.isEmpty {
            log.notice("iCloud sync: \(report.unconfirmedCommands.count) suggestions command(s) from another Mac to allow in Settings")
            let text = Self.unconfirmedNotice(report.unconfirmedCommands)
            if let field = AllInOneIMEInputController.activeController {
                field.showNotice(text, client: nil, long: true)
            } else {
                AllInOneIMEInputController.showLooseNotice(text, long: true)
            }
        }
        // A join changing what is hidden from the AI is said in the log.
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
        if let error = report.questionsError { log.error("iCloud sync: recent questions not set aside, tried again next time: \(error, privacy: .private)") }
        if !report.applied.isEmpty || !report.uploaded.isEmpty {
            log.notice("iCloud sync: \(report.applied.count) in, \(report.uploaded.count) out")
        }
        if !report.configKeys.isEmpty || report.jargonChanged || report.questionsChanged { applyChanges(report) }
        rewatch()
        // Turned on just now: the learned words too, without waiting for the timer.
        if on.enabled, on.learnedWords, lastRimeSync == nil { rimeWanted = true }
        if again {
            again = false
            run()
        }
    }

    // API keys and passwords through iCloud Keychain (`applyKeySync`, its marker): ICloudSyncController+Keys.swift.

    /// The learned words: Rime's sync into the shared folder's `rime/`, once the other Macs' snapshots are all on this
    /// one. The folder is looked at, made and its files asked for on the sync queue (iCloud Drive may be slow to answer);
    /// Rime's sync, which drops every Chinese session until it ends and would wait there for each file still in iCloud,
    /// starts back on the main thread only when none had to be asked for, and only if it is still wanted then
    /// (`stillWanted`) and nothing is being composed. Else the learned words stay wanted, and the timer tries again a
    /// minute later (`rimeIfDue`). `timed`: the timer's, which waits for a pause in typing.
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
                    // A word being composed (Rime's sync drops every Chinese session), or for the timer typing again:
                    // the timer tries again.
                    guard asked == 0, !self.composing(), !timed || self.secondsSinceKey() >= Self.rimeIdle else {
                        self.rimeWanted = true
                        if asked > 0 { log.notice("iCloud sync: learned words wait for \(asked, privacy: .public) file(s) to come from iCloud") }
                        return
                    }
                    self.syncRimeNow()
                }
            }
        }
    }

    /// Whether the learned words of the folder at `folder` are still to be synced, now that iCloud has answered
    /// (`syncLearnedWords`): not where sync or the learned words were turned off meanwhile (Remove from iCloud… turns sync
    /// off first), as the config file has it now, nor where the folder is another. A change to the config still being
    /// read off the main thread: not now, the timer tries again (`rimeWanted`).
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

    /// Rime's sync of the learned words, every file of the other Macs' here (`syncLearnedWords`).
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

    /// Every minute: the learned words when they're due (at start, then every 30 minutes), nothing typed for a while and
    /// nothing being composed.
    private func rimeIfDue() {
        let on = settings
        guard on.enabled, on.learnedWords else { return }
        let due = rimeWanted || lastRimeSync.map { Date().timeIntervalSince($0) >= Self.rimeInterval } ?? true
        guard due, secondsSinceKey() >= Self.rimeIdle, !composing() else { return }
        syncLearnedWords(timed: true)
    }

    /// "Remove from iCloud…" (confirmed in Settings, which turns sync off first): API keys and passwords off at once with it
    /// (`keySyncOnQueue`), the folder to the Trash, Rime's sync folder taken out, and this Mac's record forgotten (turned
    /// on again, it joins as a new Mac). `done` gets nil, or the error.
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

    /// "Clear" of the recent questions in Settings: every Mac drops the questions asked before now.
    func questionsCleared() {
        let engine = self.engine, now = Date()
        queue.async { engine.recordQuestionsClear(at: now) }
        changed()
    }

    /// The recent questions about to be deleted because "Remember recent questions" was turned off
    /// (`QuestionHistoryStore.forget`, before it queues their delete): no Clear for the other Macs. From now on no run of
    /// this process commits them until the switch-off is complete (`forgetQuestionsSeen(marked:)` begins it before it
    /// returns), and its mark is written on the questions' file queue, ahead of the delete; nothing waits for it here. A
    /// mark that couldn't be written is logged and a run asked for: while the switch-off holds, a run records nothing
    /// seen, so no run after a relaunch takes the deletion for a Clear either (calling this again would begin another).
    func questionsForgotten() {
        markForgottenNow()
        engine.forgetQuestionsSeen { error in
            guard let error = error.map({ $0 as NSError }) else { return }
            log.error("iCloud sync: the mark of the recent questions' deletion wasn't written (\(error.domain, privacy: .public) \(error.code))")
            DispatchQueue.main.async { MainActor.assumeIsolated { ICloudSyncController.shared.changed() } }
        }
    }

    /// The engine's mark (its `forgottenURL`, "questions-forgotten" beside the record: the core's name) written here
    /// too, before the switch's call returns, where the engine writes one (a record already, or sync on): the engine's own
    /// write waits on the questions' file queue, which a write under way may hold until a quit or a crash. A few bytes, a
    /// date, as the forget's own record (`QuestionHistoryStore.writeRecord`); one that can't be written is the engine's.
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

    /// Turning it on in Settings: only with iCloud Drive there.
    func canTurnOn() -> Bool {
        driveAvailable = engine.folder.isAvailable
        return driveAvailable
    }

    /// For Settings → Assistant's checks (`DoctorSession`).
    var facts: Doctor.Facts.ICloudSyncFacts {
        var facts = Doctor.Facts.ICloudSyncFacts()
        let on = settings
        facts.enabled = on.enabled
        guard on.enabled else { return facts }
        facts.available = engine.folder.isAvailable
        let state = ICloudSync.State.load(from: engine.stateURL)
        facts.lastSync = state.lastSync
        // A run that synced the rest while the recent questions wait for their file to be set aside: that error.
        if case let .failed(message) = status { facts.lastError = message } else if let questionsError {
            facts.lastError = tr("最近的问题没能同步：\(questionsError)", "Recent questions didn't sync: \(questionsError)")
        }
        facts.waiting = status == .waiting
        facts.refused = state.rejected.mapValues(\.problem)
        facts.checked = Date()
        return facts
    }

    /// The settings images: a status of its own, nothing read or synced.
    func show(status: Status, lastSync: Date?, folderExists: Bool = true) {
        sample = true
        self.status = status
        self.lastSync = lastSync
        self.folderExists = folderExists
        driveAvailable = true
    }

    // MARK: Watching

    /// The folders whose changes start a run: the config's, the jargon list's and the recent questions' on this Mac, and
    /// the shared one while sync is on (iCloud Drive itself while that isn't there yet, to see it come). A folder deleted
    /// and made again (another file number) is watched anew.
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
                    // The config file saved (Settings, an editor): the questions' sessions follow it at once.
                    ClaudeSessionMac.followConfig()
                }
            }
            source.setCancelHandler { close(fd) }
            source.resume()
            return source
        }
        watched = keys
    }

    /// The notice of suggestions commands that came from another Mac (`names`): they run nothing on this Mac until allowed
    /// in Settings → Custom Commands.
    static func unconfirmedNotice(_ names: [String]) -> String {
        let trigger = LiveConfig.current.commandTrigger
        let listed = names.map { trigger + $0 }.joined(separator: tr("、", ", "))
        let page = SettingsPage.commands.title
        return names.count == 1
            ? tr("来自另一台 Mac 的建议命令 \(listed)：在设置 →「\(page)」里允许之前，它在这台 Mac 上什么都不运行",
                 "\(listed), a suggestions command from another Mac, runs nothing on this Mac until you allow it in Settings → \(page)")
            : tr("来自另一台 Mac 的建议命令 \(listed)：在设置 →「\(page)」里允许之前，它们在这台 Mac 上什么都不运行",
                 "\(listed), suggestions commands from another Mac, run nothing on this Mac until you allow them in Settings → \(page)")
    }

    // MARK: Applying

    /// What reading the config again doesn't do by itself: Settings and the input method told, the menu bar icon,
    /// fuzzy pinyin, the characters, the way of typing pinyin and the shape codes (Rime deployed again), the interface language, a language pack for an input language
    /// added.
    static func applyLive(_ report: ICloudSyncEngine.Report) {
        let config = LiveConfig.current
        NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
        if report.configKeys.contains("menuBarIcon") { MenuBarIcon.shared.apply(config.menuBarIcon) }
        if report.configKeys.contains("fuzzyPinyin") || report.configKeys.contains("chineseCharacters") || report.configKeys.contains("pinyinScheme")
            || report.configKeys.contains("shapeCode"), let valid = LiveConfig.currentIfValid {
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
