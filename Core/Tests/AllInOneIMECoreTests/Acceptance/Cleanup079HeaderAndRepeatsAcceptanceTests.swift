import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for the UI cleanup of 0.7.9, round 1, requirements R3 ("A conversation's header says each thing
// once") and R4 ("No line that repeats the line beside it"), written from the spec (aio-notes/cleanup079/SPEC-r1.md) by
// a separate agent (AGENTS.md rule 11): the implementer never edits this file; if a test looks wrong, say so in the PR.
//
// R3.1 In round 1 a conversation's title (`PanelModel.Chat.title`) has no round: "Claude Haiku 4.5", "AI", "Kiro",
//      "Saved answer" / 「保存的回答」, "@name" (an AI command with no summary). From round 2 it is as today ("… · Round 2",
//      「… · 第 2 轮」); an AI command's round 1 with a summary is as today ("@improve · Polish").
// R3.2 The detail at the right of the footer (`PanelModel.detail`) doesn't name who answered: "new conversation · 12k
//      tokens · 2.0s", "1.2s", "2.6s", "cached".
// R4.1 `@reply`'s answer rows have no grey tag (`Row.comment` empty); the other commands' tags stay.
// R4.2 While the `@question` draft shows Ask AI's rows, the line under them (`PanelModel.status`) doesn't say what ⏎
//      does ("⏎ → ask"): no hint text then.
// R4.3 The "@" list's value row ("@ 6*7") has no grey text; its action stays `insert` / 「上屏」.
// (R4.4, the recent questions' footer with keys only, is in Cleanup079FooterWordsAcceptanceTests.)
//
// Driven through what exists today: the composer's keys and `receive`, its `questionHistory`, `questionSession` and
// `questionSessionAgent`, and the presenter (`PanelPresenter(…, elapsed:, fromCache:, hidden:, shortened:, note:,
// answer:)`).
//
// Assumptions where the spec leaves a choice:
// 1. "Claude Haiku 4.5" is the default config's model as the settings name it (`PanelPresenter.modelName`); the tests
//    compare with `modelName`, so a later default model doesn't break them.
// 2. R4.2 "no hint text": with ⏎ the action key (the row says "do it ⏎"), the status is `.none`, or a hint with empty
//    text. The line goes only where it repeats the row: with Space the action key it stays (review of PR #339:
//    Cleanup079ReviewAcceptanceTests).
@Suite(MacTerms())
struct Cleanup079HeaderAndRepeatsAcceptanceTests {
    let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")
    let controlV = KeyEvent(keyCode: 0x09, characters: "\u{16}", charactersIgnoringModifiers: "v", modifiers: .control)

    func presenter(_ language: String, config: Config = .default, elapsed: TimeInterval? = nil, fromCache: Bool = false,
                   hidden: Int = 0, shortened: Bool = false, note: String? = nil, notice: String? = nil,
                   answer: PanelPresenter.Answer? = nil) -> PanelPresenter {
        PanelPresenter(config: config, language: language, terms: .mac, notice: notice, elapsed: elapsed, fromCache: fromCache,
                       hidden: hidden, shortened: shortened, note: note, answer: answer)
    }
    var en: PanelPresenter { presenter("en") }
    var zh: PanelPresenter { presenter("zh-Hans") }

    func type(_ s: String, _ c: Composer) {
        for ch in s { _ = c.handleKeyDown(ch == "@" ? at : ch == " " ? spaceKey : k(String(ch))) }
    }

    func title(_ model: PanelModel) -> String { model.chat?.title ?? "<no chat>" }

    // MARK: - Conversations

    /// "@question what is rust" ⏎, answered (round 1); by the input method's session of `agent` when given.
    func asked(session agent: SessionAgent? = nil) throws -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.remembersQuestions = false
        c.questionSession = agent != nil
        if let agent { c.questionSessionAgent = agent }
        c.setInputMode(.english)
        c.commands = Command.catalog([])
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        type("what is rust", c)
        _ = c.handleKeyDown(enterKey)
        _ = c.receive(ConversionResult(versions: [CandidateLine("A language.")]), isFinal: true, id: 1)
        try #require(c.isQuestionChat && c.chatRound == 1, "the premise: round 1 answered")
        return c
    }

    /// The next question asked and answered.
    func followUp(_ c: Composer, _ question: String = "who made it", answer: String = "Graydon Hoare.") throws {
        type(question, c)
        let id = c.handleKeyDown(enterKey).effects.lazy.compactMap { if case let .startRefine(_, id) = $0 { id } else { nil } }.first
        let started = try #require(id, "the premise: the follow-up asked")
        _ = c.receive(ConversionResult(versions: [CandidateLine(answer)]), isFinal: true, id: started)
    }

    // MARK: - R3.1 The title in round 1

    @Test func r3_1_roundOnesTitleIsTheModelsNameAlone() throws {
        let c = try asked()
        #expect(title(en.model(for: c)) == en.modelName, "was \"\(en.modelName) · Round 1\": \(title(en.model(for: c)))")
        #expect(title(zh.model(for: c)) == zh.modelName, "was 「\(zh.modelName) · 第 1 轮」: \(title(zh.model(for: c)))")
        // A model the settings don't name: "AI".
        var other = Config.default
        other.modelId = "a-model-nobody-names"
        #expect(presenter("en", config: other).modelName == "AI", "the premise: an unnamed model is \"AI\"")
        #expect(title(presenter("en", config: other).model(for: c)) == "AI", "was \"AI · Round 1\": \(title(presenter("en", config: other).model(for: c)))")
    }

    @Test(arguments: [SessionAgent.claude, .kiro])
    func r3_1_roundOnesTitleIsTheSessionsNameAlone(_ agent: SessionAgent) throws {
        let c = try asked(session: agent)
        #expect(title(en.model(for: c)) == agent.shortName, "was \"\(agent.shortName) · Round 1\": \(title(en.model(for: c)))")
        #expect(title(zh.model(for: c)) == agent.shortName, "\(title(zh.model(for: c)))")
    }

    @Test func r3_1_aSavedAnswersTitleInRoundOne() throws {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.setInputMode(.english)
        c.commands = Command.catalog([])
        var history = QuestionHistory()
        history.record(QuestionHistory.Entry(question: "what is 4 plus 5", answer: "9", date: Date().addingTimeInterval(-3600)))
        c.questionHistory = history
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        _ = c.handleKeyDown(k("1"))
        try #require(c.showsSavedAnswer && c.isQuestionChat && c.chatRound == 1, "the premise: the saved answer shown")
        #expect(title(en.model(for: c)) == "Saved answer", "was \"Saved answer · Round 1\": \(title(en.model(for: c)))")
        #expect(title(zh.model(for: c)) == "保存的回答", "was 「保存的回答 · 第 1 轮」: \(title(zh.model(for: c)))")
    }

    /// Must not change: from round 2 the title is as today, the round after the name.
    @Test func r3_1_fromRoundTwoTheTitleHasItsRound() throws {
        let c = try asked()
        try followUp(c)
        try #require(c.chatRound == 2, "the premise: round 2")
        #expect(title(en.model(for: c)) == en.modelName + " · Round 2", "\(title(en.model(for: c)))")
        #expect(title(zh.model(for: c)) == zh.modelName + " · 第 2 轮", "\(title(zh.model(for: c)))")
        let session = try asked(session: .claude)
        try followUp(session)
        #expect(title(en.model(for: session)) == SessionAgent.claude.shortName + " · Round 2", "\(title(en.model(for: session)))")
    }

    /// Must not change: the round marks inside the conversation (each round's start, the "↑ Round 1" pill): `roundName`.
    @Test func r3_1_theRoundMarksInsideStay() throws {
        let c = try asked()
        try followUp(c)
        let model = en.model(for: c)
        #expect(model.rows.compactMap(\.roundName) == ["Round 1", "Round 2"], "\(model.rows.compactMap(\.roundName))")
        #expect(zh.model(for: c).rows.compactMap(\.roundName) == ["第 1 轮", "第 2 轮"])
    }

    /// An AI command's conversation, "@name text" ⏎ with versions in.
    func aiCommand(_ name: String, commands: [Command], text: String = "did a and b") throws -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.setInputMode(.english)
        c.commands = commands
        _ = c.handleKeyDown(at)
        type(name, c)
        _ = c.handleKeyDown(tab)
        try #require(c.draftCommand?.name == name, "the premise: @\(name) picked: \(c.draft)")
        type(text, c)
        _ = c.handleKeyDown(enterKey)
        _ = c.receive(ConversionResult(versions: [CandidateLine("```drafts\nDone: A.\n---\nDone: A, and B.\n```")]), isFinal: true, id: 1)
        try #require(c.isAIChat && c.chatRound == 1, "the premise: @\(name)'s round 1: \(c.choices.map(\.text))")
        return c
    }

    @Test func r3_1_anAICommandWithNoSummaryIsItsNameAlone() throws {
        let weekly = CustomCommand(name: "weekly", type: .prompt, prompt: "Make a weekly report.")
        let c = try aiCommand("weekly", commands: Command.catalog([weekly]))
        #expect(title(en.model(for: c)) == "@weekly", "was \"@weekly · Round 1\": \(title(en.model(for: c)))")
        #expect(title(zh.model(for: c)) == "@weekly", "was 「@weekly · 第 1 轮」: \(title(zh.model(for: c)))")
        // Must not change: round 2 as today.
        try followUp(c, "one line", answer: "```drafts\nDone.\n```")
        #expect(title(en.model(for: c)) == "@weekly · Round 2", "\(title(en.model(for: c)))")
    }

    /// Must not change: an AI command's round 1 with a summary.
    @Test func r3_1_anAICommandWithASummaryIsAsToday() throws {
        let c = try aiCommand("improve", commands: Command.catalog([]), text: "hello")
        #expect(title(en.model(for: c)) == "@improve · Polish", "\(title(en.model(for: c)))")
    }

    // MARK: - R3.2 The detail doesn't name who answered

    @Test func r3_2_theDetailDoesNotNameWhoAnswered() throws {
        let c = try asked(session: .claude)
        let claude = PanelPresenter.Answer(by: .claudeSession, newConversation: true, tokens: 12_345)
        #expect(presenter("en", elapsed: 2, answer: claude).model(for: c).detail == "new conversation · 12k tokens · 2.0s",
                "was \"Claude Code · new conversation · …\": \(String(describing: presenter("en", elapsed: 2, answer: claude).model(for: c).detail))")
        #expect(presenter("zh-Hans", elapsed: 2, answer: claude).model(for: c).detail == "新对话 · 12k tokens · 2.0s",
                "\(String(describing: presenter("zh-Hans", elapsed: 2, answer: claude).model(for: c).detail))")
        let kiro = try asked(session: .kiro)
        #expect(presenter("en", elapsed: 1.2, answer: .init(by: .kiroSession)).model(for: kiro).detail == "1.2s",
                "was \"Kiro CLI · 1.2s\": \(String(describing: presenter("en", elapsed: 1.2, answer: .init(by: .kiroSession)).model(for: kiro).detail))")
        let provider = try asked()
        #expect(presenter("en", elapsed: 2.6, answer: .init(by: .provider)).model(for: provider).detail == "2.6s",
                "was \"AI provider · 2.6s\": \(String(describing: presenter("en", elapsed: 2.6, answer: .init(by: .provider)).model(for: provider).detail))")
        #expect(presenter("zh-Hans", elapsed: 2.6, answer: .init(by: .provider)).model(for: provider).detail == "2.6s",
                "was 「AI 服务 · 2.6s」: \(String(describing: presenter("zh-Hans", elapsed: 2.6, answer: .init(by: .provider)).model(for: provider).detail))")
        #expect(presenter("en", fromCache: true, answer: .init(by: .provider)).model(for: provider).detail == "cached",
                "was \"AI provider · cached\": \(String(describing: presenter("en", fromCache: true, answer: .init(by: .provider)).model(for: provider).detail))")
    }

    /// Must not change: the other parts of the detail, in their order; a notice replaces it; "new conversation" only when
    /// the answer started one, the tokens only when there are some.
    @Test func r3_2_theOtherPartsOfTheDetailStay() throws {
        // No answerer given (`answer` nil): the parts as they are today, whoever answered.
        let c = try asked(session: .claude)
        let plain: PanelPresenter.Answer? = nil
        #expect(presenter("en", elapsed: 1, hidden: 1, answer: plain).model(for: c).detail == "1 item hidden from the AI · 1.0s",
                "\(String(describing: presenter("en", elapsed: 1, hidden: 1, answer: plain).model(for: c).detail))")
        #expect(presenter("en", elapsed: 1, shortened: true, answer: plain).model(for: c).detail == "earlier rounds shortened · 1.0s",
                "\(String(describing: presenter("en", elapsed: 1, shortened: true, answer: plain).model(for: c).detail))")
        let noTokens = presenter("en", elapsed: 1, answer: .init(by: .claudeSession, tokens: 0)).model(for: c).detail ?? ""
        #expect(!noTokens.contains("tokens") && !noTokens.contains("new conversation") && noTokens.hasSuffix("1.0s"), "\(noTokens)")
        let provider = try asked()
        #expect(presenter("en", elapsed: 1, note: "Claude Code couldn't answer", answer: .init(by: .provider)).model(for: provider).detail
                == "Claude Code couldn't answer · 1.0s")
        #expect(presenter("en", elapsed: 1, notice: "Something to say", answer: plain).model(for: c).detail == "Something to say")
    }

    // MARK: - R4.1 @reply's rows have no grey tag

    @Test func r4_1_replysAnswerRowsHaveNoTag() throws {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.commands = Command.catalog([])
        c.inputLanguages = [.chinese, .english]
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type("reply", c)
        _ = c.handleKeyDown(tab)
        guard case let .readClipboard(read)? = c.handleKeyDown(controlV).effects.last else {
            Issue.record("the premise: ⌃V reads the clipboard")
            return
        }
        _ = c.pasted(.text("Lunch?"), id: read)
        guard case let .startCommand(_, _, id)? = c.handleKeyDown(enterKey).effects.first else {
            Issue.record("the premise: ⏎ asks for the replies")
            return
        }
        _ = c.receive(ConversionResult(versions: [CandidateLine("Sure"), CandidateLine("OK"), CandidateLine("No")]), isFinal: true, id: id)
        for (language, presenter) in [("en", en), ("zh-Hans", zh)] {
            let rows = presenter.model(for: c).rows.filter { ["Sure", "OK", "No"].contains($0.text) }
            try #require(rows.count == 3, "the premise: three replies shown: \(presenter.model(for: c).rows.map(\.text))")
            #expect(rows.allSatisfy { $0.comment.isEmpty }, "\(language): was \"reply\" / 「回复」 on each: \(rows.map(\.comment))")
        }
    }

    /// Must not change: the other commands' tags.
    @Test func r4_1_otherCommandsKeepTheirTags() throws {
        #expect(InterfaceWords(language: "en").answerLabel(nil) == "answer")
        #expect(InterfaceWords(language: "zh-Hans").answerLabel(nil) == "回答")
        let stock = try #require(Command.catalog([CustomCommand(name: "stock", type: .run, argv: ["stock", "{input}"])])
            .first { $0.name == "stock" })
        #expect(InterfaceWords(language: "en").answerLabel(stock) == "output")
    }

    // MARK: - R4.2 The typed question with Ask AI's rows

    /// ⏎ the action key: the hint "⏎ → ask" repeats the rows' "do it ⏎", so it goes.
    @Test func r4_2_askAIsRowsHaveNoHintUnderThem() throws {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.setInputMode(.english)
        c.commands = Command.catalog([])
        c.readsFrontContext = { true }
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        type("move the meeting", c)
        try #require(!c.questionAskRows.isEmpty && !c.aheadSaysUnreadable, "the premise: Ask AI's rows offered: \(c.draft)")
        for presenter in [en, zh] {
            let status = presenter.model(for: c).status
            let said: String? = if case let .hint(text) = status { text } else { nil }
            #expect(status == .none || said?.isEmpty == true, "\(presenter.language): was \"⏎ → ask\" / 「⏎ → 提问」: \(status)")
        }
        // Must not change: the rows themselves (what they say ⏎ does).
        #expect(en.model(for: c).rows.prefix(c.questionAskRows.count).allSatisfy { $0.action == "do it" },
                "\(en.model(for: c).rows.map { $0.action ?? "-" })")
    }

    // MARK: - R4.3 The "@" list's value row

    @Test func r4_3_aValueRowSaysInsertOnce() throws {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type("6*7", c)
        try #require(c.oneAtRows.first == .value("42"), "the premise: \"@6*7\" answers 42 first: \(c.oneAtRows)")
        let english = try #require(en.model(for: c).rows.first), chinese = try #require(zh.model(for: c).rows.first)
        #expect(english.text == "= 42" && english.lead == "6*7", "\(english.text) \(String(describing: english.lead))")
        #expect(english.comment.isEmpty, "was \"insert\" beside the action \"insert\": \(english.comment)")
        #expect(chinese.comment.isEmpty, "was 「上屏」 beside the action 「上屏」: \(chinese.comment)")
        #expect(english.action == "insert" && chinese.action == "上屏", "the action stays: \(String(describing: english.action)) \(String(describing: chinese.action))")
    }
}
