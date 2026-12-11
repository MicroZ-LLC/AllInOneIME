import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for "@question conversation: pickable drafts (0.7.8)" (aio-notes/question-drafts-078/spec.md),
// written from the spec by a separate agent (AGENTS.md rule 11). The implementer matches the names below and never
// edits this file; if a test looks wrong, say so in the PR.
//
// The API these tests expect (the smallest surface the spec needs):
//
//   extension QuestionChat {
//       public enum Drafts {
//           /// Splits a finished answer into the text shown and the versions offered for insertion. The block is a
//           /// fenced block tagged `drafts`, one version per item, items separated by a line that is exactly "---":
//           ///
//           ///     Some text shown as the answer.
//           ///
//           ///     ```drafts
//           ///     Version one (may span lines)
//           ///     ---
//           ///     Version two
//           ///     ```
//           ///
//           /// `answer`: the text with the block removed (trimmed of surrounding whitespace). Each version is trimmed;
//           /// empty items are dropped. No valid block (none, not closed, no non-empty item, another tag): `versions`
//           /// is empty and `answer` is `text` unchanged, so the round is exactly as today.
//           public static func parse(_ text: String) -> (answer: String, versions: [String])
//       }
//
//       public struct Round {               // still Codable, Equatable, Sendable
//           public var question: String
//           public var answer: String       // the answer as shown (the block stripped)
//           public var versions: [String]   // the parsed versions; [] for none and for entries saved before 0.7.8
//           public init(question: String, answer: String, versions: [String] = [])
//       }
//   }
//
//   extension Composer {
//       /// An @question conversation's "continue" line (the next-question line) is selected: no row is highlighted.
//       /// True after every answer arrives; ↑/↓ move into the rows (false), Esc or a letter typed move back (true).
//       public var chatLineSelected: Bool { get }
//   }
//
// The composer gets the model's raw text through `receive` (block included, streamed as it comes) and parses it
// itself: the rows, `chatRounds` and the saved entry carry the parsed answer and versions.
//
// Spec points resolved here (the spec leaves them open):
// - Block format: as above ("```drafts", items split by "---" lines, closing "```").
// - A block that isn't closed at the end of a finished answer is malformed: no versions, text as today. While the
//   answer is still streaming, the part from a complete "```drafts" line on is not shown as the answer.
// - A plain answer's ordinary code blocks (```swift …```), and "---" rules in it, are never versions.
// - A saved conversation shown again follows the same selection rules as a fresh answer (the line selected).
// - ⇧⏎ with a follow-up half typed inserts what ⇧⏎ on an empty line would: version 1, else the latest answer.
// - Which row ↑ or ↓ lands on first, and how earlier rounds are reached, are left to the implementer: these tests only
//   require that a row is then highlighted and that ⇧⏎ inserts exactly that row.
// - Spec point 0 (Ask AI first for free text): tested on `OneAt.actions`, the function behind the one-@ rows.
struct QuestionDraftsAcceptanceTests {
    let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")
    let shiftReturn = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .shift)

    // MARK: - Fixtures

    static let reply = "Here are a few ways to say it."
    static let versions = ["Hi Bob,\n\nThanks for the update. Friday works for me.\n\nBest,\nAnn",
                           "Thanks, Bob. Friday is fine.",
                           "Friday works. Thanks!"]
    /// What the model sends: the answer, then the drafts block.
    static let drafted = reply + "\n\n```drafts\n" + versions.joined(separator: "\n---\n") + "\n```\n"

    static let plain = "Rust is a systems programming language."

    func type(_ s: String, _ c: Composer) {
        for ch in s { _ = c.handleKeyDown(ch == " " ? spaceKey : k(String(ch))) }
    }

    func answer(_ text: String, complete: Bool = true) -> ConversionResult {
        ConversionResult(versions: [CandidateLine(text, isComplete: complete)])
    }

    func started(_ effects: [Composer.Effect]) -> (Refinement, Int)? {
        effects.lazy.compactMap { if case let .startRefine(r, id) = $0 { return (r, id) } else { return nil } }.first
    }

    func closes(_ effects: [Composer.Effect]) -> Bool { effects.contains(.hidePanel) }

    /// "@question <question>" ⏎ in English, not answered yet (request 1).
    func asking(_ question: String = "reply to bob that friday works", remember: Bool = false) -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.questionRounds = 5
        c.remembersQuestions = remember
        c.now = { Date(timeIntervalSince1970: 7) }
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        type(question, c)
        #expect(c.handleKeyDown(enterKey).effects.first == .startCommand(.question, input: question, id: 1))
        return c
    }

    /// Asked and answered with `text` (the model's raw text).
    func asked(_ text: String = drafted, remember: Bool = false) -> Composer {
        let c = asking(remember: remember)
        _ = c.receive(answer(text), isFinal: true, id: 1)
        #expect(c.isQuestionChat && c.phase == .choosing)
        return c
    }

    // MARK: - Parsing

    @Test func aValidBlockIsParsedAndStripped() {
        let parsed = QuestionChat.Drafts.parse(Self.drafted)
        #expect(parsed.answer == Self.reply)
        #expect(parsed.versions == Self.versions)
        // Two versions, Chinese, no text before the block.
        let zh = "```drafts\n周五可以，谢谢！\n---\n好的，周五见。\n```"
        let only = QuestionChat.Drafts.parse(zh)
        #expect(only.versions == ["周五可以，谢谢！", "好的，周五见。"] && only.answer.isEmpty)
        // An empty item between two is dropped; the others are trimmed.
        let gap = QuestionChat.Drafts.parse("Options:\n```drafts\n  A one  \n---\n\n---\nB two\n```")
        #expect(gap.versions == ["A one", "B two"] && gap.answer == "Options:")
    }

    @Test func noBlockIsTheAnswerAsToday() {
        let parsed = QuestionChat.Drafts.parse(Self.plain)
        #expect(parsed.answer == Self.plain && parsed.versions.isEmpty)
        #expect(QuestionChat.Drafts.parse("") == (answer: "", versions: []))
    }

    @Test func aMalformedBlockLeavesTheAnswerAsToday() {
        let malformed = [
            // Never closed (the model stopped).
            Self.reply + "\n\n```drafts\n" + Self.versions.joined(separator: "\n---\n"),
            // No version in it.
            Self.reply + "\n\n```drafts\n```",
            Self.reply + "\n\n```drafts\n---\n\n---\n```",
            // Not tagged drafts.
            Self.reply + "\n\n```draft\nA\n---\nB\n```",
            Self.reply + "\n\n```json\n[\"A\", \"B\"]\n```",
        ]
        for text in malformed {
            let parsed = QuestionChat.Drafts.parse(text)
            #expect(parsed.versions.isEmpty, "\(text)")
        }
        // Not closed, or not drafts: the text is shown whole, exactly as today.
        for text in [malformed[0], malformed[3], malformed[4]] {
            #expect(QuestionChat.Drafts.parse(text).answer == text, "\(text)")
        }
    }

    @Test func aPlainQuestionsCodeBlockIsNeverVersions() {
        let answer = """
        Use `git reset`:

        ```bash
        git reset --soft HEAD~1
        ---
        git status
        ```

        ---

        The word drafts in prose, or `drafts` in code, means nothing here.
        """
        let parsed = QuestionChat.Drafts.parse(answer)
        #expect(parsed.versions.isEmpty && parsed.answer == answer)
    }

    @Test func everyStreamedPrefixHasAllTheVersionsOrNone() {
        let text = Self.drafted
        var index = text.startIndex
        while index < text.endIndex {
            let prefix = String(text[..<index])
            let versions = QuestionChat.Drafts.parse(prefix).versions
            #expect(versions.isEmpty || versions == Self.versions, "\(prefix.debugDescription)")
            index = text.index(after: index)
        }
        #expect(QuestionChat.Drafts.parse(text).versions == Self.versions)
    }

    @Test func aBlockSplitAcrossStreamedChunksArrivesWhole() {
        let c = asking()
        let text = Self.drafted
        // Cut inside the opening fence, inside version 2, and inside the closing fence.
        let cuts = [text.range(of: "```dra")!.upperBound,
                    text.range(of: "```drafts\n")!.upperBound,
                    text.range(of: "Friday is")!.upperBound,
                    text.index(before: text.range(of: "```", options: .backwards)!.upperBound)]
        for cut in cuts {
            _ = c.receive(answer(String(text[..<cut]), complete: false), isFinal: false, id: 1)
            #expect(c.isQuestionChat)
            // Nothing can be inserted while it comes in.
            #expect(commits(c.handleKeyDown(shiftReturn)).isEmpty)
            // Once the "```drafts" line is in, the block isn't shown as the answer.
            if cut >= cuts[1] {
                #expect(!(c.chatRounds.last?.answer.contains("```drafts") ?? true), "\(c.chatRounds.last?.answer ?? "")")
            }
        }
        _ = c.receive(answer(text), isFinal: true, id: 1)
        #expect(c.chatRounds.last?.answer == Self.reply)
        #expect(c.chatRounds.last?.versions == Self.versions)
        #expect(c.choices.map(\.text) == Self.versions)
    }

    // MARK: - Rows

    @Test func theLatestRoundsVersionsAreTheRows() {
        let c = asked()
        #expect(c.chatRounds.map(\.answer) == [Self.reply])
        #expect(c.choices.map(\.text) == Self.versions && c.choices.map(\.label) == ["1", "2", "3"])
        #expect(c.choices.allSatisfy(\.isComplete))
        // A follow-up answered without versions: the rows are as today (every round's answer), the history kept.
        type("what day is it", c)
        let run = started(c.handleKeyDown(enterKey).effects)
        _ = c.receive(answer(Self.plain), isFinal: true, id: run?.1 ?? 0)
        #expect(c.chatRounds.map(\.answer) == [Self.reply, Self.plain])
        #expect(c.choices.last?.text == Self.plain && !c.choices.contains { Self.versions.contains($0.text) })
    }

    @Test func noBlockTheRowsAreAsToday() {
        let c = asked(Self.plain)
        #expect(c.chatRounds == [QuestionChat.Round(question: "reply to bob that friday works", answer: Self.plain)])
        #expect(c.choices.map(\.text) == [Self.plain] && c.choices.map(\.label) == ["1"])
        // A malformed block: shown whole, as today.
        let broken = Self.reply + "\n\n```drafts\nA\n---\nB"
        let d = asked(broken)
        #expect(d.chatRounds.last?.answer == broken && d.chatRounds.last?.versions == [])
        #expect(d.choices.map(\.text) == [broken])
    }

    // MARK: - The continue line is selected by default (point 3)

    @Test func afterAnAnswerTheContinueLineIsSelected() {
        for text in [Self.drafted, Self.plain] {
            let c = asked(text)
            #expect(c.chatLineSelected, "\(text)")
            // Typing goes to the line, inserts nothing, and ⏎ asks it.
            var effects: [Composer.Effect] = []
            for ch in "make it shorter" { effects += c.handleKeyDown(ch == " " ? spaceKey : k(String(ch))).effects }
            #expect(commits(effects).isEmpty && c.refineText == "make it shorter" && c.chatLineSelected)
            let run = started(c.handleKeyDown(enterKey).effects)
            #expect(run?.0.turns.last?.instruction == "make it shorter")
            #expect(c.isQuestionChat && c.chatRound == 2)
            // The next answer: the line again.
            _ = c.receive(answer(Self.drafted), isFinal: true, id: run?.1 ?? 0)
            #expect(c.chatLineSelected)
        }
    }

    @Test func arrowsMoveIntoTheRowsAndShiftReturnInsertsTheRowHighlighted() {
        for arrow in [downKey, upKey] {
            let c = asked()
            #expect(commits(c.handleKeyDown(arrow)).isEmpty)
            #expect(!c.chatLineSelected && c.choices.indices.contains(c.highlighted))
            let row = c.choices[c.highlighted].text
            #expect(Self.versions.contains(row))
            #expect(commits(c.handleKeyDown(shiftReturn)) == [row] && c.phase == .idle)
        }
        // Moving among the rows: ⇧⏎ inserts the one highlighted, whichever it is.
        let c = asked()
        _ = c.handleKeyDown(downKey)
        let first = c.highlighted
        _ = c.handleKeyDown(downKey)
        #expect(!c.chatLineSelected && c.highlighted != first && c.choices.indices.contains(c.highlighted))
        let row = c.choices[c.highlighted].text
        #expect(commits(c.handleKeyDown(shiftReturn)) == [row])
    }

    @Test func escFromARowGoesBackToTheLineThenCloses() {
        let c = asked()
        _ = c.handleKeyDown(downKey)
        #expect(!c.chatLineSelected)
        let back = c.handleKeyDown(escKey).effects
        #expect(c.chatLineSelected && c.isQuestionChat && commits(back).isEmpty && !closes(back))
        // On the line, Esc closes as today, leaving nothing.
        let closed = c.handleKeyDown(escKey).effects
        #expect(closes(closed) && commits(closed).isEmpty && c.phase == .idle)
    }

    @Test func aLetterFromARowGoesBackToTheLineAndIsTyped() {
        let c = asked()
        _ = c.handleKeyDown(upKey)
        #expect(!c.chatLineSelected)
        let effects = c.handleKeyDown(k("s")).effects
        #expect(commits(effects).isEmpty && c.chatLineSelected && c.refineText == "s" && c.isQuestionChat)
    }

    // MARK: - ⇧⏎ inserts the latest content (point 4)

    @Test func shiftReturnOnAnEmptyLineInsertsVersionOne() {
        let c = asked()
        #expect(c.chatLineSelected && c.refineText.isEmpty)
        #expect(commits(c.handleKeyDown(shiftReturn)) == [Self.versions[0]] && c.phase == .idle)
        // After a later round with versions: that round's version 1.
        let d = asked()
        type("more formal", d)
        let run = started(d.handleKeyDown(enterKey).effects)
        let formal = ["Dear Bob, Friday suits me well. Kind regards, Ann", "Dear Bob, Friday is convenient. Regards, Ann"]
        let text = "Two formal ones.\n```drafts\n" + formal.joined(separator: "\n---\n") + "\n```"
        _ = d.receive(answer(text), isFinal: true, id: run?.1 ?? 0)
        #expect(d.chatLineSelected && d.choices.map(\.text) == formal)
        #expect(commits(d.handleKeyDown(shiftReturn)) == [formal[0]])
    }

    @Test func shiftReturnOnAnEmptyLineWithoutVersionsInsertsTheLatestAnswer() {
        let c = asked(Self.plain)
        #expect(commits(c.handleKeyDown(shiftReturn)) == [Self.plain])
        // The latest round has none, an earlier one had: the latest answer.
        let d = asked()
        type("what day is it", d)
        let run = started(d.handleKeyDown(enterKey).effects)
        _ = d.receive(answer("Thursday."), isFinal: true, id: run?.1 ?? 0)
        #expect(d.chatLineSelected)
        #expect(commits(d.handleKeyDown(shiftReturn)) == ["Thursday."])
    }

    @Test func shiftReturnWithAFollowUpHalfTypedDropsItAndInserts() {
        let c = asked()
        type("make it sh", c)
        #expect(commits(c.handleKeyDown(shiftReturn)) == [Self.versions[0]] && c.phase == .idle && c.refineText.isEmpty)
        let d = asked(Self.plain)
        type("and the", d)
        #expect(commits(d.handleKeyDown(shiftReturn)) == [Self.plain] && d.phase == .idle && d.refineText.isEmpty)
    }

    // MARK: - Digits (point 5)

    @Test func aDigitWithNothingTypedInsertsThatRow() {
        for (digit, version) in zip(["1", "2", "3"], Self.versions) {
            let c = asked()
            #expect(commits(c.handleKeyDown(k(digit))) == [version] && c.phase == .idle)
        }
        // From a row highlighted too.
        let c = asked()
        _ = c.handleKeyDown(downKey)
        #expect(commits(c.handleKeyDown(k("2"))) == [Self.versions[1]])
        // Without versions: the round's answer, as today.
        let d = asked(Self.plain)
        #expect(commits(d.handleKeyDown(k("1"))) == [Self.plain])
    }

    @Test func aDigitWithTextTypedIsPartOfTheQuestion() {
        let c = asked()
        type("in 2", c)
        #expect(c.refineText == "in 2" && c.isQuestionChat && c.chatLineSelected)
    }

    @Test(MacTerms()) func withPinyinTypedDigitsPickCandidates() {
        let c = asked()
        _ = c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: .shift, timestamp: 1)
        _ = c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [], timestamp: 1.1)
        #expect(c.inputLanguage == .chinese)
        type("nihao", c)
        let effects = c.handleKeyDown(k("2")).effects
        #expect(commits(effects).isEmpty && c.refineText == "拟好" && c.isQuestionChat)
    }

    // MARK: - Footer (point 6)

    @Test(MacTerms()) func theFooterSaysSendInsertPickClose() {
        let c = asked()
        let en = PanelPresenter(config: .default, language: "en").model(for: c).footer
        #expect(en == "⏎ send · ⇧⏎ insert · 1–3 pick · Esc close", "\(en)")
        let zh = PanelPresenter(config: .default, language: "zh-Hans").model(for: c).footer
        #expect(zh.contains("⇧⏎") && zh.contains("1–3") && zh.contains("Esc") && zh != en, "\(zh)")
    }

    // MARK: - Saved questions (point 7)

    @Test func theVersionsAreSavedWithTheirRounds() {
        let c = asked(remember: true)
        let first = c.questionHistory.entries.first
        #expect(first?.thread.last?.answer == Self.reply && first?.thread.last?.versions == Self.versions)
        type("more formal", c)
        let run = started(c.handleKeyDown(enterKey).effects)
        let formal = ["Dear Bob, Friday suits me. Ann", "Dear Bob, Friday is fine. Ann"]
        let effects = c.receive(answer("Formal:\n```drafts\n" + formal.joined(separator: "\n---\n") + "\n```"),
                                isFinal: true, id: run?.1 ?? 0)
        let saved = effects.compactMap { if case let .rememberQuestion(e) = $0 { return e } else { return nil } }.first
        let thread = [QuestionChat.Round(question: "reply to bob that friday works", answer: Self.reply, versions: Self.versions),
                      QuestionChat.Round(question: "more formal", answer: "Formal:", versions: formal)]
        #expect(saved?.thread == thread)
        #expect(c.questionHistory.entries.first?.thread == thread)
    }

    @Test func versionsRoundTripThroughTheFile() throws {
        let folder = TestScratch.temporary("qdrafts-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("recent-questions.json")
        // One round with versions, and a conversation whose rounds have them or not.
        let one = [QuestionChat.Round(question: "reply to bob", answer: Self.reply, versions: Self.versions)]
        let thread = [QuestionChat.Round(question: "write to ann", answer: "Two ways.", versions: ["Hi Ann!", "Hello Ann."]),
                      QuestionChat.Round(question: "what day is it", answer: "Thursday."),
                      QuestionChat.Round(question: "shorter", answer: "", versions: ["Hi!", "Hey."])]
        var history = QuestionHistory()
        history.record(QuestionHistory.Entry(rounds: one, date: Date(timeIntervalSince1970: 1)))
        history.record(QuestionHistory.Entry(rounds: thread, date: Date(timeIntervalSince1970: 2)))
        try history.write(to: url)
        let back = QuestionHistory.load(from: url)
        #expect(back.entries.count == 2)
        #expect(back.entries.first?.thread == thread)
        #expect(back.entries.last?.thread == one)
        #expect(back == history)
    }

    @Test func anOldEntryWithoutVersionsLoadsAsToday() throws {
        let old = #"""
        {"entries":[
          {"question":"q","answer":"a","date":"2026-10-01T10:00:00Z"},
          {"question":"r","answer":"c","date":"2026-10-01T09:00:00Z",
           "rounds":[{"question":"r","answer":"b"},{"question":"and?","answer":"c"}]}
        ]}
        """#
        let folder = TestScratch.temporary("qdrafts-old-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("recent-questions.json")
        try Data(old.utf8).write(to: url)
        let loaded = QuestionHistory.load(from: url)
        #expect(loaded.entries.count == 2)
        #expect(loaded.entries.first?.thread == [QuestionChat.Round(question: "q", answer: "a")])
        #expect(loaded.entries.last?.thread == [QuestionChat.Round(question: "r", answer: "b"), QuestionChat.Round(question: "and?", answer: "c")])
        #expect(loaded.entries.allSatisfy { $0.thread.allSatisfy(\.versions.isEmpty) })
    }

    @Test func aSavedConversationShowsTheSameRows() {
        let thread = [QuestionChat.Round(question: "write to ann", answer: "Two ways.", versions: ["Hi Ann!", "Hello Ann."])]
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.questionRounds = 5
        c.questionHistory = QuestionHistory(entries: [QuestionHistory.Entry(rounds: thread, date: Date(timeIntervalSince1970: 1))])
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        _ = c.handleKeyDown(k("1"))
        #expect(c.showsSavedAnswer && c.isQuestionChat && c.chatRounds == thread)
        #expect(c.choices.map(\.text) == ["Hi Ann!", "Hello Ann."] && c.choices.map(\.label) == ["1", "2"])
        #expect(c.chatLineSelected)
        #expect(commits(c.handleKeyDown(shiftReturn)) == ["Hi Ann!"])
        // An old saved answer (no versions): its answer is the row, as today.
        let d = Composer(engine: FakeEngine(), actionKey: .enter)
        d.questionHistory = QuestionHistory(entries: [QuestionHistory.Entry(question: "q", answer: "a", date: .distantPast)])
        d.setInputMode(.english)
        _ = d.handleKeyDown(at)
        type("question", d)
        _ = d.handleKeyDown(tab)
        _ = d.handleKeyDown(k("1"))
        #expect(d.showsSavedAnswer && d.choices.map(\.text) == ["a"])
        #expect(commits(d.handleKeyDown(shiftReturn)) == ["a"])
    }

    // MARK: - Ask AI first for free text (point 0)

    func input(_ text: String, letters: String? = nil, selection: String? = nil, noAI: Bool = false,
               instant: @escaping (String) -> [SearchResult] = { _ in [] },
               reminder: @escaping (String) -> ReminderDraft? = { _ in nil }) -> OneAt.Input {
        let commands = Command.builtins
        let named = letters.map { Command.palette($0, in: commands, usage: CommandUsage(), app: nil, limit: .max) } ?? []
        return OneAt.Input(text: text, letters: letters, selection: selection, commands: commands, named: named,
                           noAI: noAI, mainLanguage: .chinese, instant: instant, reminder: reminder)
    }

    func ids(_ rows: [OneAt.Action]) -> [String] { rows.map(\.id) }

    @Test func freeTextPutsAskAIFirstThenTranslateAndImprove() {
        // A sentence in the main language (today: Improve first), and in another (today: Translate first).
        for text in ["这家店的菜很好吃", "明天下午开会讨论预算", "thank you for the gift", "please send me the report"] {
            let rows = OneAt.actions(input(text))
            #expect(rows.first == .write(.question), "\(text): \(ids(rows))")
            #expect(Set(ids(Array(rows.dropFirst().prefix(2)))) == ["write:translate", "write:improve"], "\(text): \(ids(rows))")
            #expect(rows.filter { $0 == .write(.question) }.count == 1, "\(text): \(ids(rows))")
        }
        let other = OneAt.actions(input("thank you for the gift"))
        #expect(Array(other.prefix(3)) == [.write(.question), .write(.translate), .write(.improve)], "\(ids(other))")
        // A question: Ask AI first, as before.
        #expect(OneAt.actions(input("how do I undo a commit")).first == .write(.question))
        // No AI here: no Ask AI row at all.
        #expect(!OneAt.actions(input("这家店的菜很好吃", noAI: true)).contains(.write(.question)))
    }

    @Test func theInstantRulesKeepTheFirstRow() {
        // A command the letters start.
        let named = OneAt.actions(input("tr", letters: "tr"))
        #expect(named.first == .command(.translate), "\(ids(named))")
        // A sum.
        let sum = OneAt.actions(input("3*7+2"))
        #expect(sum.first == .value("23"), "\(ids(sum))")
        // A web address.
        let web = OneAt.actions(input("https://example.com/report"))
        #expect(web.first.map { if case .open = $0 { true } else { false } } == true, "\(ids(web))")
        // An app (known at once).
        let safari = SearchResult(name: "Safari", path: "/Applications/Safari.app")
        let app = OneAt.actions(input("safari", instant: { $0.lowercased().hasPrefix("saf") ? [safari] : [] }))
        #expect(app.first == .open(safari), "\(ids(app))")
        // A reminder time.
        var due = DateComponents()
        (due.year, due.month, due.day, due.hour, due.minute) = (2026, 12, 11, 15, 0)
        let draft = ReminderDraft(title: "开会", due: due, hasTime: true)
        let reminder = OneAt.actions(input("明天下午3点开会", reminder: { _ in draft }))
        #expect(reminder.first == .reminder(draft), "\(ids(reminder))")
    }

    @Test func withASelectionTheOrderStays() {
        // Nothing typed: today's order.
        #expect(ids(OneAt.actions(input("", selection: "The report looks good")))
                == ["write:translate", "write:improve", "write:question"])
        // An instruction typed: Edit first.
        #expect(OneAt.actions(input("改正式一点", selection: "明天见")).first == .edit)
    }
}
