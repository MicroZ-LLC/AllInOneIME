import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for "@question conversation: pickable drafts (0.7.8)", written from the spec alone by a separate
// agent (AGENTS.md rule 11): the implementer never edits this file; if a test looks wrong, say so in the PR. Offline
// (rule 12): no provider is called; the model's text is handed to the composer as the converter hands it
// (`Composer.receive`, streamed as `CandidateLine`s not complete, then final).
//
// The new names these tests use: the first agreed with the implementer, the others the implementer's (round 3):
//
//   extension QuestionChat {
//       public enum Drafts {
//           /// An answer's text split into the text to show (`answer`: the block stripped) and the versions offered
//           /// for insertion (`versions`: empty when there is no valid block).
//           public static func parse(_ text: String) -> (answer: String, versions: [String])
//       }
//       /// A request fitted to the context: Apple's on-device model's of `appleContextSize`, or the provider's.
//       public static func fit(_ request: ConverseRequest, provider: Provider, appleContextSize: Int, maxTokens: Int)
//           -> (request: ConverseRequest, shortened: Bool)
//   }
//   struct PanelModel {
//       /// Set for an @question conversation (point 10): the panel drawn as the conversation, `title` (the AI's name
//       /// and the round) above it, its continue line (`placeholder`, what is typed in `input`) the last line above the
//       /// footer; `inserts` the row ⇧⏎ would insert, the one row with the tag `insertKey`.
//       public var chat: Chat?
//   }
//   struct PanelModel.Row {
//       /// An earlier round's version, drawn on one line (point 10).
//       public var compact: Bool
//   }
//
// Their types are read loosely where they weren't given: `title`, `placeholder` and `insertKey` by their text
// (`String(describing:)`), `inserts` as a row of `rows` (an `Int`, optional or not), `compact` compared with `true`.
// Everything else goes through what exists today: the composer's keys, `receive`, effects, `choices`, `highlighted`,
// `chatRounds`, `chatRound`, `showsHandoff`, `oneAtRows`; the panel presenter's rows, highlight, input line and footer;
// `QuestionHistory`'s file; `Config`'s decoding and `Config.load`; `QuestionChat.request`; `OneAt.actions` (the spec's
// "OneAt.rows": the function behind one @'s rows). Nothing here sets a round limit: there is none (point 8), so
// `Config.questionRounds`, `Composer.questionRounds` and `chatAtLimit` aren't used.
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
// 9. Footer (point 6): with three versions offered the English footer is exactly "⏎ ask · ⇧⏎ insert · 1–3 pick · Esc
//    close" (n = the rows offered; "ask", not "send": owner, 0.7.8); the Chinese one is short and names the same keys, its words not pinned.
// 10. The round label (points 8 and 10, "Claude · 第 N 轮") is the conversation's title (`PanelModel.Chat.title`):
//    the AI's name as Settings name its model (the default config's is "Claude Haiku 4.5", so it says "Claude"; Gemini's
//    "Gemini …") and, in Chinese, "第 N 轮" (spaces around N or not), in English N; N the round of the latest answer.
//    Never "N/M", there, in the header or on the input line.
// 11. A conversation too long for the context (point 8) is fitted by `QuestionChat.fit(_:provider:appleContextSize:
//    maxTokens:)` for the on-device model (`.apple`), whose context size it is given: the seam that shows a request's
//    messages for a given context size, as `QuestionChat.fit(_:contextSize:maxTokens:)` was before 0.7.8. It keeps
//    today's estimate (`AppleModel.estimatedTokens`) and room for the answer (`min(maxTokens, AppleModel.answerRoom,
//    contextSize / 3)`), and shortens answers' middles first as today; then whole rounds go from the second on, never the
//    first question (nor its answer, shortened or not: the turns still alternate user, assistant, as Bedrock's API
//    requires, "rather than failing"); the latest rounds that fit stay, in order, and the last question goes whole.
// 12. Earlier rounds stay in the panel model (point 10, the owner's final "按照这个做": nothing folds): each earlier
//    question, answer and version a row of its own; an earlier round's versions dimmed as earlier rounds' rows are today
//    (`Row.Kind.original`: no new name says dimmed) and compact (one line: the row's `compact`); the latest round's
//    versions not dimmed. A row is told by its text's start (a version's first line, its first 20 characters), as a
//    compact row may shorten the rest. Only the current round is in view: the shell's, not tested here (`transcript`
//    stays true).
// 13. The continue line's placeholder says 「接着问」 in Chinese (owner, 0.7.8; was 「继续说」) (`PanelModel.Chat.placeholder`), its English not pinned.
// 14. Only the latest round's versions carry a number ("1"…"n": digits pick only them). ↑ from its version 1 highlights an
//    earlier round's version (the nearest above, not pinned which) and ↑ again reaches each of them; ↓ comes back. The
//    ⇧⏎ tag (`Chat.inserts`, its text `Chat.insertKey` naming "⇧⏎") is on the row highlighted, or with none, on the
//    row ⇧⏎ on the line inserts (assumption 7 with text typed).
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

    func panel(_ c: Composer, _ language: String = "en", config: Config = .default) -> PanelModel {
        PanelPresenter(config: config, language: language, terms: .mac).model(for: c)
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
    func asking(remember: Bool = false, handoff: [ChatHandoff.Destination] = [.claudeCode, .claudeWeb, .chatgpt, .copy]) -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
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
    func asked(_ text: String = drafted) -> Composer {
        let c = asking()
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

    @Test(MacTerms()) func theFooterSaysAskInsertPickClose() {
        let c = asked()
        let en = panel(c, "en").footer
        // "ask", not "send", which reads as sending the app's message (owner, 0.7.8).
        #expect(en == "⏎ ask · ⇧⏎ insert · 1–3 pick · Esc close", "\(en)")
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

    // MARK: - Unchanged: handoff, on ⌘⏎ only (points 8 and 9)

    @Test func handoffIsUnchangedAndComesOnlyWithCommandReturn() {
        // ⌘⏎ at round 1, versions offered: where it can go on is shown; ⌥4 copies the conversation, inserting nothing.
        let c = asked()
        #expect(!c.showsHandoff && panel(c).handoff == nil)
        #expect(c.handleKeyDown(commandReturn).effects == [.showPanel] && c.showsHandoff && panel(c).handoff != nil)
        let copied = c.handleKeyDown(option(4)).effects
        #expect(copied.contains(.notice(c.chatMessages.copiedConversation)) && commits(copied).isEmpty && c.phase == .idle)
        // Round 2 (versions offered): no offer by itself. A question typed, then ⌘⏎: it goes with the hand-off, ⌥1
        // (Claude Code) going on there.
        let d = asked()
        followUp(d, "more formal", answer: Self.draftedFormal)
        #expect(!d.showsHandoff && d.chatRound == 2)
        type("go deeper", d)
        #expect(!d.showsHandoff)
        #expect(d.handleKeyDown(commandReturn).effects == [.showPanel] && d.showsHandoff && d.chatRound == 2)
        #expect(d.refineText == "go deeper")
        let effects = d.handleKeyDown(option(1)).effects
        let prompt = effects.compactMap { if case let .continueInClaudeCode(p) = $0 { return p } else { return nil } }.first ?? ""
        #expect(prompt.hasPrefix("**Q:** " + Self.question) && prompt.contains("**Q:** more formal"), "\(prompt)")
        #expect(prompt.hasSuffix("Let's continue this discussion.\n\ngo deeper"), "\(prompt)")
        #expect(started(effects) == nil && commits(effects).isEmpty && effects.contains(.hidePanel) && d.phase == .idle)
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

    // MARK: - No round limit (point 8)

    /// Rounds `2…count` asked after `c`'s first, answered in turn with versions and without.
    func converse(_ c: Composer, to count: Int) {
        for n in stride(from: 2, through: count, by: 1) {
            let effects = followUp(c, "question \(n)", answer: n.isMultiple(of: 2) ? Self.draftedFormal : Self.plain)
            #expect(commits(effects).isEmpty && c.chatRound == n && c.phase == .choosing, "round \(n)")
            #expect(!c.showsHandoff && panel(c).handoff == nil, "round \(n): offered to go on elsewhere")
        }
    }

    @Test func manyRoundsWithAPlainProviderNeverOfferToGoOnElsewhere() {
        let c = asked()
        #expect(!c.questionSession)
        converse(c, to: 12)
        #expect(c.chatRounds.count == 12 && onTheLine(c))
        // A 13th question is asked as any other, with the 12 rounds before it.
        type("one more", c)
        let run = started(c.handleKeyDown(enterKey).effects)
        #expect(run?.0.turns.count == 12 && run?.0.turns.last?.instruction == "one more")
        _ = c.receive(answer(Self.drafted), isFinal: true, id: run?.1 ?? 0)
        #expect(c.chatRound == 13 && !c.showsHandoff && c.choices.map(\.text) == Self.versions && onTheLine(c))
        // Where it can go on: ⌘⏎, and only then.
        #expect(c.handleKeyDown(commandReturn).effects == [.showPanel] && c.showsHandoff && panel(c).handoff != nil)
    }

    @Test func anOldConfigWithQuestionRoundsStillLoads() throws {
        let folder = TestScratch.temporary("question-drafts-config-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("config.json")
        for rounds in [2, 3, 5, 10] {
            let json = #"{"questionRounds": \#(rounds), "rememberQuestions": false, "maxTokens": 1234, "questionContinueIn": ["chatgpt", "copy"]}"#
            try Data(json.utf8).write(to: url)
            let config = try Config.load(from: url)
            #expect(!config.rememberQuestions && config.maxTokens == 1234 && config.questionContinueIn == [.chatgpt, .copy],
                    "questionRounds \(rounds)")
        }
    }

    // MARK: - The request when the conversation is too long (point 8)

    /// The text of a request's message.
    func messageText(_ message: ConverseRequest.Message) -> String { message.content.map(\.text).joined() }

    /// 12 rounds whose later questions are long (questions are never shortened) and whose answers are long.
    static let longRounds: [QuestionChat.Round] = (1...12).map { n in
        let question = n == 1 ? "Question 1: help me write to Bob about Friday."
            : "Question \(n): " + String(repeating: "Please also take this detail into account. ", count: 70) + "End \(n)?"
        let answer = "Start of answer \(n). " + String(repeating: "Some words of the answer. ", count: 160) + "End of answer \(n)."
        return QuestionChat.Round(question: question, answer: answer)
    }

    @Test func aConversationTooLongForTheContextSendsTheFirstQuestionAndTheLatestRoundsThatFit() throws {
        let rounds = Self.longRounds
        let earlier = Array(rounds.dropLast())
        let request = QuestionChat.request(earlier, question: rounds[11].question, config: .default)
        #expect(request.messages.count == 23)
        var kept: [Int: Int] = [:]
        for contextSize in [8192, 16384] {
            let (fitted, shortened) = QuestionChat.fit(request, provider: .apple, appleContextSize: contextSize, maxTokens: 1000)
            let messages = fitted.messages
            #expect(shortened, "\(contextSize)")
            // It fits, with room for the answer.
            let room = min(1000, AppleModel.answerRoom, contextSize / 3)
            let size = AppleModel.estimatedTokens(fitted.system.map(\.text).joined(separator: "\n\n"))
                + messages.reduce(0) { $0 + AppleModel.estimatedTokens(messageText($1)) }
            #expect(size + room <= contextSize, "\(contextSize): \(size) + \(room)")
            // User, assistant, … user: the first question first, the last question last, whole.
            #expect(messages.count % 2 == 1 && messages.enumerated().allSatisfy { $0.element.role == ($0.offset.isMultiple(of: 2) ? "user" : "assistant") },
                    "\(contextSize): \(messages.map(\.role))")
            #expect(messages.first.map(messageText) == rounds[0].question, "\(contextSize): the first question went")
            #expect(messages.last.map(messageText) == rounds[11].question, "\(contextSize): the last question isn't whole")
            // The questions after the first: the latest, in order, none skipped.
            let questions = stride(from: 2, to: messages.count, by: 2).map { messageText(messages[$0]) }
            let from = 12 - questions.count
            #expect(from >= 1 && questions == rounds[from...].map(\.question), "\(contextSize): \(questions.map { $0.prefix(12) })")
            // Each answer kept is its own question's, whole or its start or end kept.
            let answered = [0] + Array(min(from, 11)..<11)
            let answers = stride(from: 1, to: messages.count, by: 2).map { messageText(messages[$0]) }
            #expect(answers.count == answered.count, "\(contextSize)")
            for (answer, round) in zip(answers, answered) {
                let whole = rounds[round].answer
                #expect(answer == whole || (answer.count < whole.count && (answer.hasPrefix("Start of answer \(round + 1).")
                                                                            || answer.hasSuffix("End of answer \(round + 1)."))),
                        "\(contextSize): answer \(round + 1)")
            }
            kept[contextSize] = questions.count
        }
        // 8K can't hold them all: rounds went from the middle, the latest kept; more context keeps at least as many.
        let small = try #require(kept[8192]), large = try #require(kept[16384])
        #expect(small >= 2 && small < 11, "8K kept \(small) of the 11 questions after the first")
        #expect(large >= small)
    }

    // MARK: - The panel (point 10)

    /// The start a row shows of `text` (a version's first line, its first 20 characters).
    func start(_ text: String) -> String { String(text.prefix { !$0.isNewline }.prefix(20)) }

    /// The rows of `model` that show `text`.
    func rows(showing text: String, in model: PanelModel) -> [Int] {
        model.rows.indices.filter { model.rows[$0].text.contains(start(text)) }
    }

    /// Which of `texts` the panel's highlighted row shows; nil: none highlighted, or another row.
    func highlighted(_ c: Composer, among texts: [String]) -> String? {
        let model = panel(c)
        guard let row = model.highlighted, model.rows.indices.contains(row) else { return nil }
        return texts.first { model.rows[row].text.contains(start($0)) }
    }

    /// The rows with the ⇧⏎ tag (`Chat.inserts`: one or none), and which of `texts` it shows.
    func tagged(_ c: Composer, among texts: [String]) -> (count: Int, text: String?) {
        let model = panel(c)
        guard let chat = model.chat else { return (0, nil) }
        let key = String(describing: chat.insertKey)
        #expect(key.contains("⇧⏎"), "\(key)")
        let inserts: Int? = chat.inserts
        guard let row = inserts, model.rows.indices.contains(row) else { return (0, nil) }
        return (1, texts.first { model.rows[row].text.contains(start($0)) })
    }

    /// Round 1 with versions, round 2 a plain answer, round 3 with versions.
    func threeRounds() -> Composer {
        let c = asked()
        followUp(c, "what day is it", answer: "Thursday.")
        followUp(c, "more formal", answer: Self.draftedFormal)
        return c
    }

    @Test func theContinueLineIsTheLastLineAboveTheFooter() {
        for c in [asked(), asked(Self.plain), threeRounds()] {
            for language in ["en", "zh-Hans"] {
                let model = panel(c, language)
                #expect(model.input != nil && model.chat != nil && model.handoff == nil, "\(language): \(String(describing: model.input))")
                #expect(!model.footer.isEmpty && model.highlighted == nil, "\(language)")
            }
            let chinese = panel(c, "zh-Hans").chat.map { String(describing: $0.placeholder) } ?? ""
            #expect(chinese.contains("接着问"), "\(chinese)")
            // What is typed goes on it, there.
            type("make it", c)
            let typing = panel(c)
            #expect(typing.input?.text == "make it" && typing.chat != nil && typing.highlighted == nil)
        }
    }

    @Test func exactlyOneRowHasTheShiftReturnTagTheRowShiftReturnInserts() {
        let all = Self.versions + Self.formal + [Self.plain, "Thursday."]
        // On the empty line: version 1; without versions, the latest answer; with a follow-up half typed, the same.
        for (c, inserted) in [(asked(), Self.versions[0]), (asked(Self.plain), Self.plain), (threeRounds(), Self.formal[0])] {
            #expect(tagged(c, among: all).count == 1 && tagged(c, among: all).text == inserted, "\(tagged(c, among: all))")
            type("and th", c)
            #expect(tagged(c, among: all).count == 1 && tagged(c, among: all).text == inserted, "typed: \(tagged(c, among: all))")
            #expect(commits(c.handleKeyDown(shiftReturn)) == [inserted])
        }
        // A row highlighted: that row.
        for arrow in [downKey, upKey] {
            let c = asked()
            _ = c.handleKeyDown(arrow)
            let row = highlighted(c, among: Self.versions)
            #expect(row != nil && tagged(c, among: all).count == 1 && tagged(c, among: all).text == row, "\(String(describing: row))")
            #expect(commits(c.handleKeyDown(shiftReturn)) == [row].compactMap { $0 })
        }
        // Esc back to the line: version 1 again.
        let c = asked()
        _ = c.handleKeyDown(downKey)
        _ = c.handleKeyDown(escKey)
        #expect(onTheLine(c) && tagged(c, among: all).count == 1 && tagged(c, among: all).text == Self.versions[0])
    }

    @Test func earlierRoundsStayVisibleAsChatHistory() {
        let c = threeRounds()
        let model = panel(c)
        #expect(model.transcript)
        let texts = model.rows.map(\.text)
        // Every round's question and answer.
        for text in [Self.question, "what day is it", "more formal", Self.reply, "Thursday.", Self.formalAnswer] {
            #expect(!rows(showing: text, in: model).isEmpty, "\(text) isn't shown: \(texts)")
        }
        // Every version, each a row of its own: round 1's compact (one line) and dimmed, round 3's not dimmed.
        let earlier = Self.versions.map { rows(showing: $0, in: model) }
        #expect(earlier.allSatisfy { $0.count == 1 } && Set(earlier.joined()).count == 3, "\(texts)")
        for row in earlier.joined() {
            #expect(model.rows[row].kind == .original && model.rows[row].compact == true, "\(model.rows[row])")
        }
        let latest = Self.formal.map { rows(showing: $0, in: model) }
        #expect(latest.allSatisfy { $0.count == 1 } && Set(latest.joined()).count == 2, "\(texts)")
        #expect(latest.joined().allSatisfy { model.rows[$0].kind != .original }, "\(texts)")
        // In order: round 1's versions above round 3's; never the block.
        #expect((earlier.joined().max() ?? .max) < (latest.joined().min() ?? .min), "\(texts)")
        #expect(!texts.contains { $0.contains("```") }, "\(texts)")
    }

    @Test func upFromVersionOneMovesIntoTheEarlierRoundsVersions() {
        let all = Self.formal + Self.versions
        func atVersionOne() -> Composer {
            let c = asked()
            followUp(c, "more formal", answer: Self.draftedFormal)
            #expect(onTheLine(c))
            // ↑ from the line until the latest round's version 1 (where ↑ lands first is the implementer's).
            for _ in 0..<6 where highlighted(c, among: all) != Self.formal[0] { _ = c.handleKeyDown(upKey) }
            #expect(highlighted(c, among: all) == Self.formal[0])
            return c
        }
        let c = atVersionOne()
        _ = c.handleKeyDown(upKey)
        let earlier = highlighted(c, among: all)
        #expect(earlier.map(Self.versions.contains) == true, "\(String(describing: earlier))")
        #expect(tagged(c, among: all).count == 1 && tagged(c, among: all).text == earlier)
        // ↓ back to version 1, ↑ to the same earlier one; ⇧⏎ inserts it.
        _ = c.handleKeyDown(downKey)
        #expect(highlighted(c, among: all) == Self.formal[0])
        _ = c.handleKeyDown(upKey)
        #expect(highlighted(c, among: all) == earlier)
        #expect(commits(c.handleKeyDown(shiftReturn)) == [earlier].compactMap { $0 } && c.phase == .idle)
        // ↑ on reaches each of the earlier round's versions; Esc goes back to the line, the conversation kept.
        let d = atVersionOne()
        var reached: Set<String> = []
        for _ in 0..<8 {
            _ = d.handleKeyDown(upKey)
            if let version = highlighted(d, among: Self.versions) { reached.insert(version) }
        }
        #expect(reached == Set(Self.versions), "\(reached)")
        _ = d.handleKeyDown(escKey)
        #expect(onTheLine(d) && d.isQuestionChat)
    }

    @Test func digitsPickOnlyTheLatestRoundsVersions() {
        let c = asked()
        followUp(c, "more formal", answer: Self.draftedFormal)
        let model = panel(c)
        let numbered = model.rows.indices.filter { row in
            let label = model.rows[row].label
            return !label.isEmpty && label.allSatisfy(\.isNumber)
        }
        #expect(numbered.map { model.rows[$0].label } == ["1", "2"], "\(model.rows.map(\.label))")
        #expect(numbered == Self.formal.compactMap { rows(showing: $0, in: model).first }, "\(model.rows.map(\.text))")
        // 3: the latest round has two; nothing of round 1's is inserted.
        let three = c.handleKeyDown(k("3")).effects
        #expect(!commits(three).contains(where: Self.versions.contains) && c.isQuestionChat, "\(commits(three))")
        // An earlier version highlighted: 1 is still the latest round's version 1.
        let d = asked()
        followUp(d, "more formal", answer: Self.draftedFormal)
        for _ in 0..<8 where highlighted(d, among: Self.versions) == nil { _ = d.handleKeyDown(upKey) }
        #expect(highlighted(d, among: Self.versions) != nil)
        #expect(commits(d.handleKeyDown(k("1"))) == [Self.formal[0]])
    }

    /// The conversation's title (`Chat.title`), "" without one.
    func title(_ model: PanelModel) -> String { model.chat.map { String(describing: $0.title) } ?? "" }

    /// The title of `model` with `name` and round `n`: "第 n 轮" in Chinese, n in English; never "n/m".
    func titled(_ model: PanelModel, names name: String, round n: Int, chinese: Bool) -> Bool {
        let round = chinese ? #"第\s*\#(n)\s*轮"# : #"(^|\D)\#(n)(\D|$)"#
        return title(model).contains(name) && title(model).range(of: round, options: .regularExpression) != nil
    }

    func noMaximum(_ model: PanelModel) -> Bool {
        let placeholder = model.chat.map { String(describing: $0.placeholder) } ?? ""
        return !([title(model), placeholder, model.input?.prompt ?? ""] + model.header)
            .contains { $0.range(of: #"\d\s*/\s*\d"#, options: .regularExpression) != nil }
    }

    @Test func theTitleReadsTheAIsNameAndTheRoundWithNoMaximum() {
        let c = asked()
        // Round 1: the name alone, no round (cleanup 0.7.9 R3.1, replacing point 10 for round 1).
        #expect(title(panel(c, "zh-Hans")).contains("Claude") && !title(panel(c, "zh-Hans")).contains("轮"), "\(title(panel(c, "zh-Hans")))")
        converse(c, to: 12)
        let zh = panel(c, "zh-Hans"), en = panel(c, "en")
        #expect(titled(zh, names: "Claude", round: 12, chinese: true) && noMaximum(zh), "\(title(zh)) \(String(describing: zh.input))")
        #expect(titled(en, names: "Claude", round: 12, chinese: false) && noMaximum(en), "\(title(en)) \(String(describing: en.input))")
        // Another AI: its name.
        var gemini = Config.default
        gemini.provider = .gemini
        gemini.modelId = "gemini-3.8-flash"
        gemini.gemini = ProviderSettings(model: "gemini-3.8-flash")
        let other = panel(c, "zh-Hans", config: gemini)
        #expect(titled(other, names: "Gemini", round: 12, chinese: true) && !title(other).contains("Claude"), "\(title(other))")
    }
}
