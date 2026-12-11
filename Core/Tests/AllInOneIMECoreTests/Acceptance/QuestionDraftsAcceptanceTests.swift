import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for "@question conversation: pickable drafts (0.7.8)", written from the spec alone by a separate
// agent (AGENTS.md rule 11): the implementer never edits this file; if a test looks wrong, say so in the PR. Offline
// (rule 12): no provider is called; the model's text is handed to the composer as the converter hands it
// (`Composer.receive`, streamed as `CandidateLine`s not complete, then final).
//
// The one new name these tests use, agreed with the implementer:
//
//   extension QuestionChat {
//       public enum Drafts {
//           /// An answer's text split into the text to show (`answer`: the block stripped) and the versions offered
//           /// for insertion (`versions`: empty when there is no valid block).
//           public static func parse(_ text: String) -> (answer: String, versions: [String])
//       }
//   }
//
// Everything else goes through what exists today: the composer's keys, `receive`, effects, `choices`, `highlighted`,
// `chatRounds`, `oneAtRows`; the panel presenter's rows, highlight and footer; `QuestionHistory`'s file; `OneAt.actions`
// (the spec's "OneAt.rows": the function behind one @'s rows).
//
// Assumptions, where the spec leaves a choice or a test needs a convention:
// 1. The block (spec point 1, "for example a fenced block tagged drafts with one version per item"): a line "```drafts",
//    the versions separated by a line that is exactly "---" (a version may span lines and paragraphs), a closing line
//    "```". The composer is given the model's raw text, block included, and does the parsing itself.
// 2. No row highlighted (the "continue" line selected) is the panel's `PanelModel.highlighted == nil`, which exists
//    today. A row highlighted: the panel highlights a row, it shows the composer's highlighted choice
//    (`Composer.highlighted` into `Composer.choices`), and ⇧⏎ inserts exactly that choice's text.
// 3. Answers are compared with surrounding whitespace trimmed; versions exactly (they are inserted as they are).
// 4. Malformed (never closed, no version in it, another tag): no versions. A finished answer whose block is never
//    closed, or tagged otherwise, is shown whole, as today ("Without a valid block, the round behaves exactly as
//    today"). While an answer streams in, from the complete "```drafts" line on nothing of the block shows in the
//    answer, no fence shows in the panel, and no half version can be picked.
// 5. Saved questions keep each round's answer as shown (the block stripped) and its versions; how they are stored is
//    the implementer's: tested by writing the file, loading it, and picking the entry under "@question ".
// 6. A saved conversation shown again follows the same selection rules as a fresh answer (the line selected).
// 7. ⇧⏎ with a follow-up half typed inserts what ⇧⏎ on the empty line would: version 1, else the latest answer.
// 8. Which row ↑ or ↓ lands on first, and how earlier rounds are reached, are the implementer's: these tests only
//    require that a version is then highlighted and that ⇧⏎ inserts exactly that row.
// 9. Footer (point 6): with three versions offered the English footer is exactly "⏎ send · ⇧⏎ insert · 1–3 pick · Esc
//    close" (n = the rows offered); the Chinese one is short and names the same keys, its words not pinned.
struct QuestionDraftsAcceptanceTests {
    let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")
    let shiftReturn = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .shift)
    let commandReturn = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .command)

    /// ⌥ and a digit, by the digit key (what it types is the layout's: "¡" for ⌥1 on U.S.).
    func option(_ digit: Int) -> KeyEvent {
        let codes: [UInt16] = [0x1D, 0x12, 0x13, 0x14, 0x15, 0x17, 0x16, 0x1A, 0x1C, 0x19]
        return KeyEvent(keyCode: codes[digit], characters: "¡", charactersIgnoringModifiers: String(digit), modifiers: .option)
    }

    // MARK: - Fixtures

    static let question = "reply to bob that friday works"
    static let reply = "Here are a few ways to say it."
    static let versions = ["Hi Bob,\n\nThanks for the update. Friday works for me.\n\nBest,\nAnn",
                           "Thanks, Bob. Friday is fine.",
                           "Friday works. Thanks!"]
    static func block(_ versions: [String]) -> String { "```drafts\n" + versions.joined(separator: "\n---\n") + "\n```" }
    /// What the model sends for writing: the answer, then the drafts block.
    static let drafted = reply + "\n\n" + block(versions) + "\n"
    /// A later round's versions.
    static let formalAnswer = "Two formal ones."
    static let formal = ["Dear Bob, Friday suits me well. Kind regards, Ann", "Dear Bob, Friday is convenient. Regards, Ann"]
    static let draftedFormal = formalAnswer + "\n" + block(formal)
    /// What the model sends for a question: no block.
    static let plain = "Rust is a systems programming language."
    /// A plain question's answer with an ordinary code block, a "---" inside it and a rule: never versions.
    static let codeAnswer = """
    Use `git reset`:

    ```bash
    git reset --soft HEAD~1
    ---
    git status
    ```

    ---

    The word drafts in prose, or `drafts` in code, means nothing here.
    """

    // MARK: - Helpers

    func type(_ s: String, _ c: Composer) {
        for ch in s { _ = c.handleKeyDown(ch == " " ? spaceKey : k(String(ch))) }
    }

    func answer(_ text: String, complete: Bool = true) -> ConversionResult {
        ConversionResult(versions: [CandidateLine(text, isComplete: complete)])
    }

    func started(_ effects: [Composer.Effect]) -> (Refinement, Int)? {
        effects.lazy.compactMap { if case let .startRefine(r, id) = $0 { return (r, id) } else { return nil } }.first
    }

    func remembered(_ effects: [Composer.Effect]) -> [QuestionHistory.Entry] {
        effects.compactMap { if case let .rememberQuestion(entry) = $0 { return entry } else { return nil } }
    }

    func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    func panel(_ c: Composer, _ language: String = "en") -> PanelModel {
        PanelPresenter(config: .default, language: language).model(for: c)
    }

    /// The "continue" line is selected: the panel highlights no row.
    func onTheLine(_ c: Composer) -> Bool { panel(c).highlighted == nil }

    /// The row highlighted, as the text ⇧⏎ would insert: the panel highlights a row and it shows the composer's
    /// highlighted choice. Nil: none (the line is selected).
    func highlightedRow(_ c: Composer) -> String? {
        let model = panel(c)
        guard let row = model.highlighted, model.rows.indices.contains(row), c.choices.indices.contains(c.highlighted) else {
            return nil
        }
        let text = c.choices[c.highlighted].text
        return model.rows[row].text.contains(String(text.prefix { !$0.isNewline })) ? text : nil
    }

    /// "@question <question>" ⏎ in English, not answered yet (request 1).
    func asking(rounds: Int = 5, remember: Bool = false,
                handoff: [ChatHandoff.Destination] = [.claudeCode, .claudeWeb, .chatgpt, .copy]) -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.questionRounds = rounds
        c.handoffChoices = handoff
        c.remembersQuestions = remember
        c.now = { Date(timeIntervalSince1970: 7) }
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        type(Self.question, c)
        #expect(c.handleKeyDown(enterKey).effects.first == .startCommand(.question, input: Self.question, id: 1))
        return c
    }

    /// Asked and answered with `text` (the model's raw text).
    func asked(_ text: String = drafted, rounds: Int = 5) -> Composer {
        let c = asking(rounds: rounds)
        _ = c.receive(answer(text), isFinal: true, id: 1)
        #expect(c.isQuestionChat && c.phase == .choosing)
        return c
    }

    /// Types `question` on the line, asks it with ⏎, and answers it with `text`: the answer's effects.
    @discardableResult
    func followUp(_ c: Composer, _ question: String, answer text: String) -> [Composer.Effect] {
        type(question, c)
        let run = started(c.handleKeyDown(enterKey).effects)
        #expect(run?.0.turns.last?.instruction == question)
        return run.map { c.receive(answer(text), isFinal: true, id: $0.1) } ?? []
    }

    /// `entries` written to a questions file and read back.
    func throughTheFile(_ entries: [QuestionHistory.Entry]) throws -> QuestionHistory {
        let folder = TestScratch.temporary("question-drafts-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("recent-questions.json")
        var history = QuestionHistory()
        for entry in entries.reversed() { history.record(entry) }
        try history.write(to: url)
        let back = QuestionHistory.load(from: url)
        #expect(back == history)
        return back
    }

    /// "@question " with nothing after it, `history` the recent questions (kept: the setting on); the first picked with 1.
    func savedPicked(_ history: QuestionHistory) -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.questionRounds = 5
        c.remembersQuestions = true
        c.questionHistory = history
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        _ = c.handleKeyDown(k("1"))
        #expect(c.showsSavedAnswer && c.isQuestionChat)
        return c
    }

    // MARK: - Parsing (point 1)

    @Test func aValidBlockIsParsedAndStripped() {
        let parsed = QuestionChat.Drafts.parse(Self.drafted)
        #expect(trimmed(parsed.answer) == Self.reply)
        #expect(parsed.versions == Self.versions)
        // Two versions in Chinese, nothing before the block.
        let zh = QuestionChat.Drafts.parse(Self.block(["周五可以，谢谢！", "好的，周五见。"]))
        #expect(zh.versions == ["周五可以，谢谢！", "好的，周五见。"] && trimmed(zh.answer).isEmpty)
    }

    @Test func noBlockIsTheAnswerAsToday() {
        for text in [Self.plain, ""] {
            let parsed = QuestionChat.Drafts.parse(text)
            #expect(parsed.answer == text && parsed.versions.isEmpty)
        }
        // In the conversation: the round's answer is the row, as today.
        let c = asked(Self.plain)
        #expect(c.chatRounds == [QuestionChat.Round(question: Self.question, answer: Self.plain)])
        #expect(c.choices.map(\.text) == [Self.plain] && c.choices.map(\.label) == ["1"])
    }

    @Test func aMalformedBlockLeavesTheRoundAsToday() {
        let unclosed = Self.reply + "\n\n```drafts\n" + Self.versions.joined(separator: "\n---\n")
        let empty = [Self.reply + "\n\n```drafts\n```", Self.reply + "\n\n```drafts\n---\n\n---\n```"]
        let otherTag = [Self.reply + "\n\n```draft\nA\n---\nB\n```", Self.reply + "\n\n```json\n[\"A\", \"B\"]\n```"]
        for text in [unclosed] + empty + otherTag {
            let parsed = QuestionChat.Drafts.parse(text)
            #expect(parsed.versions.isEmpty, "\(text.debugDescription)")
            #expect(parsed.answer.contains(Self.reply), "\(text.debugDescription)")
        }
        // Never closed, or not drafts: the text is shown whole, as today.
        for text in [unclosed] + otherTag {
            #expect(QuestionChat.Drafts.parse(text).answer == text, "\(text.debugDescription)")
            let c = asked(text)
            #expect(c.chatRounds.last?.answer == text && c.choices.map(\.text) == [text], "\(text.debugDescription)")
        }
    }

    @Test func aBlockInAPlainQuestionsAnswerIsNeverVersions() {
        let parsed = QuestionChat.Drafts.parse(Self.codeAnswer)
        #expect(parsed.versions.isEmpty && parsed.answer == Self.codeAnswer)
        let c = asked(Self.codeAnswer)
        #expect(c.chatRounds.last?.answer == Self.codeAnswer && c.choices.map(\.text) == [Self.codeAnswer])
        #expect(commits(c.handleKeyDown(shiftReturn)) == [Self.codeAnswer])
    }

    @Test func everyStreamedPrefixParsesToAllTheVersionsOrNone() {
        let text = Self.drafted
        var end = text.startIndex
        while end < text.endIndex {
            let versions = QuestionChat.Drafts.parse(String(text[..<end])).versions
            #expect(versions.isEmpty || versions == Self.versions, "\(String(text[..<end]).debugDescription)")
            end = text.index(after: end)
        }
        #expect(QuestionChat.Drafts.parse(text).versions == Self.versions)
    }

    @Test func aBlockStreamedInChunksIsNeverShownHalfAndArrivesWhole() throws {
        let c = asking()
        let text = Self.drafted
        let tagLine = try #require(text.range(of: "```drafts\n")).upperBound
        let closing = try #require(text.range(of: "\n```", options: .backwards)).lowerBound
        // Every chunk boundary a provider may stream: each character.
        var end = text.index(after: text.startIndex)
        while end < text.endIndex {
            let prefix = String(text[..<end])
            _ = c.receive(answer(prefix, complete: false), isFinal: false, id: 1)
            #expect(c.isQuestionChat, "\(prefix.debugDescription)")
            // Never a half version to pick.
            let pickable = c.choices.filter(Composer.picks).map(\.text)
            #expect(pickable.allSatisfy(Self.versions.contains), "\(prefix.debugDescription): \(pickable)")
            if end >= tagLine {
                // Once the "```drafts" line is in, nothing of the block is the answer, and no fence is in the panel.
                #expect(trimmed(c.chatRounds.last?.answer ?? "") == Self.reply, "\(prefix.debugDescription)")
                #expect(!panel(c).rows.contains { $0.text.contains("```") }, "\(prefix.debugDescription)")
            }
            if end >= tagLine, end <= closing {
                // While the block comes in, ⇧⏎ inserts nothing and the conversation stays.
                #expect(commits(c.handleKeyDown(shiftReturn)).isEmpty && c.isQuestionChat, "\(prefix.debugDescription)")
            }
            end = text.index(after: end)
        }
        _ = c.receive(answer(text), isFinal: true, id: 1)
        #expect(c.phase == .choosing && trimmed(c.chatRounds.last?.answer ?? "") == Self.reply)
        #expect(c.choices.map(\.text) == Self.versions && c.choices.allSatisfy(\.isComplete))
        #expect(onTheLine(c))
    }

    // MARK: - Rows (point 2)

    @Test func theLatestRoundsVersionsAreTheRows() {
        let c = asked()
        #expect(c.chatRounds.map(\.question) == [Self.question])
        #expect(c.chatRounds.map { trimmed($0.answer) } == [Self.reply])
        #expect(c.choices.map(\.text) == Self.versions && c.choices.map(\.label) == ["1", "2", "3"])
        #expect(c.choices.allSatisfy(Composer.picks))
        // The panel shows the answer and the versions, never the block.
        let rows = panel(c).rows.map(\.text)
        #expect(rows.contains { $0.contains(Self.reply) } && !rows.contains { $0.contains("```") }, "\(rows)")
        #expect(Self.versions.dropFirst().allSatisfy { version in rows.contains { $0.contains(version) } }, "\(rows)")
        // A later round with versions: its versions are the rows; the earlier answer stays visible as history.
        followUp(c, "more formal", answer: Self.draftedFormal)
        #expect(c.chatRounds.map { trimmed($0.answer) } == [Self.reply, Self.formalAnswer])
        #expect(c.choices.map(\.text) == Self.formal && c.choices.map(\.label) == ["1", "2"])
        let later = panel(c).rows.map(\.text)
        #expect(later.contains { $0.contains(Self.reply) } && later.contains { $0.contains(Self.formalAnswer) }, "\(later)")
        #expect(!later.contains { $0.contains("```") }, "\(later)")
    }

    @Test func withoutVersionsInTheLatestRoundTheRowsAreAsToday() {
        let c = asked()
        followUp(c, "what day is it", answer: "Thursday.")
        #expect(c.chatRounds.map { trimmed($0.answer) } == [Self.reply, "Thursday."])
        // Every round's answer, numbered, the latest last (today's rows).
        #expect(c.choices.last?.text == "Thursday." && c.choices.filter { $0.text == "Thursday." }.count == 1)
        #expect(c.choices.map(\.label) == (1...c.choices.count).map(String.init))
        #expect(onTheLine(c))
    }

    // MARK: - The continue line is selected by default (point 3)

    @Test func afterAnAnswerTheContinueLineIsSelected() {
        for text in [Self.drafted, Self.plain] {
            let c = asked(text)
            #expect(onTheLine(c), "\(text)")
            // Typing goes to the line, inserts nothing, and ⏎ asks it.
            var effects: [Composer.Effect] = []
            for ch in "make it shorter" { effects += c.handleKeyDown(ch == " " ? spaceKey : k(String(ch))).effects }
            #expect(commits(effects).isEmpty && c.refineText == "make it shorter" && onTheLine(c))
            let run = started(c.handleKeyDown(enterKey).effects)
            #expect(run?.0.turns.last?.instruction == "make it shorter")
            #expect(c.isQuestionChat && c.chatRound == 2)
            // The next answer: the line again.
            _ = c.receive(answer(Self.draftedFormal), isFinal: true, id: run?.1 ?? 0)
            #expect(c.choices.map(\.text) == Self.formal && onTheLine(c))
        }
    }

    @Test func typingNeverInserts() {
        for text in [Self.drafted, Self.plain] {
            let c = asked(text)
            // Space and ⏎ on the empty line: nothing inserted, nothing asked, the conversation stays.
            var effects = c.handleKeyDown(spaceKey).effects + c.handleKeyDown(enterKey).effects
            #expect(commits(effects).isEmpty && started(effects) == nil && c.isQuestionChat && onTheLine(c), "\(text)")
            // Letters, a space, a digit after text, punctuation: all on the line.
            for ch in "ok, in 2 days" { effects += c.handleKeyDown(ch == " " ? spaceKey : k(String(ch))).effects }
            #expect(commits(effects).isEmpty && c.refineText == "ok, in 2 days" && c.isQuestionChat && onTheLine(c), "\(text)")
        }
    }

    @Test func arrowsMoveIntoTheRowsAndShiftReturnInsertsTheRowHighlighted() {
        for arrow in [downKey, upKey] {
            let c = asked()
            #expect(commits(c.handleKeyDown(arrow)).isEmpty && c.isQuestionChat)
            let row = highlightedRow(c)
            #expect(row.map(Self.versions.contains) == true, "\(String(describing: row))")
            #expect(commits(c.handleKeyDown(shiftReturn)) == [row].compactMap { $0 } && c.phase == .idle)
        }
        // Moving among the rows: ⇧⏎ inserts the one highlighted, whichever it is.
        var moved = 0
        for arrow in [downKey, upKey] {
            let c = asked()
            _ = c.handleKeyDown(downKey)
            let first = highlightedRow(c)
            _ = c.handleKeyDown(arrow)
            guard let row = highlightedRow(c), row != first else { continue }
            moved += 1
            #expect(Self.versions.contains(row))
            #expect(commits(c.handleKeyDown(shiftReturn)) == [row])
        }
        #expect(moved > 0, "↑ or ↓ moves from one version to another")
    }

    @Test func escOnARowGoesBackToTheLineAndEscOnTheLineCloses() {
        let c = asked()
        _ = c.handleKeyDown(downKey)
        #expect(highlightedRow(c) != nil)
        let back = c.handleKeyDown(escKey).effects
        #expect(commits(back).isEmpty && c.isQuestionChat && onTheLine(c))
        // On the line, Esc closes as today, leaving nothing in the field.
        let closed = c.handleKeyDown(escKey).effects
        #expect(commits(closed).isEmpty && c.phase == .idle && !c.isLevelTwo)
    }

    @Test func aLetterOnARowGoesBackToTheLineAndIsTyped() {
        let c = asked()
        _ = c.handleKeyDown(upKey)
        #expect(highlightedRow(c) != nil)
        let effects = c.handleKeyDown(k("s")).effects
        #expect(commits(effects).isEmpty && c.refineText == "s" && c.isQuestionChat && onTheLine(c))
    }

    // MARK: - ⇧⏎ inserts the latest content (point 4)

    @Test func shiftReturnOnTheEmptyLineInsertsVersionOne() {
        let c = asked()
        #expect(onTheLine(c) && c.refineText.isEmpty)
        #expect(commits(c.handleKeyDown(shiftReturn)) == [Self.versions[0]] && c.phase == .idle)
        // After a later round with versions: that round's version 1.
        let d = asked()
        followUp(d, "more formal", answer: Self.draftedFormal)
        #expect(onTheLine(d))
        #expect(commits(d.handleKeyDown(shiftReturn)) == [Self.formal[0]] && d.phase == .idle)
    }

    @Test func shiftReturnOnTheEmptyLineWithoutVersionsInsertsTheLatestAnswer() {
        let c = asked(Self.plain)
        #expect(commits(c.handleKeyDown(shiftReturn)) == [Self.plain] && c.phase == .idle)
        // The latest round has none, an earlier one had: the latest answer.
        let d = asked()
        followUp(d, "what day is it", answer: "Thursday.")
        #expect(onTheLine(d))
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
            #expect(commits(c.handleKeyDown(k(digit))) == [version] && c.phase == .idle, "\(digit)")
        }
        // With a row highlighted too.
        let c = asked()
        _ = c.handleKeyDown(downKey)
        #expect(commits(c.handleKeyDown(k("2"))) == [Self.versions[1]])
        // A later round's versions.
        let d = asked()
        followUp(d, "more formal", answer: Self.draftedFormal)
        #expect(commits(d.handleKeyDown(k("2"))) == [Self.formal[1]])
        // Without versions: the round's answer, as today.
        let e = asked(Self.plain)
        #expect(commits(e.handleKeyDown(k("1"))) == [Self.plain])
    }

    @Test func aDigitWithTextTypedIsPartOfTheQuestion() {
        let c = asked()
        type("in 2", c)
        #expect(c.refineText == "in 2" && c.isQuestionChat && onTheLine(c))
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
        let en = panel(c, "en").footer
        #expect(en == "⏎ send · ⇧⏎ insert · 1–3 pick · Esc close", "\(en)")
        let zh = panel(c, "zh-Hans").footer
        let chinese = zh.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
        #expect(chinese && zh != en && zh.contains("⇧⏎") && zh.contains("1–3") && zh.contains("Esc"), "\(zh)")
        #expect(zh.replacingOccurrences(of: "⇧⏎", with: "").contains("⏎"), "\(zh)")
    }

    // MARK: - Saved questions (point 7)

    @Test func aRoundsVersionsAreSavedAndShowTheSameRows() throws {
        let c = asking(remember: true)
        let entry = try #require(remembered(c.receive(answer(Self.drafted), isFinal: true, id: 1)).first)
        #expect(c.questionHistory.entries.first == entry)
        #expect(entry.question == Self.question && entry.thread.map { trimmed($0.answer) } == [Self.reply])
        let d = savedPicked(try throughTheFile([entry]))
        #expect(d.chatRounds.map { trimmed($0.answer) } == [Self.reply])
        #expect(d.choices.map(\.text) == Self.versions && d.choices.map(\.label) == ["1", "2", "3"])
        #expect(onTheLine(d))
        #expect(commits(d.handleKeyDown(shiftReturn)) == [Self.versions[0]])
    }

    @Test func aSavedConversationShowsItsLatestRoundsVersions() throws {
        let c = asking(remember: true)
        _ = c.receive(answer(Self.drafted), isFinal: true, id: 1)
        let entry = try #require(remembered(followUp(c, "more formal", answer: Self.draftedFormal)).first)
        #expect(c.questionHistory.entries.first == entry)
        #expect(entry.thread.map(\.question) == [Self.question, "more formal"])
        #expect(entry.thread.map { trimmed($0.answer) } == [Self.reply, Self.formalAnswer])
        let d = savedPicked(try throughTheFile([entry]))
        #expect(d.chatRounds.map { trimmed($0.answer) } == [Self.reply, Self.formalAnswer])
        #expect(d.choices.map(\.text) == Self.formal && onTheLine(d))
        #expect(commits(d.handleKeyDown(k("2"))) == [Self.formal[1]])
    }

    @Test func anOldEntryWithoutVersionsLoadsAsToday() throws {
        let old = #"""
        {"entries":[
          {"question":"q","answer":"a","date":"2026-10-01T10:00:00Z"},
          {"question":"r","answer":"c","date":"2026-10-01T09:00:00Z",
           "rounds":[{"question":"r","answer":"b"},{"question":"and?","answer":"c"}]}
        ]}
        """#
        let folder = TestScratch.temporary("question-drafts-old-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("recent-questions.json")
        try Data(old.utf8).write(to: url)
        let loaded = QuestionHistory.load(from: url)
        #expect(loaded.entries.count == 2)
        #expect(loaded.entries.first?.thread == [QuestionChat.Round(question: "q", answer: "a")])
        #expect(loaded.entries.last?.thread == [QuestionChat.Round(question: "r", answer: "b"),
                                                QuestionChat.Round(question: "and?", answer: "c")])
        // Shown again: the answer is the row, ⇧⏎ inserts it, as today.
        let c = savedPicked(loaded)
        #expect(c.choices.map(\.text) == ["a"] && commits(c.handleKeyDown(shiftReturn)) == ["a"])
        // An old conversation: every round's answer, the latest inserted.
        let d = savedPicked(QuestionHistory(entries: Array(loaded.entries.dropFirst())))
        #expect(d.chatRounds.map(\.answer) == ["b", "c"] && d.choices.map(\.text) == ["b", "c"])
        #expect(commits(d.handleKeyDown(shiftReturn)) == ["c"])
    }

    // MARK: - Unchanged: handoff and the round limit (point 8)

    @Test func handoffAndTheRoundLimitAreUnchanged() {
        // ⌘⏎ at round 1, versions offered: where it can go on is shown; ⌥4 copies the conversation, inserting nothing.
        let c = asked()
        #expect(c.handleKeyDown(commandReturn).effects == [.showPanel] && c.showsHandoff && !c.chatAtLimit)
        let copied = c.handleKeyDown(option(4)).effects
        #expect(copied.contains(.notice(c.chatMessages.copiedConversation)) && commits(copied).isEmpty && c.phase == .idle)
        // Two rounds allowed: the second answer (versions offered) is the last. A question typed then isn't asked; it
        // goes with the hand-off, ⌥1 (Claude Code) going on there.
        let d = asked(rounds: 2)
        followUp(d, "more formal", answer: Self.draftedFormal)
        #expect(d.chatAtLimit && d.showsHandoff && d.chatRound == 2)
        type("go deeper", d)
        #expect(d.handleKeyDown(enterKey).effects == [.showPanel] && d.showsHandoff && d.chatRound == 2)
        #expect(d.refineText == "go deeper")
        let effects = d.handleKeyDown(option(1)).effects
        let prompt = effects.compactMap { if case let .continueInClaudeCode(p) = $0 { return p } else { return nil } }.first ?? ""
        #expect(prompt.hasPrefix("**Q:** " + Self.question) && prompt.contains("**Q:** more formal"), "\(prompt)")
        #expect(prompt.hasSuffix("Let's continue this discussion.\n\ngo deeper"), "\(prompt)")
        #expect(started(effects) == nil && commits(effects).isEmpty && effects.contains(.hidePanel) && d.phase == .idle)
        // Through the Claude session there is no last round.
        let e = asked(rounds: 2)
        followUp(e, "more formal", answer: Self.draftedFormal)
        e.questionSession = true
        #expect(!e.chatAtLimit)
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
        // Sentences in the main language (today: Improve first), and in another (today: Translate first).
        for text in ["这家店的菜很好吃", "这个方案我觉得还可以再改改", "thank you for the gift", "please send me the report"] {
            let rows = OneAt.actions(input(text))
            #expect(rows.first == .write(.question), "\(text): \(ids(rows))")
            let next = Set(ids(Array(rows.dropFirst().prefix(2))))
            #expect(next == ["write:translate", "write:improve"], "\(text): \(ids(rows))")
            #expect(rows.filter { $0 == .write(.question) }.count == 1, "\(text): \(ids(rows))")
        }
        let other = OneAt.actions(input("thank you for the gift"))
        #expect(Array(other.prefix(3)) == [.write(.question), .write(.translate), .write(.improve)], "\(ids(other))")
        // A question: Ask AI first, as before.
        #expect(OneAt.actions(input("how do I undo a commit")).first == .write(.question))
        // No AI here: no Ask AI row at all.
        #expect(!OneAt.actions(input("这家店的菜很好吃", noAI: true)).contains(.write(.question)))
    }

    @Test func returnOnFreeTextAsksAndOpensTheConversation() {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.remembersQuestions = false
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type("thank you for the gift", c)
        #expect(c.oneAtRows.first == .write(.question), "\(ids(c.oneAtRows))")
        let effects = c.handleKeyDown(enterKey).effects
        let asked = effects.lazy.compactMap {
            if case let .startCommand(command, input, id) = $0 { return (command, input, id) } else { return nil }
        }.first
        #expect(asked?.0 == .question && asked?.1 == "thank you for the gift", "\(effects)")
        _ = c.receive(answer(Self.drafted), isFinal: true, id: asked?.2 ?? 0)
        #expect(c.isQuestionChat && c.choices.map(\.text) == Self.versions && onTheLine(c))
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
        // A folder (known at once).
        let documents = SearchResult(name: "Documents", path: "/Users/me/Documents", isFolder: true)
        let folder = OneAt.actions(input("documents", instant: { $0.lowercased().hasPrefix("doc") ? [documents] : [] }))
        #expect(folder.first == .open(documents), "\(ids(folder))")
        // A reminder time.
        var due = DateComponents()
        (due.year, due.month, due.day, due.hour, due.minute) = (2026, 12, 11, 15, 0)
        let draft = ReminderDraft(title: "开会", due: due, hasTime: true)
        let reminder = OneAt.actions(input("明天下午3点开会", reminder: { _ in draft }))
        #expect(reminder.first == .reminder(draft), "\(ids(reminder))")
    }

    @Test func withASelectionTheOrderStays() {
        // Nothing typed: today's order (Translate or Improve by the text, the writing actions, Ask AI last).
        #expect(ids(OneAt.actions(input("", selection: "The report looks good")))
                == ["write:translate", "write:improve", "write:question"])
        #expect(ids(OneAt.actions(input("", selection: "这份报告写得不错")))
                == ["write:improve", "write:translate", "write:question"])
        // An instruction typed: Edit first.
        #expect(OneAt.actions(input("改正式一点", selection: "明天见")).first == .edit)
    }
}
