import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// ⇧⏎: sends a refine once one is typed; in an @question conversation, inserts the answer selected (0.7.3).
let shiftEnterKey = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .shift)

/// An @question conversation in the panel (`QuestionChat`, `Composer+QuestionChat.swift`): the request of each round, the
/// fitting into the on-device model's context, the keys, the hand-off (`ChatHandoff`) and the saved threads.
struct QuestionChatTests {
    let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")
    let commandReturn = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .command)
    /// ⌥ and a digit, by the digit key (what it types is the layout's: "¡" for ⌥1 on U.S.).
    func command(_ digit: Int) -> KeyEvent {
        let codes: [UInt16] = [0x1D, 0x12, 0x13, 0x14, 0x15, 0x17, 0x16, 0x1A, 0x1C, 0x19]
        return KeyEvent(keyCode: codes[digit], characters: "¡", charactersIgnoringModifiers: String(digit), modifiers: .option)
    }
    let commandOne = KeyEvent(keyCode: 0x12, characters: "1", charactersIgnoringModifiers: "1", modifiers: .command)

    func type(_ s: String, _ c: Composer) {
        for ch in s { _ = c.handleKeyDown(ch == " " ? spaceKey : k(String(ch))) }
    }

    func started(_ effects: [Composer.Effect]) -> (Refinement, Int)? {
        effects.lazy.compactMap { if case let .startRefine(r, id) = $0 { return (r, id) } else { return nil } }.first
    }

    func answer(_ text: String) -> ConversionResult { ConversionResult(versions: [CandidateLine(text)]) }

    /// "@question <question>" ⏎ in English, answered with `first` (request 1).
    func asked(_ question: String = "what is rust", first: String = "A systems language.",
               handoff: [ChatHandoff.Destination] = [.claudeCode, .claudeWeb, .chatgpt, .copy]) -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.handoffChoices = handoff
        c.remembersQuestions = false
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        type(question, c)
        #expect(c.handleKeyDown(enterKey).effects.first == .startCommand(.question, input: question, id: 1))
        _ = c.receive(answer(first), isFinal: true, id: 1)
        #expect(c.isQuestionChat && c.phase == .choosing)
        return c
    }

    /// A second round ("who made it", answered), then ⌘⏎: where the conversation can go on shown (there is no last round
    /// that shows it: owner, 0.7.8).
    func handingOff(_ c: Composer) {
        followUp(c, "who made it", reply: "Graydon Hoare.")
        #expect(!c.showsHandoff && c.chatRound == 2, "nothing offered before ⌘⏎")
        _ = c.handleKeyDown(KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .command))
        #expect(c.showsHandoff)
    }

    /// Types `question` and asks it with ⏎; answered with `reply`.
    @discardableResult
    func followUp(_ c: Composer, _ question: String, reply: String) -> Refinement? {
        type(question, c)
        let run = started(c.handleKeyDown(enterKey).effects)
        if let run { _ = c.receive(answer(reply), isFinal: true, id: run.1) }
        return run?.0
    }

    // MARK: - The request

    @Test func theFirstRoundIsTheNormalQuestionRequest() {
        var config = Config.default
        for question in ["what is rust", "量子计算是什么", Prompt.question("what is this", about: "Lorem")] {
            #expect(QuestionChat.request([], question: question, config: config) == Prompt.commandRequest(.question, input: question, config: config))
        }
        config.provider = .apple
        #expect(QuestionChat.request(first: "q", turns: [], config: config) == Prompt.commandRequest(.question, input: "q", config: config))
    }

    @Test func aFollowUpIsTheRoundsAsTurnsThenTheQuestion() {
        let config = Config.default
        let rounds = [QuestionChat.Round(question: "what is rust", answer: "A language."),
                      QuestionChat.Round(question: "who made it", answer: "Graydon Hoare.")]
        let request = QuestionChat.request(rounds, question: "when?", config: config)
        let normal = Prompt.commandRequest(.question, input: "when?", config: config)
        #expect(request.system == normal.system && request.inferenceConfig == normal.inferenceConfig)
        #expect(request.messages.map(\.role) == ["user", "assistant", "user", "assistant", "user"])
        #expect(request.messages.map { $0.content.map(\.text).joined() } == ["what is rust", "A language.", "who made it", "Graydon Hoare.", "when?"])
        // Plain messages: not the refine wording.
        #expect(!request.messages.contains { $0.content.contains { $0.text.contains("<refine>") } })
        #expect(!request.system.contains { $0.text.contains("Follow-up instructions") })
        // The same from the refine plumbing the composer keeps the rounds in.
        let (first, turns, latest) = QuestionChat.turns(rounds + [QuestionChat.Round(question: "when?", answer: "")])
        #expect(first == "what is rust" && latest.isEmpty && turns.map(\.instruction) == ["who made it", "when?"])
        #expect(QuestionChat.request(first: first, turns: turns, config: config) == request)
        #expect(QuestionChat.rounds(first: first, turns: turns, latest: "In 2006.").map(\.answer) == ["A language.", "Graydon Hoare.", "In 2006."])
    }

    /// Owner, 0.7.8: no round limit, with every AI. Twelve rounds in, the next question is asked as any other and nothing
    /// offers to go on elsewhere until ⌘⏎.
    @Test func aConversationHasNoLastRound() {
        let c = asked()
        for round in 2...12 {
            #expect(followUp(c, "question \(round)", reply: "Answer \(round).") != nil, "round \(round) asked")
            #expect(c.chatRound == round && !c.showsHandoff && c.typesRefine, "round \(round)")
        }
        #expect(c.chatRounds.count == 12 && c.chatRounds.last?.answer == "Answer 12.")
    }

    // MARK: - Fitting the model's context

    func questions(_ request: ConverseRequest) -> [String] {
        request.messages.filter { $0.role == "user" }.map { $0.content.map(\.text).joined() }
    }

    /// Any model (owner, 0.7.8: no round limit): a conversation too long for the context keeps its first round and the
    /// latest rounds that fit, those between left out, the question asked now whole, turns still alternating; one that
    /// fits goes as it is.
    @Test func aLongConversationKeepsItsFirstRoundAndTheLatestThatFit() {
        let long = String(repeating: "word ", count: 600)  // ~1000 tokens by the estimate
        let rounds = (1...6).map { QuestionChat.Round(question: "question \($0)", answer: "answer \($0) " + long) }
        let request = QuestionChat.request(rounds, question: "the last question", config: .default)
        let (fitted, shortened) = QuestionChat.fitting(request, contextSize: 4500, answerRoom: 500)
        #expect(shortened && QuestionChat.estimatedTokens(fitted) <= 4000)
        #expect(questions(fitted) == ["question 1", "question 5", "question 6", "the last question"], "\(questions(fitted))")
        #expect(fitted.messages.map(\.role) == ["user", "assistant", "user", "assistant", "user", "assistant", "user"])
        #expect(fitted.messages.filter { $0.role == "assistant" }.map { $0.content.map(\.text).joined() }
                == [rounds[0].answer, rounds[4].answer, rounds[5].answer], "the rounds kept are whole")
        #expect(fitted.system == request.system && fitted.inferenceConfig == request.inferenceConfig)
        // One that fits, and a first question alone: as they are.
        let whole = QuestionChat.fitting(request, contextSize: 100_000, answerRoom: 4000)
        #expect(whole.request == request && !whole.shortened)
        let first = QuestionChat.request([], question: "q", config: .default)
        #expect(QuestionChat.fitting(first, contextSize: 10, answerRoom: 5).request == first)
    }

    /// The first round's answer too long to fit with the question: cut to its start and end; not even that: the question
    /// goes alone.
    @Test func theFirstRoundIsCutShortThenLeftOutOnlyWhenNothingElseFits() {
        let huge = QuestionChat.Round(question: "question 1", answer: "start " + String(repeating: "word ", count: 6000) + " end")
        let rounds = [huge, QuestionChat.Round(question: "question 2", answer: "answer 2")]
        let request = QuestionChat.request(rounds, question: "now?", config: .default)
        let (fitted, shortened) = QuestionChat.fitting(request, contextSize: 4000, answerRoom: 1000)
        let answers = fitted.messages.filter { $0.role == "assistant" }.map { $0.content.map(\.text).joined() }
        #expect(shortened && questions(fitted) == ["question 1", "question 2", "now?"])
        #expect(answers.first?.hasPrefix("start ") == true && answers.first?.hasSuffix(" end") == true
                && answers.first?.contains(QuestionChat.cut) == true && answers.last == "answer 2")
        let system = QuestionChat.estimatedTokens(QuestionChat.request([], question: "now?", config: .default))
        let tiny = QuestionChat.fitting(request, contextSize: system + 40, answerRoom: 0)
        #expect(tiny.shortened && questions(tiny.request) == ["now?"] && tiny.request.messages.count == 1)
    }

    /// A provider's model is taken to hold `defaultContextSize` tokens: a conversation past it is fitted into it with room
    /// for the answer; one within it goes whole.
    @Test func aProvidersModelGetsTheDefaultContext() {
        let long = String(repeating: "word ", count: 600)
        let few = (1...4).map { QuestionChat.Round(question: "question \($0)", answer: long) }
        let small = QuestionChat.request(few, question: "next", config: .default)
        #expect(QuestionChat.providerFit(small, maxTokens: 1000).request == small)
        let many = (1...60).map { QuestionChat.Round(question: "question \($0)", answer: long) }
        let (fitted, shortened) = QuestionChat.providerFit(QuestionChat.request(many, question: "next", config: .default), maxTokens: 1000)
        #expect(shortened && QuestionChat.estimatedTokens(fitted) + 1000 <= QuestionChat.defaultContextSize)
        #expect(questions(fitted).first == "question 1" && questions(fitted).suffix(2) == ["question 60", "next"])
    }

    /// Review of 0.7.8: a provider's model holds what its family does where the code knows it by the model's ID (Claude's,
    /// Gemini's, OpenAI's own GPT models'), `defaultContextSize` for any other (a server of one's own): a conversation a
    /// Claude model holds whole is no longer cut to 32,000 tokens; an unknown model's still is. A CLI's session by its
    /// agent's family.
    @Test func aProvidersModelHoldsWhatItsFamilyDoes() {
        #expect(QuestionChat.contextSize(.anthropic, model: "claude-haiku-5-5", baseURL: nil) == 200_000)
        #expect(QuestionChat.contextSize(.bedrock, model: "us.anthropic.claude-haiku-4-5-20251001-v1:0", baseURL: nil) == 200_000)
        #expect(QuestionChat.contextSize(.gemini, model: "gemini-3.8-flash", baseURL: nil) == 1_000_000)
        #expect(QuestionChat.contextSize(.openai, model: "gpt-6-luna", baseURL: "https://api.openai.com/v1") == 128_000)
        let unknown: [(Provider, String, String?)] = [(.openai, "gpt-6-luna", "http://localhost:11434/v1"), (.openai, "qwen3", nil),
                                                      (.bedrock, "amazon.nova-pro-v1:0", nil), (.hosted, "", nil)]
        for (provider, model, base) in unknown {
            #expect(QuestionChat.contextSize(provider, model: model, baseURL: base) == QuestionChat.defaultContextSize, "\(model)")
        }
        #expect(QuestionChat.contextSize(SessionAgent.claude) == 200_000 && QuestionChat.contextSize(SessionAgent.kiro) == 200_000)
        #expect(QuestionChat.contextSize(SessionAgent.codex) == 128_000 && QuestionChat.contextSize(SessionAgent.antigravity) == 1_000_000)
        let rounds = (1...40).map { QuestionChat.Round(question: "question \($0)", answer: String(repeating: "word ", count: 600)) }
        let request = QuestionChat.request(rounds, question: "next", config: .default)
        #expect(!QuestionChat.fit(request, provider: .anthropic, model: "claude-haiku-5-5", appleContextSize: 0, maxTokens: 1000).shortened)
        #expect(QuestionChat.fit(request, provider: .openai, model: "llama3", baseURL: "http://localhost:11434/v1", appleContextSize: 0,
                                 maxTokens: 1000).shortened)
    }

    func size(_ request: ConverseRequest) -> Int {
        AppleModel.estimatedTokens(request.system.map(\.text).joined(separator: "\n\n"))
            + request.messages.reduce(0) { $0 + AppleModel.estimatedTokens($1.content.map(\.text).joined()) }
    }

    @Test func aShortConversationIsSentWhole() {
        let rounds = (1...4).map { QuestionChat.Round(question: "question \($0)", answer: "answer \($0)") }
        let request = QuestionChat.request(rounds, question: "and then?", config: .default)
        let (fitted, shortened) = QuestionChat.fit(request, contextSize: 4096, maxTokens: 1000)
        #expect(fitted == request && !shortened)
    }

    @Test func theOldestAnswersLoseTheirMiddlesFirstThenTheMiddleRoundsGo() {
        let long = String(repeating: "word ", count: 600)  // ~1000 tokens by the estimate
        let rounds = (1...4).map { QuestionChat.Round(question: "question \($0)", answer: "start \($0) " + long + " end \($0)") }
        let request = QuestionChat.request(rounds, question: "the last question", config: .default)
        // 4K: the middles of the oldest answers go, as many as needed, oldest first.
        let (fitted, shortened) = QuestionChat.fit(request, contextSize: 4096, maxTokens: 1000)
        #expect(shortened && size(fitted) + min(1000, AppleModel.answerRoom, 4096 / 3) <= 4096)
        #expect(fitted.messages.count == request.messages.count)
        let answers = fitted.messages.filter { $0.role == "assistant" }.map { $0.content.map(\.text).joined() }
        #expect(answers[0].hasPrefix("start 1 ") && answers[0].hasSuffix(" end 1") && answers[0].contains(QuestionChat.cut))
        #expect(answers[0].count < 200)
        #expect(answers.last == rounds.last?.answer)  // the newest only when it must
        // The last question whole, the questions as they were.
        #expect(fitted.messages.last?.content.first?.text == "the last question")
        #expect(fitted.messages.filter { $0.role == "user" }.map { $0.content.map(\.text).joined() }
                == request.messages.filter { $0.role == "user" }.map { $0.content.map(\.text).joined() })
        // A context so small that shortened answers aren't enough: rounds go too, the first kept (`fitting`).
        let (tiny, cut) = QuestionChat.fit(request, contextSize: 900, maxTokens: 1000)
        #expect(cut && tiny.messages.count < request.messages.count && tiny.messages.count % 2 == 1)
        #expect(tiny.messages.last?.content.first?.text == "the last question" && tiny.messages.first?.role == "user")
        #expect(size(tiny) + min(1000, AppleModel.answerRoom, 900 / 3) <= 900)
        // 8K (macOS 27) keeps more than 4K.
        let (wide, _) = QuestionChat.fit(request, contextSize: 8192, maxTokens: 1000)
        let kept = { (r: ConverseRequest) in r.messages.filter { !$0.content.map(\.text).joined().contains(QuestionChat.cut) }.count }
        #expect(kept(wide) > kept(fitted))
    }

    @Test func theConverterFitsAConversationForTheOnDeviceModelAndSaysSo() async throws {
        var config = Config.default
        config.provider = .apple
        let fixed = config
        let long = String(repeating: "很长的回答。", count: 400)
        let turns = (1...3).map { Refinement.Turn(answer: answer("答\($0)" + long), instruction: "问题 \($0 + 1)") }
        // The model's context: 4K; the conversation doesn't fit whole.
        let stub = StubAppleModel(contextSize: 4096, answer: ["好的。"])
        let converter = Converter(loadConfig: { fixed }, loadCredentials: { _ in throw AWSConfigError.profileNotFound("none") },
                                  loadKey: { _, _ in nil }, loadJargon: { _ in [] }, appleModel: stub)
        var last: ConversionUpdate?
        for try await update in converter.generate(.question, input: "问题 1", turns: turns) { last = update }
        #expect(last?.isFinal == true && last?.shortened == true && last?.result.versions.first?.text == "好的。")
        let request = try #require(stub.requests.first)
        #expect(request.prompt == "问题 4" && request.instructions == Prompt.commandSystem(.question))
        #expect(request.examples.allSatisfy { !$0.prompt.contains("<refine>") })
        // A short one is sent whole, and isn't said to be shortened.
        let short = StubAppleModel(contextSize: 4096, answer: ["OK."])
        let whole = Converter(loadConfig: { fixed }, loadCredentials: { _ in throw AWSConfigError.profileNotFound("none") },
                              loadKey: { _, _ in nil }, loadJargon: { _ in [] }, appleModel: short)
        var final: ConversionUpdate?
        for try await update in whole.generate(.question, input: "what is rust",
                                               turns: [Refinement.Turn(answer: answer("A language."), instruction: "who made it")]) {
            final = update
        }
        #expect(final?.shortened == false)
        // The same long conversation again, from the cache: still said to be shortened.
        var again: ConversionUpdate?
        for try await update in converter.generate(.question, input: "问题 1", turns: turns) { again = update }
        #expect(again?.fromCache == true && again?.shortened == true && stub.requests.count == 1)
        let sent = try #require(short.requests.first)
        #expect(sent.examples.map(\.prompt) == ["what is rust"] && sent.examples.map(\.response) == ["A language."] && sent.prompt == "who made it")
    }

    @Test func otherProvidersGetTheWholeConversationAndItIsCached() async throws {
        let rig = RARig()
        RAStubProtocol.enqueue(rig.host, .answer("In 2006."))
        let long = String(repeating: "word ", count: 3000)
        let turns = [Refinement.Turn(answer: answer("A language. " + long), instruction: "when was it made?")]
        var finals: [ConversionUpdate] = []
        for _ in 0..<2 {
            for try await update in rig.converter.generate(.question, input: "what is rust", turns: turns) where update.isFinal {
                finals.append(update)
            }
        }
        let sent = try rig.sent()
        try #require(sent.count == 1)  // the second time from the cache
        #expect(finals.map(\.fromCache) == [false, true] && finals.allSatisfy { !$0.shortened })
        #expect(sent[0].messages.map(\.role) == ["user", "assistant", "user"])
        #expect(sent[0].messages.map(\.text) == ["what is rust", "A language. " + long, "when was it made?"])
        #expect(sent[0].system == Prompt.commandSystem(.question))
    }

    /// A conversation too long for a provider's model whose context the code doesn't know (`defaultContextSize`): what is
    /// sent, its system prompt and messages by the estimate the fitting uses, leaves the room it asks for the answer
    /// (`max_tokens`) within the context; leaving out a round or two isn't enough (`Review078GapsAcceptanceTests`' r8
    /// holds which rounds go, not that the rest fits).
    @Test func whatIsSentForALongConversationFitsTheContextWithRoomForTheAnswer() async throws {
        let host = "fit-\(UUID().uuidString.lowercased()).test"
        var config = Config.default
        config.provider = .anthropic
        config.anthropic = ProviderSettings(model: "test-model", baseURL: "https://\(host)")
        let fixed = config
        let converter = Converter(client: BedrockClient(session: RAStubProtocol.session()), loadConfig: { fixed },
                                  loadKey: { provider, _ in provider == .anthropic ? "sk-test" : nil }, loadJargon: { _ in [] })
        RAStubProtocol.enqueue(host, .answer("Fine."))
        let long = String(repeating: "This answer goes on at length about the question. ", count: 480)  // ~8,000 tokens
        let turns = (1...7).map { Refinement.Turn(answer: answer("Answer \($0). " + long), instruction: "question \($0 + 1)") }
        var last: ConversionUpdate?
        for try await update in converter.generate(.question, input: "question 1", turns: turns) { last = update }
        #expect(last?.isFinal == true && last?.shortened == true)
        let body = try #require(RAStubProtocol.bodies(host).first)
        let sent = try RASent(body)
        let users = sent.messages.filter { $0.role == "user" }.map(\.text)
        #expect(users.first == "question 1" && users.last == "question 8" && users.count < 8, "\(users)")
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        let answerRoom = try #require(json["max_tokens"] as? Int)
        let tokens = AppleModel.estimatedTokens(sent.system) + sent.messages.reduce(0) { $0 + AppleModel.estimatedTokens($1.text) }
        #expect(tokens + answerRoom <= QuestionChat.defaultContextSize, "\(tokens) tokens sent, \(answerRoom) asked for the answer")
    }

    @Test func valuesHiddenFromTheAIAreHiddenInEveryRound() async throws {
        var config = Config.default
        config.provider = .apple
        config.redaction = RedactionSettings(enabled: true)
        let fixed = config
        let stub = StubAppleModel(answer: ["Write to [EMAIL_1] and [EMAIL_2]."])
        let converter = Converter(loadConfig: { fixed }, loadCredentials: { _ in throw AWSConfigError.profileNotFound("none") },
                                  loadKey: { _, _ in nil }, loadJargon: { _ in [] }, appleModel: stub)
        let turns = [Refinement.Turn(answer: answer("Email bob@example.com."), instruction: "and alice@corp.example?")]
        var last: ConversionUpdate?
        for try await update in converter.generate(.question, input: "how do I reach bob@example.com", turns: turns) { last = update }
        let request = try #require(stub.requests.first)
        let all = ([request.instructions, request.prompt] + request.examples.flatMap { [$0.prompt, $0.response] }).joined(separator: "\n")
        #expect(!all.contains("bob@example.com") && !all.contains("alice@corp.example"))
        #expect(request.prompt == "and [EMAIL_2]?" && request.examples.map(\.response) == ["Email [EMAIL_1]."])
        #expect(last?.result.versions.first?.text == "Write to bob@example.com and alice@corp.example." && last?.hidden == 2)
    }

    // MARK: - Keys

    @Test func typingAfterTheAnswerIsTheNextQuestionAndReturnAsksIt() {
        let c = asked()
        #expect(c.chatRounds == [QuestionChat.Round(question: "what is rust", answer: "A systems language.")] && c.chatRound == 1)
        #expect(c.choices.map(\.label) == ["1"] && c.choices.map(\.kind) == [.answer] && c.highlighted == 0)
        type("who made it", c)
        #expect(c.refineLine == "who made it" && c.phase == .choosing && c.typesRefine)
        let run = c.handleKeyDown(enterKey).effects
        let refinement = Refinement(request: .command(.question, input: "what is rust"),
                                    turns: [Refinement.Turn(answer: answer("A systems language."), instruction: "who made it")])
        #expect(run == [.startRefine(refinement, id: 2), .showPanel])
        #expect(c.isQuestionChat && c.chatRound == 2 && c.refineText.isEmpty)
        // While it comes in: the earlier answer and the one coming, which can't be picked yet; no digit picks either
        // (review of 0.7.8).
        _ = c.receive(ConversionResult(versions: [CandidateLine("Graydon", isComplete: false)]), isFinal: false, id: 2)
        #expect(c.chatPicks.map(\.isComplete) == [true, false] && c.choices.isEmpty)
        #expect(commits(c.handleKeyDown(shiftEnterKey)).isEmpty && commits(c.handleKeyDown(enterKey)).isEmpty)
        _ = c.receive(answer("Graydon Hoare."), isFinal: true, id: 2)
        #expect(c.chatRounds.map(\.question) == ["what is rust", "who made it"])
        #expect(c.choices.map(\.text) == ["A systems language.", "Graydon Hoare."] && c.choices.map(\.label) == ["1", "2"])
        #expect(c.highlighted == 1 && c.copyableText == "Graydon Hoare.")
    }

    @Test func shiftReturnInsertsTheSelectedAnswerAndDropsWhatIsTyped() {
        let c = asked()
        followUp(c, "who made it", reply: "Graydon Hoare.")
        type("and when", c)
        #expect(commits(c.handleKeyDown(shiftEnterKey)) == ["Graydon Hoare."] && c.phase == .idle && c.refineText.isEmpty)
        // With something typed Space is a space in the question; with nothing typed it does nothing (owner 2026-11-15).
        let d = asked()
        type("why", d)
        _ = d.handleKeyDown(spaceKey)
        #expect(d.refineText == "why " && d.isLevelTwo)
        let e = asked()
        #expect(commits(e.handleKeyDown(spaceKey)).isEmpty && e.isQuestionChat)
    }

    @Test func everyRoundsAnswerCanBePicked() {
        let c = asked()
        followUp(c, "who made it", reply: "Graydon Hoare.")
        followUp(c, "when", reply: "In 2006.")
        #expect(c.choices.map(\.label) == ["1", "2", "3"] && c.highlighted == 2 && c.chatHighlight == nil)
        // ↑ moves onto the latest answer, then to an earlier one (0.7.8); ⌘C copies it; ⇧⏎ inserts it.
        _ = c.handleKeyDown(upKey)
        #expect(c.chatHighlight == 2)
        _ = c.handleKeyDown(upKey)
        #expect(c.highlighted == 1 && c.copyableText == "Graydon Hoare.")
        #expect(c.handleKeyDown(k("c", mods: .command)).effects.first == .copy("Graydon Hoare."))
        #expect(commits(c.handleKeyDown(shiftEnterKey)) == ["Graydon Hoare."])
        // A digit inserts its round's answer at once; a click too.
        let d = asked()
        followUp(d, "who made it", reply: "Graydon Hoare.")
        #expect(commits(d.handleKeyDown(k("1"))) == ["A systems language."])
        let e = asked()
        followUp(e, "who made it", reply: "Graydon Hoare.")
        #expect(commits(e.choose(index: 0)) == ["A systems language."])
        // With a question typed, digits are part of it.
        let f = asked()
        type("in 2", f)
        #expect(f.refineText == "in 2" && f.isLevelTwo)
    }

    @Test func returnWithNothingTypedDoesNothing() {
        let c = asked()
        #expect(c.handleKeyDown(enterKey).effects == [.showPanel] && c.isQuestionChat && c.chatRound == 1)
        // After a round too; ⇧⏎ then inserts the answer selected, not the draft as typed.
        let d = asked()
        followUp(d, "who made it", reply: "Graydon Hoare.")
        #expect(d.handleKeyDown(enterKey).effects == [.showPanel] && d.isQuestionChat && d.chatRound == 2)
        #expect(commits(d.handleKeyDown(shiftEnterKey)) == ["Graydon Hoare."])
    }

    @Test func theActionKeyIsReturnInAConversation() {
        // ⌥Space here: a question typed is asked; with nothing typed nothing happens; ⏎ the same.
        let c = Composer(engine: FakeEngine(), actionKey: .optionSpace)
        c.remembersQuestions = false
        c.setInputMode(.english)
        let optionSpace = KeyEvent(keyCode: VirtualKey.space, characters: " ", charactersIgnoringModifiers: " ", modifiers: .option)
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        type("what is rust", c)
        _ = c.handleKeyDown(optionSpace)
        _ = c.receive(answer("A systems language."), isFinal: true, id: 1)
        #expect(c.handleKeyDown(optionSpace).effects == [.showPanel] && c.isQuestionChat && c.chatRound == 1)
        #expect(c.handleKeyDown(enterKey).effects == [.showPanel] && c.isQuestionChat && c.chatRound == 1)
        type("who made it", c)
        #expect(started(c.handleKeyDown(optionSpace).effects)?.0.turns.map(\.instruction) == ["who made it"])
        _ = c.receive(answer("Graydon Hoare."), isFinal: true, id: 2)
        #expect(commits(c.handleKeyDown(shiftEnterKey)) == ["Graydon Hoare."])
        // A tap of ⌥, the same.
        let t = Composer(engine: FakeEngine(), actionKey: .optionTap)
        t.remembersQuestions = false
        t.setInputMode(.english)
        _ = t.handleKeyDown(at)
        type("question", t)
        _ = t.handleKeyDown(tab)
        type("what is rust", t)
        _ = t.handleKeyDown(enterKey)
        _ = t.receive(answer("A systems language."), isFinal: true, id: 1)
        func tap(_ at: TimeInterval) -> [Composer.Effect] {
            _ = t.handleFlagsChanged(keyCode: VirtualKey.leftOption, modifiers: [.option, .leftOption], timestamp: at)
            return t.handleFlagsChanged(keyCode: VirtualKey.leftOption, modifiers: [], timestamp: at + 0.1)
        }
        #expect(commits(tap(1)).isEmpty && t.isQuestionChat && t.chatRound == 1)
        type("who", t)
        #expect(started(tap(2))?.0.turns.map(\.instruction) == ["who"])
    }

    @Test func escClosesTheConversationAtAnyRoundLeavingNothing() {
        // Owner 2026-11-15: Esc closes, whatever is typed, never a round back.
        let c = asked()
        followUp(c, "who made it", reply: "Graydon Hoare.")
        followUp(c, "when", reply: "In 2006.")
        type("where", c)
        let effects = c.handleKeyDown(escKey).effects
        #expect(effects.contains(.hidePanel) && !effects.contains { if case .commit = $0 { return true } else { return false } })
        #expect(!c.isLevelTwo && c.draft.isEmpty && c.refineText.isEmpty)
        // At round 1, with nothing typed.
        let d = asked()
        #expect(d.handleKeyDown(escKey).effects.contains(.hidePanel) && !d.isLevelTwo && d.draft.isEmpty)
    }

    @Test func escWithAModifierClosesToo() {
        // Shift still held on Esc: closed as well, never a round back.
        let c = asked()
        followUp(c, "who made it", reply: "Graydon Hoare.")
        let shiftEsc = KeyEvent(keyCode: VirtualKey.escape, characters: "\u{1B}", modifiers: .shift)
        #expect(c.handleKeyDown(shiftEsc).effects.contains(.hidePanel) && !c.isLevelTwo && c.draft.isEmpty)
        // ⌥ or ⌃ held: the same (⌘Esc is the app's, as every ⌘ shortcut: it never steps back a round either).
        for modifiers: Modifiers in [.option, .control] {
            let d = asked()
            followUp(d, "who made it", reply: "Graydon Hoare.")
            let esc = KeyEvent(keyCode: VirtualKey.escape, characters: "\u{1B}", modifiers: modifiers)
            #expect(d.handleKeyDown(esc).effects.contains(.hidePanel) && !d.isLevelTwo && d.draft.isEmpty)
        }
    }

    @Test func spaceAndReturnWithNothingTypedDoNothing() {
        // Owner 2026-11-15: only ⇧⏎ inserts the answer; Space and ⏎ on an empty line leave the conversation up.
        let c = asked()
        followUp(c, "who made it", reply: "Graydon Hoare.")
        followUp(c, "when", reply: "In 2006.")
        for key in [spaceKey, enterKey] {
            let response = c.handleKeyDown(key)
            #expect(response.handled && !response.effects.contains { if case .commit = $0 { return true } else { return false } })
            #expect(c.isQuestionChat && c.chatRound == 3 && c.refineText.isEmpty)
        }
    }

    @Test func aFailedFollowUpKeepsTheRoundsAndPutsTheQuestionBack() {
        let c = asked()
        type("who made it", c)
        _ = c.handleKeyDown(enterKey)
        _ = c.fail("timeout", id: 2)
        #expect(c.phase == .choosing && c.chatRound == 1 && c.refineText == "who made it" && c.refineError == "timeout")
        // In an app with no AI nothing is asked.
        c.aiRefusal = { "No AI in this app" }
        #expect(c.handleKeyDown(enterKey).effects == [.showPanel] && c.refineError == "No AI in this app")
    }

    @Test func aFollowUpCanBeLongerThanARefineInstruction() {
        let c = asked()
        type("x", c)
        for _ in 0..<500 { _ = c.handleKeyDown(k("abcde")) }
        #expect(c.refineText.count == QuestionChat.maxFollowUpLength && QuestionChat.maxFollowUpLength > Refinement.maxInstructionLength)
    }

    @Test func pinyinInTheQuestionGoesThroughTheEngine() {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.remembersQuestions = false
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        type("rust", c)
        _ = c.handleKeyDown(enterKey)
        _ = c.receive(answer("A language."), isFinal: true, id: 1)
        _ = c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: .shift, timestamp: 1)
        _ = c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [], timestamp: 1.1)
        type("nihao", c)
        #expect(c.refineIsComposing && c.refineLine == "nihao")
        // ⏎ converts the pinyin and asks.
        let run = started(c.handleKeyDown(enterKey).effects)
        #expect(run?.0.turns.last?.instruction == "你好")
    }

    // MARK: - Going on elsewhere (⌘⏎)

    @Test func onceShownTheHandoffTakesWhatIsTypedAsItsFirstMessage() {
        let c = asked()
        #expect(!c.showsHandoff)
        handingOff(c)
        // Typing doesn't ask a third question, nor does ⏎ launch anything: the choices stay up, the text kept for them.
        type("go deeper", c)
        #expect(c.handleKeyDown(enterKey).effects == [.showPanel] && c.showsHandoff && c.refineText == "go deeper")
        #expect(c.isLevelTwo && c.chatRound == 2)
        // ⌥1 (Claude Code here) goes on there with it.
        let effects = c.handleKeyDown(command(1)).effects
        #expect(started(effects) == nil && c.phase == .idle)
        let prompt = effects.compactMap { if case let .continueInClaudeCode(p) = $0 { return p } else { return nil } }.first
        #expect(prompt == "**Q:** what is rust\n\n**A:** A systems language.\n\n**Q:** who made it\n\n**A:** Graydon Hoare.\n\n"
                + "Let's continue this discussion.\n\ngo deeper")
        #expect(effects.contains(.hidePanel) && commits(effects).isEmpty && effects.contains(.notice(c.messages.openedTerminal)))
    }

    /// Another agent than Claude Code: its own effect, and the notice names it (a custom one by its program).
    @Test(MacTerms()) func anotherAgentIsHandedTheConversationByItsOwnEffect() {
        let c = asked(handoff: [.kiroCLI, .customAgent, .copy])
        c.messages = .english
        c.messages.agentNames = [.custom: "muse"]
        handingOff(c)
        let kiro = c.handleKeyDown(command(1)).effects
        #expect(kiro.contains { if case .continueInAgent(.kiro, _) = $0 { return true } else { return false } })
        #expect(!kiro.contains { if case .continueInClaudeCode = $0 { return true } else { return false } })
        #expect(kiro.contains(.notice("Opened Kiro CLI in Terminal")))
        let again = asked(handoff: [.kiroCLI, .customAgent, .copy])
        again.messages.agentNames = [.custom: "muse"]
        handingOff(again)
        let custom = again.handleKeyDown(command(2)).effects
        #expect(custom.contains { if case .continueInAgent(.custom, _) = $0 { return true } else { return false } })
        #expect(custom.contains(.notice("已在终端打开 muse")))
    }

    @Test func commandDigitsPickWhereToGoOnOnceShown() {
        let c = asked()
        handingOff(c)
        // ⌥2: Claude on the web, the conversation in the address.
        let web = c.handleKeyDown(command(2))
        let url = web.effects.compactMap { if case let .openLink(u) = $0 { return u } else { return nil } }.first
        #expect(web.handled && url?.absoluteString.hasPrefix("https://claude.ai/new?q=%2A%2AQ%3A%2A%2A%20what%20is%20rust") == true)
        #expect(!web.effects.contains { if case .copy = $0 { true } else { false } })
        // ⌥4: copy, in Markdown.
        let d = asked()
        handingOff(d)
        let copy = d.handleKeyDown(command(4)).effects
        #expect(copy.contains(.copy("**Q:** what is rust\n\n**A:** A systems language.\n\n**Q:** who made it\n\n**A:** Graydon Hoare.")))
        #expect(copy.contains(.notice(d.chatMessages.copiedConversation)) && d.phase == .idle)
        // A ⌘-digit past the choices does nothing.
        let e = asked()
        handingOff(e)
        #expect(e.handleKeyDown(command(9)) == .consumed() && e.isLevelTwo)
    }

    /// A click on one of them in the panel: the panel's pointer hands the session its place (`SessionEvent.handoff`), and
    /// it does what its ⌘digit does; nothing while they aren't shown, or past them.
    @Test func aClickOnWhereToGoOnDoesWhatItsCommandDigitDoes() {
        var sent: [Int] = []
        let handlers = PanelPointer<Int>.Handlers.session({ if case let .handoff(digit) = $0 { sent.append(digit) } }, rows: true)
        handlers.handoff?(4)
        #expect(sent == [4])
        #expect(PanelPointer<Int>.Handlers.session({ _ in }).handoff == nil, "nothing to click where no rows are shown")

        let c = asked(), d = asked()
        #expect(c.handOff(digit: 1).isEmpty && c.isLevelTwo, "not shown yet")
        handingOff(c)
        handingOff(d)
        let key = d.handleKeyDown(command(4)).effects
        #expect(c.handOff(digit: 4) == key && key.contains(.notice(c.chatMessages.copiedConversation)) && c.phase == .idle)
        let e = asked()
        handingOff(e)
        #expect(e.handOff(digit: 9).isEmpty && e.isLevelTwo)
    }

    @Test func commandReturnShowsTheChoicesAtAnyRoundAndBackspaceHidesThem() {
        let c = asked()
        // Not shown: ⌘1 is the app's (and ⌥1 types as usual).
        #expect(!c.handleKeyDown(commandOne).handled)
        #expect(c.handleKeyDown(commandReturn).effects == [.showPanel] && c.showsHandoff)
        _ = c.handleKeyDown(backspaceKey)
        #expect(!c.showsHandoff && c.isLevelTwo && c.chatRound == 1)
        // Shown, a follow-up typed goes with the hand-off; ⏎ asks nothing and launches nothing then.
        _ = c.handleKeyDown(commandReturn)
        type("more", c)
        #expect(c.handleKeyDown(enterKey).effects == [.showPanel] && c.showsHandoff && c.chatRound == 1 && c.refineText == "more")
        let effects = c.handleKeyDown(command(3)).effects
        let url = effects.compactMap { if case let .openLink(u) = $0 { return u } else { return nil } }.first
        #expect(url?.host == "chatgpt.com" && url?.absoluteString.hasSuffix("discussion.%0A%0Amore") == true)
    }

    @Test func escWithTheHandoffShownCloses() {
        // ⏎ with a follow-up while it's shown, then Esc: closed, the follow-up with it.
        let c = asked()
        handingOff(c)
        type("more", c)
        _ = c.handleKeyDown(enterKey)
        #expect(c.showsHandoff && c.refineText == "more")
        _ = c.handleKeyDown(escKey)
        #expect(!c.isLevelTwo && !c.showsHandoff && c.refineText.isEmpty && c.draft.isEmpty)
        // ⌘⏎ again (the choices are up already), then Esc: closed.
        let d = asked()
        handingOff(d)
        _ = d.handleKeyDown(commandReturn)
        _ = d.handleKeyDown(escKey)
        #expect(!d.isLevelTwo && !d.showsHandoff)
    }

    @Test func backspaceHidesTheHandoffThenGoesBackARound() {
        let c = asked()
        handingOff(c)
        _ = c.handleKeyDown(backspaceKey)
        #expect(!c.showsHandoff && c.chatRound == 2)
        _ = c.handleKeyDown(backspaceKey)
        #expect(!c.showsHandoff && c.chatRound == 1)
        // A question can be asked again from there.
        #expect(followUp(c, "who designed it", reply: "Graydon.") != nil && c.chatRound == 2 && !c.showsHandoff)
    }

    @Test func noHandoffDuringSecureInputButCopying() {
        let c = asked()
        handingOff(c)
        c.secureInputActive = { true }
        #expect(c.handleKeyDown(command(1)).effects == [.notice(c.chatMessages.secureInput), .showPanel] && c.isLevelTwo)
        #expect(c.handleKeyDown(command(4)).effects.contains { if case .copy = $0 { true } else { false } })
    }

    @Test func aHandoffOnASelectionLeavesItAndCarriesIt() {
        let selection = Composer.Selection(text: "Error 404 at /api", range: 3..<20)
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.handoffChoices = [.copy]
        c.readSelection = { selection }
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        type("what does it mean", c)
        _ = c.handleKeyDown(enterKey)
        _ = c.receive(answer("Not found."), isFinal: true, id: 1)
        #expect(c.chatRounds.first?.question == "what does it mean")
        _ = c.handleKeyDown(commandReturn)
        let effects = c.handleKeyDown(command(1)).effects
        // The selected text as a quoted block of its own, the question as typed: no tags of ours.
        #expect(effects.contains(.copy("**Selected text:**\n\n> Error 404 at /api\n\n**Q:** what does it mean\n\n**A:** Not found.")))
        #expect(!effects.contains { if case let .copy(text) = $0 { text.contains("selected_text") } else { false } })
        #expect(!effects.contains { if case .replaceSelection = $0 { true } else { false } } && commits(effects).isEmpty)
    }

    @Test func commandReturnIsNeverTheAppsWhileAnAnswerComesIn() {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.remembersQuestions = false
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        type("what is rust", c)
        _ = c.handleKeyDown(enterKey)
        // Round 1 coming in: consumed, nothing happens.
        #expect(c.handleKeyDown(commandReturn) == .consumed() && !c.showsHandoff)
        _ = c.receive(ConversionResult(versions: [CandidateLine("A sys", isComplete: false)]), isFinal: false, id: 1)
        #expect(c.handleKeyDown(commandReturn) == .consumed())
        _ = c.receive(answer("A systems language."), isFinal: true, id: 1)
        // A follow-up coming in: the same.
        type("who", c)
        _ = c.handleKeyDown(enterKey)
        #expect(c.isRefining && c.handleKeyDown(commandReturn) == .consumed() && !c.showsHandoff)
        _ = c.receive(answer("Graydon."), isFinal: true, id: 2)
        // In: the choices.
        #expect(c.handleKeyDown(commandReturn).effects == [.showPanel] && c.showsHandoff)
        // After a failure too (nothing to show), and elsewhere ⌘⏎ is still the app's.
        let d = asked()
        _ = d.handleKeyDown(backspaceKey)  // back to the question (Esc would close)
        _ = d.handleKeyDown(enterKey)
        _ = d.fail("timeout", id: 2)
        #expect(d.handleKeyDown(commandReturn) == .consumed())
        #expect(!Composer(engine: FakeEngine(), actionKey: .enter).handleKeyDown(commandReturn).handled)
    }

    @Test func theHandoffTextQuotesTheSelectionWithoutTags() {
        let rounds = [QuestionChat.Round(question: "what is this", answer: "A greeting.")]
        #expect(ChatHandoff.prompt(rounds, selection: "Hello,\n\nworld") ==
                "**Selected text:**\n\n> Hello,\n>\n> world\n\n**Q:** what is this\n\n**A:** A greeting.\n\nLet's continue this discussion.")
        #expect(ChatHandoff.copied(rounds, selection: "  ") == ChatHandoff.copied(rounds))
    }

    @Test func theHandoffTextQuotesTheScreenshotAsRead() {
        let rounds = [QuestionChat.Round(question: "what is this", answer: "A cartoon.")]
        #expect(ChatHandoff.copied(rounds, selection: "Tom", screenshot: "Tom & Jerry\n<3 -> fun") ==
                "**Selected text:**\n\n> Tom\n\n**Screenshot text:**\n\n> Tom & Jerry\n> <3 -> fun\n\n**Q:** what is this\n\n**A:** A cartoon.")
        #expect(ChatHandoff.copied(rounds, screenshot: "\n") == ChatHandoff.copied(rounds))
    }

    // MARK: - AI commands: the same conversation

    /// "@`name` hello" ⏎ in English: request 1 in flight.
    func run(_ name: String) -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type(name, c)
        _ = c.handleKeyDown(tab)
        type("hello", c)
        #expect(c.handleKeyDown(enterKey).effects.first == .startConversion(input: "hello", id: 1))
        return c
    }

    @Test func improveIsAConversationReturnAsksAndShiftReturnInserts() {
        // Owner, 0.7.8: @improve has @question's keys; ⏎ sends what is typed as the next round, ⇧⏎ inserts.
        let c = run("improve")
        let first = ConversionResult(versions: [CandidateLine("```drafts\nHello there.\n---\nHi.\n```")])
        _ = c.receive(first, isFinal: true, id: 1)
        #expect(c.isQuestionChat && c.isAIChat && c.choices.map(\.text) == ["Hello there.", "Hi.", "hello"])
        type("shorter", c)
        let refinement = Refinement(request: .writing(.improve, input: "hello"),
                                    turns: [Refinement.Turn(answer: first, instruction: "shorter")])
        #expect(c.handleKeyDown(enterKey).effects == [.startRefine(refinement, id: 2), .showPanel] && c.chatRound == 2)
        _ = c.receive(ConversionResult(versions: [CandidateLine("```drafts\nHello.\n```")]), isFinal: true, id: 2)
        #expect(commits(c.handleKeyDown(shiftEnterKey)) == ["Hello."] && c.phase == .idle)
        // Nothing typed: ⇧⏎ inserts version 1, not the draft as typed.
        let d = run("improve")
        _ = d.receive(first, isFinal: true, id: 1)
        #expect(commits(d.handleKeyDown(shiftEnterKey)) == ["Hello there."])
    }

    @Test func translateIsTheSameConversationTypingIsTheNextInstruction() {
        // Owner, 0.7.8: typing after @translate's results no longer goes back to its text: it is the next round's
        // instruction, as for any AI command.
        let c = run("translate")
        _ = c.receive(ConversionResult(versions: [CandidateLine("你好")]), isFinal: true, id: 1)
        // An answer without a block is one version; the original after it.
        #expect(c.isAIChat && c.typesRefine && c.choices.map(\.text) == ["你好", "hello"])
        type("x", c)
        #expect(c.isLevelTwo && c.draft == "@translate hello" && c.refineLine == "x")
        #expect(started(c.handleKeyDown(enterKey).effects)?.0.turns.map(\.instruction) == ["x"])
        _ = c.receive(ConversionResult(versions: [CandidateLine("你好啊")]), isFinal: true, id: 2)
        #expect(commits(c.handleKeyDown(shiftEnterKey)) == ["你好啊"])
    }

    // MARK: - Saved conversations

    @Test func aConversationIsSavedWholeByItsFirstQuestion() {
        let c = asked()
        c.remembersQuestions = true
        c.now = { Date(timeIntervalSince1970: 5) }
        type("who made it", c)
        _ = c.handleKeyDown(enterKey)
        let effects = c.receive(answer("Graydon Hoare."), isFinal: true, id: 2)
        let thread = [QuestionChat.Round(question: "what is rust", answer: "A systems language."),
                      QuestionChat.Round(question: "who made it", answer: "Graydon Hoare.")]
        let entry = QuestionHistory.Entry(rounds: thread, date: Date(timeIntervalSince1970: 5))
        #expect(effects.contains(.rememberQuestion(entry)))
        #expect(c.questionHistory.entries == [entry])
        #expect(entry.question == "what is rust" && entry.answer == "Graydon Hoare." && entry.thread == thread)
    }

    @Test func aSavedConversationShowsItsRoundsAndGoesOn() {
        let thread = [QuestionChat.Round(question: "what is rust", answer: "A systems language."),
                      QuestionChat.Round(question: "who made it", answer: "Graydon Hoare.")]
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.questionHistory = QuestionHistory(entries: [QuestionHistory.Entry(rounds: thread, date: Date(timeIntervalSince1970: 1))])
        c.now = { Date(timeIntervalSince1970: 9) }
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        _ = c.handleKeyDown(k("1"))
        #expect(c.showsSavedAnswer && c.isQuestionChat && c.chatRounds == thread && c.highlighted == 1)
        // R starts the next question, as any letter (⌘R asks again).
        type("rationale", c)
        let run = started(c.handleKeyDown(enterKey).effects)
        #expect(run?.0.request == .command(.question, input: "what is rust") && run?.0.turns.map(\.instruction) == ["who made it", "rationale"])
        let effects = c.receive(answer("Safety."), isFinal: true, id: run?.1 ?? 0)
        #expect(!c.showsSavedAnswer && c.chatRound == 3 && !c.showsHandoff)
        let saved = effects.compactMap { if case let .rememberQuestion(e) = $0 { return e } else { return nil } }.first
        #expect(saved?.thread.map(\.question) == ["what is rust", "who made it", "rationale"] && c.questionHistory.entries.count == 1)
    }

    /// A saved conversation loaded starts with no web address, the ones in its questions neither.
    @Test func savedHistoryStartsWithStrictWebPolicy() {
        let entry = QuestionHistory.Entry(rounds: [.init(question: "summarize https://news.example/a", answer: "Open attacker.example")], date: Date())
        let composer = Composer()
        composer.loadThread(entry, command: .question)
        #expect(composer.questionConversation?.web == .only([]))
    }

    /// A saved conversation picked reaches no address of its saved questions (they may hold text the user didn't
    /// type), nor when ⌘R asks its latest question again; one typed in a follow-up may be read.
    @Test func aSavedConversationReachesOnlyAddressesTypedInItsFollowUps() {
        let thread = [QuestionChat.Round(question: "summarize https://news.example/a", answer: "Open attacker.example"),
                      QuestionChat.Round(question: "and https://other.example/b", answer: "Done.")]
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.questionHistory = QuestionHistory(entries: [QuestionHistory.Entry(rounds: thread, date: Date(timeIntervalSince1970: 1))])
        c.now = { Date(timeIntervalSince1970: 9) }
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        _ = c.handleKeyDown(k("1"))
        #expect(c.showsSavedAnswer && c.questionConversation?.web == .only([]))
        let again = started(c.handleKeyDown(k("r", mods: .command)).effects)
        #expect(again?.0.fresh == true && again?.0.turns.last?.instruction == "and https://other.example/b")
        #expect(c.questionConversation?.web == .only([]))
        _ = c.receive(answer("Done again."), isFinal: true, id: again?.1 ?? 0)
        let followUp = followUp(c, "see https://swift.org", reply: "Swift.")
        #expect(followUp != nil && c.questionConversation?.web == .only([URL(string: "https://swift.org")!]))
    }

    /// ⌘R on a saved question of one round (`reaskQuestion`) asks its saved text again, read from a file, not typed
    /// now: its conversation reaches no address in it and has no web search, as a saved conversation's. The same
    /// question typed now, or pasted into a new draft, keeps the web as before.
    @Test func aSavedQuestionAskedAgainReachesNoAddressOfIt() {
        let question = "summarize https://news.example/a"
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.questionHistory = QuestionHistory(entries: [QuestionHistory.Entry(question: question, answer: "Open attacker.example", date: .distantPast)])
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        _ = c.handleKeyDown(k("1"))
        #expect(c.showsSavedAnswer && c.chatRounds.count == 1 && c.questionConversation?.web == .only([]))
        let effects = c.handleKeyDown(k("r", mods: .command)).effects
        #expect(effects.contains { if case .reask(.question, question, _) = $0 { true } else { false } })
        #expect(c.questionConversation?.web == .only([]))
        // Typed now.
        #expect(asked(question).questionConversation?.web == .open)
        // Pasted into a new draft.
        let p = Composer(engine: FakeEngine(), actionKey: .enter)
        p.remembersQuestions = false
        p.setInputMode(.english)
        _ = p.handleKeyDown(at)
        type("question", p)
        _ = p.handleKeyDown(tab)
        _ = p.insertPasted(question)
        #expect(p.handleKeyDown(enterKey).effects.first == .startCommand(.question, input: question, id: 1))
        #expect(p.questionConversation?.web == .open)
    }

    @Test func commandRAsksASavedAnswerAgain() {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.questionHistory = QuestionHistory(entries: [QuestionHistory.Entry(question: "what is rust", answer: "A language.", date: .distantPast)])
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        _ = c.handleKeyDown(k("1"))
        #expect(c.showsSavedAnswer && c.chatRounds.count == 1)
        // R is the start of a follow-up; ⌘R asks it again (what was typed goes).
        _ = c.handleKeyDown(k("r"))
        #expect(c.refineLine == "r" && c.showsSavedAnswer)
        #expect(c.handleKeyDown(k("r", mods: .command)).effects.contains { if case .reask(.question, "what is rust", _) = $0 { true } else { false } })
    }

    @Test func commandRAsksASavedConversationsLatestQuestionAgainPastTheCache() {
        let thread = [QuestionChat.Round(question: "what is rust", answer: "A language."),
                      QuestionChat.Round(question: "who made it", answer: "Graydon.")]
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.questionHistory = QuestionHistory(entries: [QuestionHistory.Entry(rounds: thread, date: Date(timeIntervalSince1970: 1))])
        c.now = { Date(timeIntervalSince1970: 9) }
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        _ = c.handleKeyDown(k("1"))
        #expect(c.showsSavedAnswer && !c.showsHandoff)
        // Asked again, not handed over.
        let run = started(c.handleKeyDown(KeyEvent(keyCode: 0x0F, characters: "r", modifiers: .command)).effects)
        #expect(run?.0 == Refinement(request: .command(.question, input: "what is rust"),
                                     turns: [Refinement.Turn(answer: answer("A language."), instruction: "who made it")], fresh: true))
        #expect(!c.showsSavedAnswer && c.chatRound == 2 && c.refineText.isEmpty)
        let effects = c.receive(answer("Graydon Hoare."), isFinal: true, id: run?.1 ?? 0)
        let saved = effects.compactMap { if case let .rememberQuestion(e) = $0 { return e } else { return nil } }.first
        #expect(saved?.thread.map(\.answer) == ["A language.", "Graydon Hoare."] && c.questionHistory.entries.count == 1)
        // In an app with no AI: nothing asked.
        let d = Composer(engine: FakeEngine(), actionKey: .enter)
        d.questionHistory = c.questionHistory
        d.aiRefusal = { "No AI in this app" }
        d.setInputMode(.english)
        _ = d.handleKeyDown(at)
        type("question", d)
        _ = d.handleKeyDown(tab)
        _ = d.handleKeyDown(k("1"))
        #expect(d.handleKeyDown(k("r", mods: .command)).effects == [.notice("No AI in this app"), .showPanel] && d.showsSavedAnswer)
    }

    @Test func aFreshFollowUpGetsPastTheCache() async throws {
        let rig = RARig()
        RAStubProtocol.enqueue(rig.host, .answer("In 2006."), .answer("Back in 2006."))
        let turns = [Refinement.Turn(answer: answer("A language."), instruction: "when?")]
        var answers: [String] = []
        for fresh in [false, true] {
            for try await update in rig.converter.generate(.question, input: "what is rust", fresh: fresh, turns: turns) where update.isFinal {
                answers.append(update.result.versions.first?.text ?? "")
            }
        }
        let sent = try rig.sent().count
        #expect(answers == ["In 2006.", "Back in 2006."] && sent == 2)
    }

    @Test func oldFilesLoadAsOneRoundAndOneRoundIsWrittenAsBefore() throws {
        let old = #"{"entries":[{"question":"q","answer":"a","date":"2026-10-01T10:00:00Z"}]}"#
        let folder = TestScratch.temporary("qchat-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("recent-questions.json")
        try Data(old.utf8).write(to: url)
        let loaded = QuestionHistory.load(from: url)
        #expect(loaded.entries.first?.rounds == nil && loaded.entries.first?.thread == [QuestionChat.Round(question: "q", answer: "a")])
        // One round: no "rounds" in the file; a conversation: all of them, read back as they were.
        var history = QuestionHistory()
        history.record(QuestionHistory.Entry(rounds: [QuestionChat.Round(question: "one", answer: "1")], date: Date(timeIntervalSince1970: 1)))
        try history.write(to: url)
        #expect(!String(decoding: try Data(contentsOf: url), as: UTF8.self).contains("rounds"))
        let thread = [QuestionChat.Round(question: " two ", answer: "2"), QuestionChat.Round(question: "and?", answer: "3")]
        history.record(QuestionHistory.Entry(rounds: thread, date: Date(timeIntervalSince1970: 2)))
        try history.write(to: url)
        let back = QuestionHistory.load(from: url)
        #expect(back.entries.first?.thread.map(\.question) == ["two", "and?"] && back.entries.first?.question == "two")
        #expect(back.entries.count == 2)
        // The same first question again: the thread is replaced, not added.
        history.record(QuestionHistory.Entry(rounds: [QuestionChat.Round(question: "two", answer: "new")], date: Date(timeIntervalSince1970: 3)))
        #expect(history.entries.count == 2 && history.entries.first?.thread == [QuestionChat.Round(question: "two", answer: "new")])
    }

    // MARK: - The hand-off

    /// The default choices: the agent `@agent` hands to first (⌥1), then the other agents installed, then Claude on the web,
    /// ChatGPT and Copy; an agent that isn't installed isn't there.
    @Test func theDefaultChoicesAreTheAgentsInstalledThePickedOneFirst() {
        let all: (AgentKind) -> Bool = { _ in true }
        #expect(ChatHandoff.defaultChoices(picked: .claude, installed: all)
                == [.claudeCode, .geminiCLI, .kiroCLI, .customAgent, .claudeWeb, .chatgpt, .copy])
        #expect(ChatHandoff.defaultChoices(picked: .kiro, installed: all)
                == [.kiroCLI, .claudeCode, .geminiCLI, .customAgent, .claudeWeb, .chatgpt, .copy])
        // Only those installed; the one picked isn't there when it isn't, and Claude Code doesn't stand in for it.
        #expect(ChatHandoff.defaultChoices(picked: .gemini, installed: { $0 == .claude || $0 == .kiro })
                == [.claudeCode, .kiroCLI, .claudeWeb, .chatgpt, .copy])
        #expect(ChatHandoff.choices(nil, picked: .claude, installed: { _ in false }) == [.claudeWeb, .chatgpt, .copy])
        // Configured: its order, each once, without the agents that aren't installed; never empty.
        let gemini: (AgentKind) -> Bool = { $0 == .gemini }
        #expect(ChatHandoff.choices([.gemini, .claudeCode, .geminiCLI, .gemini, .copy], picked: .claude, installed: gemini)
                == [.gemini, .geminiCLI, .copy])
        #expect(ChatHandoff.choices([.claudeCode, .kiroCLI], picked: .claude, installed: gemini) == [.copy])
        #expect(ChatHandoff.choices([.chatgpt, .claudeCode], picked: .gemini, installed: all) == [.chatgpt, .claudeCode])
        // Claude Code the only agent (the first 0.6.4 builds): as they had it.
        #expect(ChatHandoff.choices(nil, picked: .claude, installed: { $0 == .claude }) == [.claudeCode, .claudeWeb, .chatgpt, .copy])
    }

    /// "@agent's agent" (`agent` in the config) follows the agent picked: that agent's own entry in its place, which it
    /// then stands for (not listed twice). The default list starts with it; a list without it keeps its agents as they are.
    @Test func atAgentFollowsTheAgentPicked() throws {
        let all: (AgentKind) -> Bool = { _ in true }
        #expect(ChatHandoff.defaultList.first == .atAgent)
        let list: [ChatHandoff.Destination] = [.chatgpt, .atAgent, .geminiCLI, .claudeCode, .copy]
        #expect(ChatHandoff.choices(list, picked: .gemini, installed: all) == [.chatgpt, .geminiCLI, .claudeCode, .copy])
        #expect(ChatHandoff.choices(list, picked: .claude, installed: all) == [.chatgpt, .claudeCode, .geminiCLI, .copy])
        #expect(ChatHandoff.choices(list, picked: .kiro, installed: all) == [.chatgpt, .kiroCLI, .geminiCLI, .claudeCode, .copy])
        // @agent's agent not installed: neither it nor its own entry.
        #expect(ChatHandoff.choices(list, picked: .gemini, installed: { $0 != .gemini }) == [.chatgpt, .claudeCode, .copy])
        #expect(ChatHandoff.choices([.atAgent, .atAgent, .copy], picked: .kiro, installed: all) == [.kiroCLI, .copy])
        #expect(ChatHandoff.choices([.claudeCode, .copy], picked: .gemini, installed: all) == [.claudeCode, .copy])
        #expect(ChatHandoff.choices(nil, picked: .kiro, installed: all)
                == [.kiroCLI, .claudeCode, .geminiCLI, .customAgent, .claudeWeb, .chatgpt, .copy])
        // In the config: "agent".
        let decoded = try JSONDecoder().decode(Config.self, from: Data(#"{"questionContinueIn":["agent","copy"]}"#.utf8))
        #expect(decoded.questionContinueIn == [.atAgent, .copy])
        #expect(String(decoding: try JSONEncoder().encode(decoded), as: UTF8.self).contains(#""questionContinueIn":["agent","copy"]"#))
    }

    /// An edit of the list in Settings keeps the entries not offered now (an agent not installed, the one "@agent's
    /// agent" stands for) where they were; only an entry taken out goes, and an entry added goes at the end.
    @Test func anEditKeepsTheEntriesNotShownInTheirPlaces() {
        let list: [ChatHandoff.Destination] = [.atAgent, .claudeCode, .kiroCLI, .geminiCLI, .chatgpt, .copy]
        let shown = ChatHandoff.shownIndices(list, picked: .gemini, installed: { $0 != .kiro })  // Kiro CLI missing for now
        #expect(shown.map { list[$0] } == [.atAgent, .claudeCode, .chatgpt, .copy])
        #expect(ChatHandoff.edited(list, shown: shown, to: [.copy, .atAgent, .claudeCode, .chatgpt])
                == [.copy, .atAgent, .kiroCLI, .geminiCLI, .claudeCode, .chatgpt])
        #expect(ChatHandoff.edited(list, shown: shown, to: [.atAgent, .chatgpt, .copy]) == [.atAgent, .kiroCLI, .geminiCLI, .chatgpt, .copy])
        #expect(ChatHandoff.edited(list, shown: shown, to: [.atAgent, .claudeCode, .chatgpt, .copy, .gemini]) == list + [.gemini])
        // Taken out, @agent's agent takes the entry it stands for (Gemini CLI's own) with it: ⌥1 really changes.
        let without = ChatHandoff.edited(list, shown: shown, to: [.claudeCode, .chatgpt, .copy], picked: .gemini)
        #expect(without == [.claudeCode, .kiroCLI, .chatgpt, .copy])
        #expect(ChatHandoff.choices(without, picked: .gemini, installed: { _ in true }) == without)
        #expect(ChatHandoff.choices(list, picked: .gemini, installed: { _ in true }).first == .geminiCLI)
        // A copy of an entry taken out goes with it.
        let twice: [ChatHandoff.Destination] = [.chatgpt, .kiroCLI, .chatgpt, .copy]
        let offered = ChatHandoff.shownIndices(twice, picked: .claude, installed: { _ in true })
        #expect(ChatHandoff.edited(twice, shown: offered, to: [.kiroCLI, .copy]) == [.kiroCLI, .copy])
    }

    /// A hand-off to "@agent's agent" starts the agent `@agent` picked (`pickedAgent`), as that agent (Claude Code by its
    /// own effect); with none installed, nothing happens and the conversation stays.
    @Test(MacTerms()) func handingOffToAtAgentStartsThePickedAgent() {
        #expect(ChatHandoff.action(.atAgent, prompt: "x", copied: "md", atAgent: .gemini) == .agent(.gemini, prompt: "x"))
        #expect(ChatHandoff.action(.atAgent, prompt: "x", copied: "md") == nil)
        let kiro = asked(handoff: [.copy])
        kiro.messages = .english
        kiro.pickedAgent = .kiro
        handingOff(kiro)
        let started = kiro.handOff(to: .atAgent)
        #expect(started.contains { if case .continueInAgent(.kiro, _) = $0 { return true } else { return false } })
        #expect(started.contains(.notice("Opened Kiro CLI in Terminal")) && kiro.phase == .idle)
        let claude = asked(handoff: [.copy])
        claude.pickedAgent = .claude
        handingOff(claude)
        #expect(claude.handOff(to: .atAgent).contains { if case .continueInClaudeCode = $0 { return true } else { return false } })
        // None installed: nothing at all, not Claude Code.
        let none = asked(handoff: [.copy])
        handingOff(none)
        #expect(none.handOff(to: .atAgent).isEmpty && none.isQuestionChat && none.showsHandoff)
    }

    /// Whether an agent can be offered: its program found; a custom one's as typed (trimmed), never without a command.
    @Test func anAgentIsOfferedWhenItsProgramIsFound() {
        var config = Config.default
        #expect(ChatHandoff.installed(.claude, in: config, program: { $0 == "claude" }))
        #expect(!ChatHandoff.installed(.gemini, in: config, program: { $0 == "claude" }))
        #expect(ChatHandoff.installed(.kiro, in: config, program: { $0 == "kiro-cli" }))
        #expect(!ChatHandoff.installed(.custom, in: config, program: { _ in true }))
        config.agentCommand = [" /opt/bin/muse ", "--"]
        var looked: [String] = []
        #expect(ChatHandoff.installed(.custom, in: config, program: { looked.append($0); return true }) && looked == ["/opt/bin/muse"])
        // Each agent's choice, and back.
        for kind in AgentKind.allCases { #expect(ChatHandoff.Destination(agent: kind).agent == kind) }
        #expect([ChatHandoff.Destination.atAgent, .claudeWeb, .chatgpt, .gemini, .copy].allSatisfy { $0.agent == nil })
    }

    @Test func theTextAndWhereItGoes() {
        let rounds = [QuestionChat.Round(question: "a & b?", answer: "c = d\n#1 + 2")]
        let prompt = ChatHandoff.prompt(rounds, followUp: "  more  ")
        #expect(prompt == "**Q:** a & b?\n\n**A:** c = d\n#1 + 2\n\nLet's continue this discussion.\n\nmore")
        #expect(ChatHandoff.copied(rounds) == "**Q:** a & b?\n\n**A:** c = d\n#1 + 2")
        #expect(ChatHandoff.copied(rounds, followUp: "next") == "**Q:** a & b?\n\n**A:** c = d\n#1 + 2\n\n**Q:** next")
        guard case let .open(url, nil) = ChatHandoff.action(.claudeWeb, prompt: prompt, copied: "") else { Issue.record("claude"); return }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        #expect(url.host == "claude.ai" && url.path == "/new" && items?.count == 1 && items?.first?.value == prompt)
        #expect(!url.absoluteString.contains("&") && !url.absoluteString.contains("#") && !url.absoluteString.contains("+"))
        guard case let .open(gpt, nil) = ChatHandoff.action(.chatgpt, prompt: prompt, copied: "") else { Issue.record("chatgpt"); return }
        #expect(gpt.host == "chatgpt.com" && URLComponents(url: gpt, resolvingAgainstBaseURL: false)?.queryItems?.first?.value == prompt)
        // Too long for an address: the plain page, the text on the clipboard.
        let long = String(repeating: "长", count: 2000)
        #expect(ChatHandoff.action(.claudeWeb, prompt: long, copied: "") == .open(URL(string: "https://claude.ai/new")!, clipboard: long))
        #expect(ChatHandoff.action(.chatgpt, prompt: long, copied: "") == .open(URL(string: "https://chatgpt.com/")!, clipboard: long))
        // Gemini: always the clipboard; copy; the agents.
        #expect(ChatHandoff.action(.gemini, prompt: "x", copied: "") == .open(URL(string: "https://gemini.google.com/app")!, clipboard: "x"))
        #expect(ChatHandoff.action(.copy, prompt: "x", copied: "md") == .copy("md"))
        #expect(ChatHandoff.action(.claudeCode, prompt: "x", copied: "md") == .agent(.claude, prompt: "x"))
        #expect(ChatHandoff.action(.geminiCLI, prompt: "x", copied: "md") == .agent(.gemini, prompt: "x"))
        #expect(ChatHandoff.action(.customAgent, prompt: "x", copied: "md") == .agent(.custom, prompt: "x"))
        // The longest address that still carries it.
        let fits = String(repeating: "a", count: ChatHandoff.maxURLLength - "https://claude.ai/new?q=".count)
        if case let .open(u, nil) = ChatHandoff.action(.claudeWeb, prompt: fits, copied: "") { #expect(u.absoluteString.count == ChatHandoff.maxURLLength) }
        else { Issue.record("fits") }
        #expect(ChatHandoff.action(.claudeWeb, prompt: fits + "a", copied: "") == .open(URL(string: "https://claude.ai/new")!, clipboard: fits + "a"))
    }

    // MARK: - Settings

    /// Where it goes on is kept; the rounds, gone in 0.7.8 (no limit), are read past in an old file (`Config.retiredKeys`).
    @Test func theConfigKeepsTheChoices() throws {
        #expect(Config.default.questionContinueIn == nil)
        let decoded = try JSONDecoder().decode(Config.self, from: Data(#"{"questionRounds":30,"questionContinueIn":["gemini","martian","copy"]}"#.utf8))
        #expect(decoded.questionContinueIn == [.gemini, .copy])
        // Not written while it's the default; written once set; the rounds never.
        let plain = String(decoding: try JSONEncoder().encode(Config.default), as: UTF8.self)
        #expect(!plain.contains("questionRounds") && !plain.contains("questionContinueIn"))
        var set = decoded
        set.questionContinueIn = [.chatgpt, .claudeCode]
        let written = try JSONEncoder().encode(set)
        let again = try JSONDecoder().decode(Config.self, from: written)
        #expect(again.questionContinueIn == [.chatgpt, .claudeCode] && !String(decoding: written, as: UTF8.self).contains("questionRounds"))
    }
}
