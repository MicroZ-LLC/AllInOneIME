import AllInOneIMECore
import AllInOneIMEMac
import Foundation

enum QuestionHistoryStore {
    static var url = QuestionHistory.defaultURL {
        didSet { loaded = nil }
    }
    private static var loaded: (date: Date?, history: QuestionHistory)?
    private static var pending = 0
    private static let writes: DispatchGroup = {
        QuitCleanup.waitFor { _ = drain(within: 1.5) }
        return DispatchGroup()
    }()

    static var history: QuestionHistory {
        guard forgetUnderWay else { return stored }
        guard let current = underWay, current.onAgain, let since = current.since else { return QuestionHistory() }
        return QuestionHistory(entries: stored.entries.filter { $0.date >= since })
    }

    private static var stored: QuestionHistory {
        if pending > 0, let loaded { return loaded.history }
        let date = modificationDate()
        if let loaded, loaded.date == date { return loaded.history }
        let history = date == nil ? QuestionHistory() : QuestionHistory.load(from: url)
        loaded = (date, history)
        return history
    }

    static func record(_ entry: QuestionHistory.Entry) {
        guard !forgetUnderWay || underWay?.onAgain == true else {
            return log.notice("recent questions: an answer that came while they're being forgotten isn't kept")
        }
        save { $0.record(entry) }
    }

    static func clear() {
        let url = url
        queue(QuestionHistory()) { done in QuestionHistory.clearLater(at: url) { done($0.map { nil }) } }
    }

    @discardableResult
    static func drain(within seconds: TimeInterval) -> Bool {
        writes.wait(timeout: .now() + seconds) == .success
    }

    private static func save(_ change: @escaping @Sendable (inout QuestionHistory) -> Void) {
        var shown = history
        change(&shown)
        let url = url
        queue(shown) { done in QuestionHistory.updateLater(at: url, change) { done($0.map(\.setAside)) } }
    }

    private static func queue(
        _ shown: QuestionHistory,
        _ write: (@escaping @Sendable (Result<String?, Error>) -> Void) -> Void
    ) {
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
                break
            case let .failure(error):
                log.error("recent questions: could not save them: \(String(describing: error), privacy: .public)")
            }
            writes.leave()
        }
    }

    private static func modificationDate() -> Date? { FileDate.own(url.path) }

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
    private static var launchChecked = false
    private static var leftRecord: Date?

    static var forgetChanged: () -> Void = {}

    static var forgetUnderWay: Bool {
        if !launchChecked, Thread.isMainThread { MainActor.assumeIsolated { finishForgetAtLaunch() } }
        return underWay != nil
    }

    static var deleting: Bool { forgetUnderWay && underWay?.deleted == false }

    static var deleteFailed: Bool { deleting && underWay?.failed == true }

    static var forgetRecordURL: URL {
        Config.defaultURL.deletingLastPathComponent().appendingPathComponent("recent-questions-forgetting")
    }

    @MainActor
    static func forget() {
        launchChecked = true
        let since = Date()
        writeRecord(since, onAgain: false)
        ICloudSyncController.shared.questionsForgotten()
        begin(since: since)
    }

    @MainActor
    static func finishForgetAtLaunch() {
        guard !launchChecked else { return }
        launchChecked = true
        guard FileDate.own(forgetRecordURL.path) != nil else { return }
        log.notice("recent questions: a forget left under way is finished now")
        ICloudSyncController.shared.questionsForgotten()
        begin(since: nil)
    }

    static func switchSavedOff() {
        guard underWay != nil else { return }
        underWay?.switchSettled = true
        finishIfDone()
        forgetChanged()
    }

    static func rememberTurnedOn() {
        guard var current = underWay else {
            if let left = leftRecord, !removeRecord() { writeRecord(left, onAgain: true) }
            leftRecord = nil
            return
        }
        let since = current.since ?? Date()
        (current.since, current.onAgain, current.switchSettled) = (since, true, true)
        underWay = current
        writeRecord(since, onAgain: true)
        if current.failed { delete(current.number, keepingFrom: since) }
        finishIfDone()
        forgetChanged()
    }

    @MainActor
    private static func begin(since: Date?) {
        forgets += 1
        underWay = Forget(number: forgets, since: since)
        leftRecord = nil
        loaded = nil
        tellFields()
        if since == nil { finishLeft(forgets) } else { delete(forgets, keepingFrom: nil) }
        forgetChanged()
    }

    @MainActor
    private static func tellFields() {
        for field in [AllInOneIMEInputController.activeController, DraftKeeper.shared.owner].compactMap({ $0 }) {
            field.composer.questionHistory = QuestionHistory()
            field.composer.remembersQuestions = false
        }
    }

    private static func delete(_ number: Int, keepingFrom since: Date?) {
        writes.enter()
        clear(at: url, keepingFrom: since) { failure in
            DispatchQueue.main.async { deleted(number, failure: failure) }
        }
    }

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

    private static func clear(at url: URL, keepingFrom since: Date?, told: @escaping @Sendable (String?) -> Void) {
        let finish: @Sendable (Result<Void, Error>, [QuestionHistory.Entry]) -> Void = { outcome, kept in
            var failure: String?
            if case let .failure(error) = outcome { failure = kind(of: error) }
            if failure == nil, !kept.isEmpty {
                do { try QuestionHistory(entries: kept).write(to: url) } catch {
                    log.error(
                        "recent questions: those asked with Remember on again couldn't be written back (\(kind(of: error), privacy: .public))"
                    )
                }
            }
            told(failure)
            writes.leave()
        }
        guard let since else { return QuestionHistory.clearLater(at: url) { finish($0, []) } }
        let asked = Locked<[QuestionHistory.Entry]>(initialState: [])
        QuestionHistory.updateLater(
            at: url,
            { history in
                asked.withLock { $0 = history.entries.filter { $0.date >= since } }
                history = QuestionHistory()
            }
        ) { outcome in
            switch outcome {
            case .success: finish(.success(()), asked.withLock { $0 })
            case .failure: finish(Result { _ = try QuestionHistory().write(to: url) }, [])
            }
        }
    }

    private static func deleted(_ number: Int, failure: String?, launch: (found: Record, settled: Bool)? = nil) {
        guard var current = underWay, current.number == number else { return }
        if let launch {
            if current.since == nil { current.since = launch.found.since }
            if launch.found.onAgain { current.onAgain = true }
            if launch.settled { current.switchSettled = true }
        }
        if let failure {
            log.error(
                "recent questions: they couldn't be deleted (\(failure, privacy: .public)); shown and kept by nothing until a later try")
            current.failed = true
        } else {
            (current.deleted, current.failed) = (true, false)
        }
        underWay = current
        finishIfDone()
        forgetChanged()
    }

    private static func finishIfDone() {
        guard let current = underWay, current.deleted, current.switchSettled else { return }
        underWay = nil
        loaded = nil
        if !removeRecord(), !current.onAgain { leftRecord = current.since ?? Date() }
    }

    private static func removeRecord() -> Bool {
        let failure = unlink(forgetRecordURL.path) == 0 ? 0 : errno
        guard failure != 0, failure != ENOENT else { return true }
        log.error("recent questions: the record of their forget couldn't be removed (errno \(failure))")
        return false
    }

    private struct Record: Sendable {
        var since: Date
        var onAgain: Bool
    }

    private static let onAgainLine = "remember turned on again"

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

    private static func readRecord(at url: URL) -> Record {
        let lines = ((try? String(contentsOf: url, encoding: .utf8)) ?? "").split(whereSeparator: \.isNewline)
        let since = lines.first.flatMap { ICloudSync.date(String($0)) } ?? Date()
        return Record(since: since, onAgain: lines.dropFirst().contains { $0 == onAgainLine })
    }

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

    private static func kind(of error: Error) -> String {
        let error = error as NSError
        return "\(error.domain) \(error.code)"
    }
}
