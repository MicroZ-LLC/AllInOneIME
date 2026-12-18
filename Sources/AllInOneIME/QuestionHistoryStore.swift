import AllInOneIMECore
import AllInOneIMEMac
import Foundation

/// The recent `@question`s (`QuestionHistory`), kept in ~/Library/Application Support/AllInOneIME/recent-questions.json
/// for every text field and across launches, and cleared from the settings. Main thread only. Read again only when the
/// file changed (by its modification date): deleted or put back by hand, it's as the file says.
///
/// "Remember recent questions" turned off in Settings forgets them on this Mac for good (`forget`; the owner's decision,
/// 2026-12-17): from the switch's call on, none of them is listed and no question is kept, until the forget is done: the
/// file deleted (off the main thread) and the switch saved off, or turned on again. A record of it on disk
/// (`forgetRecordURL`) outlives a quit, a crash or a failed delete, and the next launch finishes it
/// (`finishForgetAtLaunch`) before anything reads or syncs the questions.
enum QuestionHistoryStore {
    /// Where they're kept (the self-test uses its own).
    static var url = QuestionHistory.defaultURL {
        didSet { loaded = nil }
    }
    private static var loaded: (date: Date?, history: QuestionHistory)?
    /// Changes handed to the file's queue and not written yet (`save`): the list as changed here stands meanwhile.
    private static var pending = 0
    /// Every write handed to the file's queue and not done yet (`save`, a forget's delete): what quitting waits for
    /// (`drain`), registered with the quit's jobs as the first is handed over (`QuitCleanup.waitFor`): 1.5 s at most,
    /// within the quit's 2, longer than the other writers get (a forget's delete cut short is finished at the next
    /// launch, but the questions would stay on disk until then). Any thread.
    private static let writes: DispatchGroup = {
        QuitCleanup.waitFor { _ = drain(within: 1.5) }
        return DispatchGroup()
    }()

    static var history: QuestionHistory {
        if forgetUnderWay { return QuestionHistory() }  // none of them, whatever the file still holds
        if pending > 0, let loaded { return loaded.history }
        let date = modificationDate()
        if let loaded, loaded.date == date { return loaded.history }
        let history = date == nil ? QuestionHistory() : QuestionHistory.load(from: url)
        loaded = (date, history)
        return history
    }

    /// `entry` was answered just now. Not kept while a forget is under way: it was asked before the switch went off (the
    /// session's check of "Remember" reads the config file, which may not be saved yet), or the delete isn't done.
    static func record(_ entry: QuestionHistory.Entry) {
        guard !forgetUnderWay else { return log.notice("recent questions: an answer that came while they're being forgotten isn't kept") }
        save { $0.record(entry) }
    }

    /// Forgets them all: the file goes.
    static func clear() {
        save { $0 = QuestionHistory() }
    }

    /// Everything handed to the file's queue by now (a question recorded, a clear, a forget's delete) done, `seconds` at
    /// most: whether it all was. What quitting waits for (`writes`), never on the main thread.
    @discardableResult
    static func drain(within seconds: TimeInterval) -> Bool {
        writes.wait(timeout: .now() + seconds) == .success
    }

    /// `change` made at once to the list shown, and to the file as it is then off the main thread, under the lock the iCloud
    /// sync's merge takes too (`QuestionHistory.updateLater`): a merge going on meanwhile never writes over the question,
    /// nor this over the merge, and typing never waits for it. Once all are written, the file is read again (with what a
    /// merge brought).
    private static func save(_ change: @escaping @Sendable (inout QuestionHistory) -> Void) {
        var shown = history
        change(&shown)
        loaded = (modificationDate(), shown)
        pending += 1
        writes.enter()
        QuestionHistory.updateLater(at: url, change) { outcome in
            DispatchQueue.main.async {
                pending -= 1
                if pending == 0 { loaded = nil }
            }
            switch outcome {
            case let .success((_, aside?)):
                log.error("recent questions: the file couldn't be read; set aside as \(aside, privacy: .public)")
            case .success:
                break  // written
            case let .failure(error):
                log.error("recent questions: could not save them: \(String(describing: error), privacy: .public)")
            }
            writes.leave()
        }
    }

    /// By `lstat` (a microsecond; the file manager's attributes take some forty): the history is asked for with each key.
    private static func modificationDate() -> Date? { FileDate.own(url.path) }

    // MARK: - Forgetting them ("Remember recent questions" turned off)

    /// A forget not done yet: its number (an earlier one's outcome is its own), whether its delete is done or failed, and
    /// whether the switch is settled: saved off, or turned on again since.
    private struct Forget {
        let number: Int
        var deleted = false
        var failed = false
        var switchSettled = false
    }
    private static var underWay: Forget?
    private static var forgets = 0
    /// Whether a forget left under way by an earlier launch was looked for (`finishForgetAtLaunch`).
    private static var launchChecked = false

    /// Told on the main thread when a forget began, its delete was done or failed, or it is done: Settings' row under
    /// the switch (`SettingsModel.refreshRecentQuestions`).
    static var forgetChanged: () -> Void = {}

    /// A forget isn't done (see the type): none of the questions is listed, nor a question kept, meanwhile.
    static var forgetUnderWay: Bool {
        if !launchChecked, Thread.isMainThread { MainActor.assumeIsolated { finishForgetAtLaunch() } }
        return underWay != nil
    }

    /// The forget's delete isn't done: still to come, or failed (until a later try is done).
    static var deleting: Bool { forgetUnderWay && underWay?.deleted == false }

    /// It failed: tried again at the next launch, or as soon as the switch is turned on again.
    static var deleteFailed: Bool { deleting && underWay?.failed == true }

    /// The record of a forget under way (its date, no question), beside the config file rather than in the questions'
    /// folder: a delete that failed because that folder can't be written is recorded all the same.
    static var forgetRecordURL: URL {
        Config.defaultURL.deletingLastPathComponent().appendingPathComponent("recent-questions-forgetting")
    }

    /// "Remember recent questions" turned off in Settings (`SettingsModel.forgetQuestions`): forgotten from now on. In
    /// order: the record written (`writeRecord`, before this returns), the iCloud sync told before the delete
    /// (`ICloudSyncController.questionsForgotten`: no run of it commits the questions from now on, and its mark goes on
    /// the file's queue ahead of the delete), the fields composing told, the file's delete queued. The window's save of
    /// the switch follows (`switchSavedOff`). Nothing waits for the file's queue.
    @MainActor
    static func forget() {
        launchChecked = true  // the record written now is this forget's, not one an earlier launch left
        writeRecord()
        ICloudSyncController.shared.questionsForgotten()
        begin(savingSwitch: false)
    }

    /// At launch (`runServer`, before the sync starts and the first text field), or before that the first time anything
    /// asks for the questions (`forgetUnderWay`) or a sync runs (`ICloudSyncController.run`), once: a forget an earlier
    /// launch left under way (its record: a quit or a crash midway, a delete that failed) is done now as the switch's is,
    /// the sync told first, then the switch saved off and the file deleted, both off the main thread. Its record goes once
    /// both are done; otherwise the next launch tries again.
    @MainActor
    static func finishForgetAtLaunch() {
        guard !launchChecked else { return }
        launchChecked = true
        guard FileDate.own(forgetRecordURL.path) != nil else { return }  // one lstat, once
        log.notice("recent questions: a forget left under way is finished now")
        ICloudSyncController.shared.questionsForgotten()
        begin(savingSwitch: true)
    }

    /// The switch saved off in the config file (`SettingsModel.save`): a forget under way may be done.
    static func switchSavedOff() {
        guard underWay != nil else { return }
        underWay?.switchSettled = true
        finishIfDone()
        forgetChanged()
    }

    /// The switch turned on again in Settings while a forget isn't done: its save off isn't waited for any more; its delete
    /// still is (what it forgets stays forgotten), tried again now if it failed.
    static func rememberTurnedOn() {
        guard let current = underWay else { return }
        underWay?.switchSettled = true
        if current.failed { delete(current.number, savingSwitch: false) }
        finishIfDone()
        forgetChanged()
    }

    @MainActor
    private static func begin(savingSwitch: Bool) {
        forgets += 1
        underWay = Forget(number: forgets)
        loaded = nil
        tellFields()
        delete(forgets, savingSwitch: savingSwitch)
        forgetChanged()
    }

    /// The fields composing now list no question from before and keep none of what they ask: the composer's own copy of
    /// the questions and the switch (`Composer.questionHistory`, `remembersQuestions`, taken as its composition began; the
    /// session gives the next one both anew) in the field being typed in, and in the one a draft is kept for
    /// (`DraftKeeper`). A field left otherwise ended its composition. What was typed and not sent stays as it is.
    @MainActor
    private static func tellFields() {
        for field in [AllInOneIMEInputController.activeController, DraftKeeper.shared.owner].compactMap({ $0 }) {
            field.composer.questionHistory = QuestionHistory()
            field.composer.remembersQuestions = false
        }
    }

    /// The file deleted on its queue (`QuestionHistory.updateLater`, under the lock a sync's merge takes); with
    /// `savingSwitch`, the switch saved off in the config file first (`saveSwitchOff`), off the main thread too, so the file
    /// is never gone with the switch still on there. The outcome told on the main thread (`deleted`).
    private static func delete(_ number: Int, savingSwitch: Bool) {
        let url = url, configURL = Config.defaultURL
        writes.enter()
        let clear: @Sendable (Bool) -> Void = { saved in
            QuestionHistory.updateLater(at: url, { $0 = QuestionHistory() }) { outcome in
                let failure: String?
                switch outcome {
                case .success: failure = nil
                case let .failure(error): failure = kind(of: error)
                }
                DispatchQueue.main.async { deleted(number, failure: failure, switchSaved: saved) }
                writes.leave()
            }
        }
        guard savingSwitch else { return clear(false) }
        DispatchQueue.global(qos: .utility).async { clear(saveSwitchOff(at: configURL)) }
    }

    private static func deleted(_ number: Int, failure: String?, switchSaved: Bool) {
        guard var current = underWay, current.number == number else { return }  // a later forget's outcome is its own
        if let failure {
            log.error("recent questions: they couldn't be deleted (\(failure, privacy: .public)); shown and kept by nothing until a later try")
            current.failed = true
        } else {
            (current.deleted, current.failed) = (true, false)
        }
        if switchSaved { current.switchSettled = true }
        underWay = current
        finishIfDone()
        forgetChanged()
    }

    /// The forget done, its delete and its switch: its record goes, and the file is as it says again.
    private static func finishIfDone() {
        guard let current = underWay, current.deleted, current.switchSettled else { return }
        underWay = nil
        loaded = nil
        // A record left (it couldn't be removed) has the next launch finish it again: nothing more to delete.
        let failure = unlink(forgetRecordURL.path) == 0 ? 0 : errno
        if failure != 0, failure != ENOENT { log.error("recent questions: the record of their forget couldn't be removed (errno \(failure))") }
    }

    /// The record of a forget written at once, on the main thread: the switch's call returns only once it is in the file
    /// system, so a crash at any moment after it is finished at the next launch (the file's queue, where everything else
    /// of the forget goes, may be held by a write until then). A few bytes, not synced to the disk, as the window's save
    /// of the switch right after is written (`SettingsStore.save`, on the main thread too); a date, nothing of the
    /// questions. One that can't be written is logged; the forget goes on in this process.
    private static func writeRecord() {
        let record = forgetRecordURL
        do {
            try SystemFileOps.createPrivateFolder(at: record.deletingLastPathComponent())
            try Data(ICloudSync.dateText(Date()).utf8).write(to: record, options: .atomic)
        } catch {
            log.error("recent questions: the record of their forget couldn't be written (\(kind(of: error), privacy: .public))")
        }
    }

    /// "Remember recent questions" saved off in the config file at `url` (`Config.change`: that key alone, the others as
    /// they are), the input method and Settings told when it changed: whether it is off there now. Off the main thread.
    private static func saveSwitchOff(at url: URL) -> Bool {
        do {
            var wasOn = false
            try Config.change(at: url) { config in
                wasOn = config.rememberQuestions
                config.rememberQuestions = false
            }
            if wasOn { DispatchQueue.main.async { NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil) } }
            return true
        } catch {
            log.error("recent questions: \"Remember\" couldn't be saved off (\(kind(of: error), privacy: .public))")
            return false
        }
    }

    /// An error as its domain and code: never its text, which may name a file or quote one.
    private static func kind(of error: Error) -> String {
        let error = error as NSError
        return "\(error.domain) \(error.code)"
    }
}
