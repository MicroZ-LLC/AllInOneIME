import Foundation

/// The last few `@question`s asked and their answers (`Config.rememberQuestions`): "@question " with nothing after it
/// lists them, newest first, and picking one shows its answer again without asking anyone (`Composer.questionMatches`).
/// Kept only on this Mac, in a small file (`defaultURL`). Never a question asked while secure input is on, nor one asked
/// on selected text: its answer is about text that isn't part of the question (and may be someone else's document), so
/// it couldn't be asked again as it was, and the text would end up on disk.
public struct QuestionHistory: Codable, Equatable, Sendable {
    public struct Entry: Codable, Equatable, Sendable {
        /// The question as typed after "@question": a conversation's first (its title).
        public var question: String
        /// The answer; a conversation's last.
        public var answer: String
        /// When it was answered.
        public var date: Date
        /// A conversation of two rounds or more (`QuestionChat`), or one round that offered versions to insert
        /// (`QuestionChat.Round.versions`), all of them, the first being `question`; nil for one question and its answer
        /// (and in a file from before conversations: it loads as one round).
        public var rounds: [QuestionChat.Round]?

        public init(question: String, answer: String, date: Date) {
            self.question = question
            self.answer = answer
            self.date = date
        }

        /// A conversation (`rounds`); one round without versions is kept as a question and an answer, as before. An
        /// answer that is only versions is kept as its first, for the list (`answer`). A long one is kept as its first
        /// round and the latest `keptRounds` (review of 0.7.8: with no round limit, each entry grew without one, and the
        /// file is written after every round and synced): what a request sends of it anyway (`QuestionChat.fitting`).
        public init(rounds: [QuestionChat.Round], date: Date) {
            let rounds = rounds.count > Self.keptRounds + 1 ? [rounds[0]] + rounds.suffix(Self.keptRounds) : rounds
            let last = rounds.last
            self.init(question: rounds.first?.question ?? "", answer: last.map { $0.answer.isEmpty ? $0.versions.first ?? "" : $0.answer } ?? "",
                      date: date)
            self.rounds = rounds.count > 1 || rounds.contains { !$0.versions.isEmpty } ? rounds : nil
        }

        /// The most rounds of a conversation kept after its first (`init(rounds:date:)`).
        public static let keptRounds = 20

        /// Every round, oldest first: one for a single question.
        public var thread: [QuestionChat.Round] {
            if let rounds, !rounds.isEmpty { return rounds }
            return [QuestionChat.Round(question: question, answer: answer)]
        }
    }

    /// Newest first, at most `limit`.
    public private(set) var entries: [Entry] = []

    /// How many are kept: the oldest goes when another comes (the digits 1–5 pick them).
    public static let limit = 5

    /// `entries` as they are, newest first (the file's order: not by their times, which a clock set back would reorder),
    /// the same question once (its first, newest, wording and answer; a hand-edited file may have it twice), at most `limit`.
    public init(entries: [Entry] = []) {
        var seen = Set<String>()
        self.entries = Array(entries.filter { seen.insert(Self.key($0.question)).inserted }.prefix(Self.limit))
    }

    /// `entry` was answered just now: it goes first, in place of the same question asked before (`key`), whose wording
    /// and answer go. A conversation is kept by its first question: each round answered updates it.
    public mutating func record(_ entry: Entry) {
        let question = entry.question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !entry.answer.isEmpty else { return }
        var entry = entry
        entry.question = question
        if entry.rounds?.isEmpty == false { entry.rounds![0].question = question }
        let key = Self.key(question)
        entries = Array(([entry] + entries.filter { Self.key($0.question) != key }).prefix(Self.limit))
    }

    /// What makes two questions the same one: they differ only in case or in spaces and line breaks (at the ends, or
    /// how many between words).
    static func key(_ question: String) -> String {
        question.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }

    /// The questions with all of `query` in them, newest first; all of them for an empty query.
    public func matching(_ query: String) -> [Entry] {
        entries.filter { Self.matches($0.question, query) }
    }

    /// Whether `question` holds every word of `query` (split at spaces) anywhere in it, in any case, full-width or not
    /// ("ＡＩ" is "AI"). Chinese and Japanese aren't written with spaces between words, so a word is also found where the
    /// question has a space inside it ("AI芯片" in "AI 芯片").
    public static func matches(_ question: String, _ query: String) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]
        let unspaced = question.filter { !$0.isWhitespace }
        return words.allSatisfy { question.range(of: $0, options: options) != nil || unspaced.range(of: $0, options: options) != nil }
    }

    // MARK: - The file

    /// ~/Library/Application Support/AllInOneIME/recent-questions.json
    public static var defaultURL: URL {
        CorePaths.dataDir.appendingPathComponent("recent-questions.json")
    }

    /// What `url` holds: nothing when there's no file or it can't be read (it's only a convenience; `write` sets such a
    /// file aside).
    public static func load(from url: URL = defaultURL) -> QuestionHistory {
        guard let data = try? Data(contentsOf: url), let history = try? decoder.decode(QuestionHistory.self, from: data) else {
            return QuestionHistory()
        }
        return QuestionHistory(entries: history.entries)
    }

    /// Writes the questions to `url`, readable only by the user; none: the file goes. A file there that can't be read
    /// (truncated, one entry bad) is set aside first, never written over: "recent-questions (unreadable 2026-11-06
    /// 120000).json" beside it, as the iCloud sync sets one aside. Its new name, if one was set aside.
    @discardableResult
    public func write(to url: URL = defaultURL) throws -> String? {
        let files = FileManager.default
        guard !entries.isEmpty else {
            if files.fileExists(atPath: url.path) { try files.removeItem(at: url) }
            return nil
        }
        let folder = url.deletingLastPathComponent()
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let aside = try Self.setAsideIfUnreadable(url)
        try Self.replace(url, with: Self.encoder.encode(self))
        return aside
    }

    /// The one lock every change to a questions file goes under (`update`); never taken on the main thread.
    static let fileLock = NSLock()
    /// Where the input method's own changes are made (`updateLater`), off the main thread.
    static let fileQueue = DispatchQueue(label: "com.allinoneime.recent-questions", qos: .utility)

    /// Changes the questions in the file at `url` by `change` and writes them (`write`), read and written under one
    /// lock: a question recorded (`updateLater`, on `fileQueue`) and the iCloud sync's merge (on its own queue) never
    /// write over each other, so neither loses what the other wrote. Not on the main thread: it may wait for a merge.
    /// What was written.
    @discardableResult
    public static func update(at url: URL = defaultURL, _ change: (inout QuestionHistory) -> Void) throws
        -> (history: QuestionHistory, setAside: String?) {
        try fileLock.withLock {
            var history = load(from: url)
            change(&history)
            let aside = try history.write(to: url)
            return (history, aside)
        }
    }

    /// `update` on `fileQueue`, not waited for: what the main thread does (`@question` recording a question, Clear), so a
    /// merge going on never holds typing up. `done` gets the outcome, on that queue.
    public static func updateLater(at url: URL = defaultURL, _ change: @escaping @Sendable (inout QuestionHistory) -> Void,
                                   done: @escaping @Sendable (Result<(history: QuestionHistory, setAside: String?), Error>) -> Void = { _ in }) {
        fileQueue.async { done(Result { try update(at: url, change) }) }
    }

    /// This merge, made from the file as it was read (`read`), with what the file has now (`now`) that it didn't then: a
    /// question recorded or a conversation answered on meanwhile goes in too, by its time, never written over.
    func keeping(_ now: QuestionHistory, readAs read: QuestionHistory) -> QuestionHistory {
        let added = now.entries.filter { !read.entries.contains($0) }
        return QuestionHistory(entries: (added + entries).sorted { $0.date > $1.date })
    }

    /// Moves the file at `url` aside if it is there and can't be read, marked first (`setAsideMark`) so that a sync
    /// running meanwhile never takes the questions it held for a Clear; its new name. A mark that can't be written (a
    /// full disk) throws with the file left where it is, never moved unmarked: the sync then sets it aside itself.
    static func setAsideIfUnreadable(_ url: URL) throws -> String? {
        let files = FileManager.default
        guard files.fileExists(atPath: url.path),
              (try? Data(contentsOf: url)).flatMap({ try? decoder.decode(QuestionHistory.self, from: $0) }) == nil else { return nil }
        try Data(ICloudSync.dateText(Platform.current.clock.now).utf8).write(to: setAsideMark(of: url), options: .atomic)
        do {
            return try ICloudSyncFolder(url: url.deletingLastPathComponent()).setAside(url.lastPathComponent)
        } catch {
            if files.fileExists(atPath: url.path) { throw error }
            return nil  // set aside meanwhile (by a sync)
        }
    }

    /// The mark left beside the file at `url` when `write` set it aside: the questions it held went without a Clear, and
    /// the iCloud sync forgets them as it does after `ICloudSyncEngine.forgetQuestionsSeen` ("recent-questions-set-aside").
    public static func setAsideMark(of url: URL) -> URL {
        url.deletingLastPathComponent().appendingPathComponent(url.deletingPathExtension().lastPathComponent + "-set-aside")
    }

    /// Writes `data` to a new file in `url`'s folder that is the user's only from the start (0600), then renames it over
    /// `url` in one step: the questions are never in a file others can read, not even for a moment, and a file that was
    /// readable by others before is replaced, not reused.
    static func replace(_ url: URL, with data: Data) throws {
        try Platform.current.files.writePrivate(data, to: url)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
