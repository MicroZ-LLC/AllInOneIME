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
/// (`finishForgetAtLaunch`) before anything reads or syncs the questions. Turned on again before it is done, it stays on,
/// also at the next launch (`rememberTurnedOn`): what the forget forgets (dated before it) stays forgotten, and the
/// questions asked from then on are kept and listed.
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
        guard forgetUnderWay else { return stored }
        // None of them, whatever the file still holds; Remember turned on again since: those asked from the forget's
        // date on (the file keeps whole seconds: one asked in its second may not be listed, never one from before).
        guard let current = underWay, current.onAgain, let since = current.since else { return QuestionHistory() }
        return QuestionHistory(entries: stored.entries.filter { $0.date >= since })
    }

    /// The questions as the file has them, or as changed here while that isn't written yet.
    private static var stored: QuestionHistory {
        if pending > 0, let loaded { return loaded.history }
        let date = modificationDate()
        if let loaded, loaded.date == date { return loaded.history }
        let history = date == nil ? QuestionHistory() : QuestionHistory.load(from: url)
        loaded = (date, history)
        return history
    }

    /// `entry` was answered just now. Not kept while a forget is under way: it was asked before the switch went off (the
    /// session's check of "Remember" reads the config file, which may not be saved yet), or the delete isn't done. Once
    /// Remember is turned on again (`rememberTurnedOn`), it is kept: dated after the forget, it isn't one it forgets.
    static func record(_ entry: QuestionHistory.Entry) {
        guard !forgetUnderWay || underWay?.onAgain == true else {
            return log.notice("recent questions: an answer that came while they're being forgotten isn't kept")
        }
        save { $0.record(entry) }
    }

    /// Forgets them all: the file goes, on the file's queue behind the writes handed to it before
    /// (`QuestionHistory.clearLater`, which doesn't read it: one that can't be read goes too).
    static func clear() {
        let url = url
        queue(QuestionHistory()) { done in QuestionHistory.clearLater(at: url) { done($0.map { nil }) } }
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
        let url = url
        queue(shown) { done in QuestionHistory.updateLater(at: url, change) { done($0.map(\.setAside)) } }
    }

    /// `shown` listed at once while `write` (handed to the file's queue) isn't done; `write` calls its argument with its
    /// outcome (the name a file that couldn't be read was set aside as), on that queue.
    private static func queue(_ shown: QuestionHistory,
                              _ write: (@escaping @Sendable (Result<String?, Error>) -> Void) -> Void) {
        loaded = (modificationDate(), shown)
        pending += 1
        writes.enter()
        write { outcome in
            DispatchQueue.main.async {
                pending -= 1
                if pending == 0 { loaded = nil }
            }
            switch outcome {
            case let .success(aside?):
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

    /// A forget not done yet: its number (an earlier one's outcome is its own); its record's date, before which what it
    /// forgets is dated (a launch's isn't known until its record is read, a moment later); whether Remember was turned
    /// on again since; whether its delete is done or failed; and whether the switch is settled: saved off, or turned on
    /// again since.
    private struct Forget {
        let number: Int
        var since: Date?
        var onAgain = false
        var deleted = false
        var failed = false
        var switchSettled = false
    }
    private static var underWay: Forget?
    private static var forgets = 0
    /// Whether a forget left under way by an earlier launch was looked for (`finishForgetAtLaunch`).
    private static var launchChecked = false
    /// The date of a record a forget done in this process left (it couldn't be removed) that doesn't say Remember was
    /// turned on again: the next launch would save the switch off again, so turning it on removes it, or rewrites it so.
    private static var leftRecord: Date?

    /// Told on the main thread when a forget began, its delete was done or failed, or it is done: Settings' row under
    /// the switch (`SettingsModel.refreshRecentQuestions`).
    static var forgetChanged: () -> Void = {}

    /// A forget isn't done (see the type): none of the questions is listed, nor a question kept, meanwhile (until Remember
    /// is turned on again: those asked from then on).
    static var forgetUnderWay: Bool {
        if !launchChecked, Thread.isMainThread { MainActor.assumeIsolated { finishForgetAtLaunch() } }
        return underWay != nil
    }

    /// The forget's delete isn't done: still to come, or failed (until a later try is done).
    static var deleting: Bool { forgetUnderWay && underWay?.deleted == false }

    /// It failed: tried again at the next launch, or as soon as the switch is turned on again.
    static var deleteFailed: Bool { deleting && underWay?.failed == true }

    /// The record of a forget under way (its date, and whether Remember was turned on again since: `writeRecord`; no
    /// question), beside the config file rather than in the questions' folder: a delete that failed because that folder
    /// can't be written is recorded all the same.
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
        let since = Date()
        writeRecord(since, onAgain: false)
        ICloudSyncController.shared.questionsForgotten()
        begin(since: since)
    }

    /// At launch (`runServer`, before the sync starts and the first text field), or before that the first time anything
    /// asks for the questions (`forgetUnderWay`) or a sync runs (`ICloudSyncController.run`), once: a forget an earlier
    /// launch left under way (its record: a quit or a crash midway, a delete that failed) is done now as the switch's is,
    /// the sync told first; then, off the main thread, its record read: the switch saved off and the file deleted, or,
    /// Remember turned on again since (the record says so), only the questions dated before the record's date deleted and
    /// the switch left as it is (`finishLeft`). Its record goes once that is done; otherwise the next launch tries again.
    @MainActor
    static func finishForgetAtLaunch() {
        guard !launchChecked else { return }
        launchChecked = true
        guard FileDate.own(forgetRecordURL.path) != nil else { return }  // one lstat, once
        log.notice("recent questions: a forget left under way is finished now")
        ICloudSyncController.shared.questionsForgotten()
        begin(since: nil)
    }

    /// The switch saved off in the config file (`SettingsModel.save`): a forget under way may be done.
    static func switchSavedOff() {
        guard underWay != nil else { return }
        underWay?.switchSettled = true
        finishIfDone()
        forgetChanged()
    }

    /// The switch turned on again in Settings (before the window saves it) while a forget isn't done: its record rewritten
    /// at once to say so, its date kept (`writeRecord`), so a launch finishing it leaves Remember on and the questions
    /// asked from now on. Its save off isn't waited for any more; its delete still is (what it forgets stays forgotten),
    /// tried again now if it failed, for those dated before the record's date. Meanwhile those asked from now on are kept
    /// and listed (`record`, `history`), none from before. No forget under way: a record one left (`leftRecord`) removed,
    /// or rewritten so.
    static func rememberTurnedOn() {
        guard var current = underWay else {
            if let left = leftRecord, !removeRecord() { writeRecord(left, onAgain: true) }
            leftRecord = nil
            return
        }
        // A launch's forget whose record isn't read yet (a moment after the launch): from now.
        let since = current.since ?? Date()
        (current.since, current.onAgain, current.switchSettled) = (since, true, true)
        underWay = current
        writeRecord(since, onAgain: true)
        if current.failed { delete(current.number, keepingFrom: since) }
        finishIfDone()
        forgetChanged()
    }

    /// A forget begun: the switch's (`since`: its record's date) or a launch's (nil: its record is read off the main
    /// thread, `finishLeft`).
    @MainActor
    private static func begin(since: Date?) {
        forgets += 1
        underWay = Forget(number: forgets, since: since)
        leftRecord = nil  // written over by this one's
        loaded = nil
        tellFields()
        if since == nil { finishLeft(forgets) } else { delete(forgets, keepingFrom: nil) }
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

    /// The questions deleted (`clear`), those dated from `since` on kept; the outcome told on the main thread.
    private static func delete(_ number: Int, keepingFrom since: Date?) {
        writes.enter()
        clear(at: url, keepingFrom: since) { failure in
            DispatchQueue.main.async { deleted(number, failure: failure) }
        }
    }

    /// A launch's forget, off the main thread: its record read (`readRecord`). Remember turned on again since (it says
    /// so): the questions dated before its date deleted, the switch left as it is. Otherwise the switch saved off in the
    /// config file first (`saveSwitchOff`), so the file is never gone with the switch still on there, then all of them
    /// deleted. The outcome told on the main thread, with the record as read.
    private static func finishLeft(_ number: Int) {
        let url = url, record = forgetRecordURL, configURL = Config.defaultURL
        writes.enter()
        DispatchQueue.global(qos: .utility).async {
            let found = readRecord(at: record)
            let settled = found.onAgain ? true : saveSwitchOff(at: configURL)
            clear(at: url, keepingFrom: found.onAgain ? found.since : nil) { failure in
                DispatchQueue.main.async { deleted(number, failure: failure, launch: (found, settled)) }
            }
        }
    }

    /// The questions in the file at `url` deleted on its queue, under the lock a sync's merge takes: all of them, by the
    /// core's `QuestionHistory.clearLater`, which doesn't read the file (one that can't be read goes too). With `since`
    /// (Remember on again), the file is read first (`QuestionHistory.updateLater`) for those dated from then on, written
    /// back at once after the delete, on that queue: two writes, as the sync's switch-off ends with Remember on again: the
    /// file without a question, then with one (the core's `QuestionsSwitchOff`), so it syncs them again. A file that
    /// can't be read has none to keep: it is deleted there and then, as `clearLater` does, before anything queued after
    /// it. `told` gets the delete's failure, on that queue; `writes` was entered by the caller. Any thread.
    private static func clear(at url: URL, keepingFrom since: Date?, told: @escaping @Sendable (String?) -> Void) {
        let finish: @Sendable (Result<Void, Error>, [QuestionHistory.Entry]) -> Void = { outcome, kept in
            var failure: String?
            if case let .failure(error) = outcome { failure = kind(of: error) }
            if failure == nil, !kept.isEmpty {
                do { try QuestionHistory(entries: kept).write(to: url) } catch {
                    log.error("recent questions: those asked with Remember on again couldn't be written back (\(kind(of: error), privacy: .public))")
                }
            }
            told(failure)
            writes.leave()
        }
        guard let since else { return QuestionHistory.clearLater(at: url) { finish($0, []) } }
        let asked = Locked<[QuestionHistory.Entry]>(initialState: [])
        QuestionHistory.updateLater(at: url, { history in
            asked.withLock { $0 = history.entries.filter { $0.date >= since } }
            history = QuestionHistory()
        }) { outcome in
            switch outcome {
            case .success: finish(.success(()), asked.withLock { $0 })
            case .failure: finish(Result { _ = try QuestionHistory().write(to: url) }, [])
            }
        }
    }

    /// A delete's outcome; a launch's with its record as read and whether the switch is settled (saved off, or left on
    /// as the record says).
    private static func deleted(_ number: Int, failure: String?, launch: (found: Record, settled: Bool)? = nil) {
        guard var current = underWay, current.number == number else { return }  // a later forget's outcome is its own
        if let launch {
            if current.since == nil { current.since = launch.found.since }
            if launch.found.onAgain { current.onAgain = true }
            if launch.settled { current.switchSettled = true }
        }
        if let failure {
            log.error("recent questions: they couldn't be deleted (\(failure, privacy: .public)); shown and kept by nothing until a later try")
            current.failed = true
        } else {
            (current.deleted, current.failed) = (true, false)
        }
        underWay = current
        finishIfDone()
        forgetChanged()
    }

    /// The forget done, its delete and its switch: its record goes, and the file is as it says again. A record left (it
    /// couldn't be removed) has the next launch finish it again: nothing more to delete, the switch saved off unless the
    /// record says Remember was turned on again (`leftRecord`).
    private static func finishIfDone() {
        guard let current = underWay, current.deleted, current.switchSettled else { return }
        underWay = nil
        loaded = nil
        if !removeRecord(), !current.onAgain { leftRecord = current.since ?? Date() }
    }

    /// The record removed: whether it is gone. One that couldn't be is logged.
    private static func removeRecord() -> Bool {
        let failure = unlink(forgetRecordURL.path) == 0 ? 0 : errno
        guard failure != 0, failure != ENOENT else { return true }
        log.error("recent questions: the record of their forget couldn't be removed (errno \(failure))")
        return false
    }

    /// A forget's record as read: its date, and whether Remember was turned on again since.
    private struct Record: Sendable {
        var since: Date
        var onAgain: Bool
    }

    /// The record's line saying Remember was turned on again, after its date.
    private static let onAgainLine = "remember turned on again"

    /// The record of a forget written at once, on the main thread: the switch's call returns only once it is in the file
    /// system, so a crash at any moment after it is finished at the next launch (the file's queue, where everything else
    /// of the forget goes, may be held by a write until then), as the switch was turned last. A few bytes, not synced to
    /// the disk, as the window's save of the switch right after is written (`SettingsStore.save`, on the main thread
    /// too): its date, and a line when Remember was turned on again since (`onAgainLine`); nothing of the questions. One
    /// that can't be written is logged; the forget goes on in this process.
    private static func writeRecord(_ since: Date, onAgain: Bool) {
        let record = forgetRecordURL
        do {
            try SystemFileOps.createPrivateFolder(at: record.deletingLastPathComponent())
            let text = ICloudSync.dateText(since) + (onAgain ? "\n" + onAgainLine : "")
            try Data(text.utf8).write(to: record, options: .atomic)
        } catch {
            log.error("recent questions: the record of their forget couldn't be written (\(kind(of: error), privacy: .public))")
        }
    }

    /// The record at `url` as `writeRecord` writes it, off the main thread (`finishLeft`). One that can't be read, or
    /// whose date doesn't parse, forgets all that is dated before now: nothing it may forget is kept.
    private static func readRecord(at url: URL) -> Record {
        let lines = ((try? String(contentsOf: url, encoding: .utf8)) ?? "").split(whereSeparator: \.isNewline)
        let since = lines.first.flatMap { ICloudSync.date(String($0)) } ?? Date()
        return Record(since: since, onAgain: lines.dropFirst().contains { $0 == onAgainLine })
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
