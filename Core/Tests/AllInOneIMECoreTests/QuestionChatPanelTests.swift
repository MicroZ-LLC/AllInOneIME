import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// An @question conversation drawn as a chat (0.7.8, `PanelModel.chat`): the whole conversation as rows, none folded
/// ("你"/"You" and "AI", each round's start, an earlier round's versions on one line), the header with who answers and
/// the round (no maximum), the next question's line at the bottom with its placeholder, the panel sized to the current
/// round (`Chat.current`, `Chat.earlier`), ⇧⏎'s mark, ⌫ with a row highlighted, and every AI with no round limit.
struct QuestionChatPanelTests {
    let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")
    let en = PanelPresenter(config: .default, language: "en")
    let zh = PanelPresenter(config: .default, language: "zh-Hans")

    static func written(_ versions: [String]) -> String {
        "Here you are.\n\n```drafts\n" + versions.joined(separator: "\n---\n") + "\n```"
    }

    /// "@question <question>" ⏎ in English, answered with `first` (request 1).
    func asked(_ first: String, session: Bool = false) -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.remembersQuestions = false
        c.questionSession = session
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        type("reply to bob", c)
        _ = c.handleKeyDown(enterKey)
        _ = c.receive(ConversionResult(versions: [CandidateLine(first)]), isFinal: true, id: 1)
        return c
    }

    func type(_ s: String, _ c: Composer) {
        for ch in s { _ = c.handleKeyDown(ch == " " ? spaceKey : k(String(ch))) }
    }

    @discardableResult
    func followUp(_ c: Composer, _ question: String, reply: String) -> Bool {
        type(question, c)
        let id = c.handleKeyDown(enterKey).effects.lazy.compactMap { if case let .startRefine(_, id) = $0 { id } else { nil } }.first
        guard let id else { return false }
        _ = c.receive(ConversionResult(versions: [CandidateLine(reply)]), isFinal: true, id: id)
        return true
    }

    // MARK: - The chat

    @Test func oneRoundIsYouAndAIWithTheLineAtTheBottom() {
        let c = asked(Self.written(["Friday works.", "Sure, Friday."]))
        let model = en.model(for: c)
        let chat = model.chat
        #expect(model.transcript && chat != nil)
        #expect(chat?.title.hasSuffix(" · Round 1") == true && chat?.current == 0 && chat?.earlier == nil)
        #expect(chat?.placeholder == "Ask a follow-up…" && zh.model(for: c).chat?.placeholder == "接着问…")
        #expect(zh.model(for: c).chat?.title.hasSuffix(" · 第 1 轮") == true)
        // No round's start with one round; the line of input empty (its placeholder is the chat's), no prompt.
        #expect(!model.rows.contains { $0.roundName != nil })
        #expect(model.input == PanelModel.Input(text: "", caret: 0) && model.highlighted == nil)
        #expect(zh.model(for: c).rows.prefix(2).map(\.chatLine) == [.question(badge: "你", prefix: "问：", round: nil),
                                                                     .answer(badge: "AI", prefix: "答：")])
        #expect(chat?.insertKey == PanelPresenter(config: .default, language: "en").terms.shiftEnter)
        type("shorter", c)
        #expect(en.model(for: c).input == PanelModel.Input(text: "shorter", caret: 7))
    }

    /// The whole conversation stays: earlier rounds' questions and answers in full, dimmed; their versions on one line
    /// each, quieter, without a number; the current round from `current` on; the hint names the round above.
    @Test func earlierRoundsStayWholeTheirVersionsCompact() {
        let long = String(repeating: "A long answer about the meeting. ", count: 20)
        let c = asked(long + "\n\n" + Self.written(["Friday works.\nSee you then.", "Sure, Friday."]))
        #expect(followUp(c, "more formal", reply: Self.written(["Dear Bob, Friday suits me.", "Dear Bob, Friday is fine."])))
        #expect(followUp(c, "even shorter", reply: Self.written(["Friday.", "Fri works."])))
        let model = en.model(for: c)
        let rounds = model.rows.indices.filter { model.rows[$0].roundName != nil }
        #expect(rounds.map { model.rows[$0].roundName } == ["Round 1", "Round 2", "Round 3"])
        #expect(model.chat?.current == rounds.last && model.chat?.earlier == "↑ Round 2" && model.chat?.title.hasSuffix(" · Round 3") == true)
        // Round 1's answer whole (not folded), dimmed.
        let answer = model.rows.first { if case .answer? = $0.chatLine { true } else { false } }
        #expect(answer?.said == long + "\n\nHere you are." && answer?.kind == .original)
        // The earlier rounds' versions: compact, on one line, dimmed, no digit; the latest's numbered, whole.
        let versions = model.rows.filter { $0.chatLine == .version }
        #expect(versions.map(\.compact) == [true, true, true, true, false, false])
        #expect(versions.map(\.label) == ["", "", "", "", "1", "2"])
        #expect(versions.first?.text == "Friday works. ↵ See you then." && versions.first?.kind == .original)
        // Digits pick only the latest round's; ↑ from version 1 reaches the earlier ones.
        #expect(commits(c.handleKeyDown(k("2"))) == ["Fri works."])
    }

    @Test func upFromVersionOneMovesIntoTheEarlierRoundsVersions() {
        let c = asked(Self.written(["Friday works.", "Sure, Friday."]))
        #expect(followUp(c, "more formal", reply: Self.written(["Dear Bob, Friday suits me.", "Dear Bob, Friday is fine."])))
        _ = c.handleKeyDown(downKey)
        #expect(c.chatHighlight == 2)
        _ = c.handleKeyDown(upKey)
        let model = en.model(for: c)
        #expect(c.chatHighlight == 1 && model.highlighted.map { model.rows[$0].text } == "Sure, Friday.")
        #expect(model.highlighted.map { $0 < (model.chat?.current ?? 0) } == true && model.chat?.inserts == model.highlighted)
        #expect(commits(c.handleKeyDown(shiftEnterKey)) == ["Sure, Friday."])
    }

    /// The mark is on exactly the row ⇧⏎ inserts: version 1 (or the latest answer) while the line is selected, else the
    /// highlighted row; none while the answer comes in.
    @Test func theShiftReturnMarkIsOnTheRowItInserts() {
        let plain = asked("Rust is a systems language.")
        #expect(followUp(plain, "who made it", reply: "Graydon Hoare."))
        var model = en.model(for: plain)
        #expect(model.chat?.inserts.map { model.rows[$0].said } == "Graydon Hoare.")
        _ = plain.handleKeyDown(upKey)
        _ = plain.handleKeyDown(upKey)
        model = en.model(for: plain)
        #expect(model.chat?.inserts.map { model.rows[$0].said } == "Rust is a systems language." && model.chat?.inserts == model.highlighted)
        // An answer coming in: no mark.
        type("why", plain)
        let id = plain.handleKeyDown(enterKey).effects.lazy.compactMap { if case let .startRefine(_, id) = $0 { id } else { nil } }.first
        _ = plain.receive(ConversionResult(versions: [CandidateLine("Because", isComplete: false)]), isFinal: false, id: id ?? 0)
        #expect(en.model(for: plain).chat?.inserts == nil && plain.chatInsertChoice == nil)
    }

    /// The footer's digits follow the rows offered: the latest round's versions, else a round's answer each (9 at most).
    @Test func theFootersDigitsFollowTheRows() {
        let c = asked("One.")
        #expect(en.model(for: c).footer == "⏎ ask · ⇧⏎ insert · 1 pick · Esc close")
        #expect(followUp(c, "two", reply: "Two.") && followUp(c, "three", reply: "Three."))
        #expect(en.model(for: c).footer == "⏎ ask · ⇧⏎ insert · 1–3 pick · Esc close")
        #expect(followUp(c, "write it", reply: Self.written(["A", "B"])))
        #expect(en.model(for: c).footer == "⏎ ask · ⇧⏎ insert · 1–2 pick · Esc close")
    }

    // MARK: - Keys

    /// Coordinator, 0.7.8: ⌫ with a row highlighted goes back to the line, as typing does: with nothing typed it does
    /// only that (never a round back from a row); with a question typed it deletes there too.
    @Test func backspaceOnARowGoesBackToTheLine() {
        let c = asked("Rust is a systems language.")
        #expect(followUp(c, "who made it", reply: "Graydon Hoare."))
        _ = c.handleKeyDown(upKey)
        #expect(c.chatHighlight == 1)
        _ = c.handleKeyDown(backspaceKey)
        #expect(c.chatHighlight == nil && c.chatRound == 2 && c.isQuestionChat)
        // On the line with nothing typed, ⌫ goes a round back, as before.
        _ = c.handleKeyDown(backspaceKey)
        #expect(c.chatRound == 1 && c.isQuestionChat)
        let d = asked("Rust is a systems language.")
        type("whom", d)
        _ = d.handleKeyDown(upKey)
        #expect(d.chatHighlight == 0 && d.refineText == "whom")
        _ = d.handleKeyDown(backspaceKey)
        #expect(d.chatHighlight == nil && d.refineText == "who")
    }

    /// Review of 0.7.8: an answer finishing clears the highlight only from the latest round's rows; one ↑ moved onto an
    /// earlier round's version while the answer came in stays, and ⇧⏎ inserts that one, as its mark says.
    @Test func anAnswerFinishingKeepsAnEarlierRoundHighlighted() throws {
        let c = asked(Self.written(["Friday works.", "Sure, Friday."]))
        type("more formal", c)
        let id = try #require(c.handleKeyDown(enterKey).effects.lazy.compactMap { if case let .startRefine(_, id) = $0 { id } else { nil } }.first)
        _ = c.receive(ConversionResult(versions: [CandidateLine("Dear Bob", isComplete: false)]), isFinal: false, id: id)
        _ = c.handleKeyDown(upKey)
        _ = c.handleKeyDown(upKey)
        #expect(c.chatHighlight == 1, "round 1's version 2")
        _ = c.receive(ConversionResult(versions: [CandidateLine(Self.written(["Dear Bob, Friday suits me.", "Dear Bob, Friday is fine."]))]),
                      isFinal: true, id: id)
        #expect(c.chatHighlight == 1 && en.model(for: c).chat?.inserts == en.model(for: c).highlighted)
        #expect(commits(c.handleKeyDown(shiftEnterKey)) == ["Sure, Friday."])
        // On the latest round's row while it came in: the line again once it is in.
        let d = asked("Friday works.")
        type("more formal", d)
        let next = try #require(d.handleKeyDown(enterKey).effects.lazy.compactMap { if case let .startRefine(_, id) = $0 { id } else { nil } }.first)
        _ = d.receive(ConversionResult(versions: [CandidateLine("Dear", isComplete: false)]), isFinal: false, id: next)
        _ = d.handleKeyDown(downKey)
        #expect(d.chatHighlight == 1)
        _ = d.receive(ConversionResult(versions: [CandidateLine("Dear Bob.")]), isFinal: true, id: next)
        #expect(d.chatHighlight == nil)
    }

    /// Review of 0.7.8: while the latest answer comes in, no row has a digit and a digit picks nothing (round 1's answer
    /// was "1" while round 3's block hadn't closed): with nothing typed it starts the next question, as a letter does.
    /// Once the answer is in, the digits pick its versions again.
    @Test func aDigitWhileAnAnswerComesInIsTypedNotPicked() throws {
        let c = asked("Rust is a systems language.")
        #expect(followUp(c, "and go", reply: "Go is simpler."))
        type("which is faster", c)
        let id = try #require(c.handleKeyDown(enterKey).effects.lazy.compactMap { if case let .startRefine(_, id) = $0 { id } else { nil } }.first)
        _ = c.receive(ConversionResult(versions: [CandidateLine("Rust, mostly.\n```dra", isComplete: false)]), isFinal: false, id: id)
        #expect(c.choices.isEmpty && en.model(for: c).rows.allSatisfy(\.label.isEmpty))
        #expect(commits(c.handleKeyDown(k("1"))).isEmpty && c.refineText == "1" && c.isQuestionChat)
        _ = c.receive(ConversionResult(versions: [CandidateLine("Rust, mostly.\n" + "```drafts\nRust.\n---\nRust, mostly.\n```")]),
                      isFinal: true, id: id)
        #expect(c.choices.map(\.label) == ["1", "2"] && c.refineText == "1")
        let d = asked("Rust is a systems language.")
        #expect(followUp(d, "and go", reply: "Go is simpler."))
        #expect(commits(d.handleKeyDown(k("1"))) == ["Rust is a systems language."], "answered: 1 picks round 1's answer, as before")
    }

    /// Review of 0.7.8: the rounds and their picks are worked out once for each change (`Composer.chatMemo`), not again
    /// each time the panel or a key asks for them: kept while the conversation is the same (a key typed on the line too),
    /// worked out again when a piece of an answer comes in.
    @Test func theRoundsAreWorkedOutOnceForEachChange() throws {
        let c = asked(Self.written(["Friday works.", "Sure, Friday."]))
        _ = en.model(for: c)
        let memo = try #require(c.chatMemo)
        #expect(memo.rounds == c.chatRounds && memo.picks.map(\.text) == ["Friday works.", "Sure, Friday."])
        // Marked, to tell what is asked for again comes from it.
        c.chatMemo?.rounds[0].answer = "kept"
        type("x", c)
        #expect(c.chatRounds[0].answer == "kept" && en.model(for: c).rows[1].said == "kept")
        _ = c.handleKeyDown(backspaceKey)
        let id = try #require({ () -> Int? in
            type("more", c)
            return c.handleKeyDown(enterKey).effects.lazy.compactMap { if case let .startRefine(_, id) = $0 { id } else { nil } }.first
        }())
        _ = c.receive(ConversionResult(versions: [CandidateLine("Dear", isComplete: false)]), isFinal: false, id: id)
        #expect(c.chatRounds.map(\.answer) == ["Here you are.", "Dear"] && c.chatMemo?.rounds == c.chatRounds)
    }

    #if canImport(AppKit)
    /// Review of 0.7.8: with the next question's line selected (no row highlighted), VoiceOver says the latest answer, the
    /// version ⇧⏎ inserts, and that the line is selected; not round 1's question. Before any of the answer is in, its
    /// status ("Answering…"); a row highlighted, that row, as ever.
    @MainActor @Test(TaskLanguage("en")) func voiceOverSaysTheLatestAnswerAndThatTheLineIsSelected() throws {
        let c = asked("Rust is a systems language.")
        #expect(followUp(c, "write it to bob", reply: "Here you are.\n\n```drafts\nHi Bob.\n---\nHello Bob.\n```"))
        let model = en.model(for: c)
        #expect(PanelAccessibility.spoken(model) == "AI Here you are.\n1 Hi Bob.\nAsk a follow-up… selected")
        _ = c.handleKeyDown(downKey)
        #expect(PanelAccessibility.spoken(en.model(for: c)) == "1 Hi Bob.")
        _ = c.handleKeyDown(escKey)
        type("shorter", c)
        let id = try #require(c.handleKeyDown(enterKey).effects.lazy.compactMap { if case let .startRefine(_, id) = $0 { id } else { nil } }.first)
        #expect(PanelAccessibility.spoken(en.model(for: c)) == "Answering…")
        _ = c.receive(ConversionResult(versions: [CandidateLine("Hi", isComplete: false)]), isFinal: false, id: id)
        #expect(PanelAccessibility.spoken(en.model(for: c)) == "AI Hi\nAsk a follow-up… selected")
        // A plain answer: it is what ⇧⏎ inserts, said once.
        let d = asked("Rust is a systems language.")
        #expect(PanelAccessibility.spoken(en.model(for: d)) == "1 AI Rust is a systems language.\nAsk a follow-up… selected")
    }
    #endif

    // MARK: - Every AI, no limit

    /// The input method's session offers versions the same way (one behaviour with every AI): each question carries the
    /// rule (`ClaudeSession.message(_:guide:)`; its instructions don't, review of 0.7.8), its answer's block is read as
    /// the provider's, and its conversation has no last round either.
    @Test func theSessionOffersVersionsAndHasNoLimit() {
        #expect(ClaudeSession.message("q", guide: nil).hasSuffix(Prompt.draftsRule + ")"))
        #expect(!ClaudeSession.instructions.contains("drafts") && ClaudeSession.earlierInstructions.allSatisfy { !$0.contains("drafts") })
        let c = asked(Self.written(["Friday works.", "Sure, Friday."]), session: true)
        #expect(c.choices.map(\.text) == ["Friday works.", "Sure, Friday."])
        #expect(en.model(for: c).chat?.title == "Claude · Round 1")
        for round in 2...7 { #expect(followUp(c, "again \(round)", reply: "Answer \(round).") && !c.showsHandoff) }
        #expect(en.model(for: c).chat?.title == "Claude · Round 7")
    }

    /// The setting is gone; a config file that has it still loads, the rest of it kept, and the key isn't reported as
    /// unknown (`Config.retiredKeys`): it stays a key a config file may hold (`allKeys`), read by nothing, never synced.
    @Test func anOldConfigWithTheRoundsStillLoads() throws {
        let old = Data(#"{"questionRounds": 3, "rememberQuestions": false, "questionContinueIn": ["chatgpt", "copy"]}"#.utf8)
        let config = try JSONDecoder().decode(Config.self, from: old)
        #expect(!config.rememberQuestions && config.questionContinueIn == [.chatgpt, .copy])
        #expect(Config.allKeys.contains("questionRounds") && Config.retiredKeys.contains("questionRounds"))
        #expect(Doctor.knownConfigKeys.contains("questionRounds"))
        let written = String(decoding: try JSONEncoder().encode(config), as: UTF8.self)
        #expect(!written.contains("questionRounds"))
        #expect(!ICloudSync.settingsKeys.contains("questionRounds") && ICloudSync.neverSynced.contains("questionRounds"))
    }
}
