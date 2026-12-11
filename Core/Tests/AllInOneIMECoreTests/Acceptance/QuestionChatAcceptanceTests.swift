import Foundation
import os
import Testing
@testable import AllInOneIMECore

// Acceptance tests for the @question conversation (0.6.4) and its 0.7.3 answer keys, written from the spec
// (spec-question-chat.md with its CHANGE 1 and CHANGE 2, and the coordinator's decisions after it), independently of
// the implementation's own tests. Each test names the clause it checks ("conv" the conversation, "keys" CHANGE 1's keys,
// "req" the requests, "ctx" the context limit, "limit" the round limit, "handoff" continuing elsewhere, "hist" the
// history, "c2" CHANGE 2, "live" the live-data rule). 0.7.8 ("@question conversation: pickable drafts", the owner's,
// 2026-12-10) replaces two of its rules, and the tests that pinned them say so: after an answer the "continue" line is
// selected, no answer (point 3), and there is no round limit (point 8): "limit" now checks that none is left. The
// provider is a Claude API endpoint stubbed at the HTTP level (`QCStubProtocol`), so what was sent can be read back;
// `QCRig` does with the composer's effects what the input controller does.

// MARK: - A provider that records every request

/// Answers each request with "Answer: <the last user message as sent>" (or a reply queued for its host) as a streamed
/// Claude API answer, and keeps every body. Other wires get an error (their bodies are still kept).
final class QCStubProtocol: URLProtocol, @unchecked Sendable {
    enum Reply: Sendable {
        case answer(String)
        case status(Int)
    }

    private struct State {
        var replies: [String: [Reply]] = [:]
        var bodies: [String: [Data]] = [:]
    }

    private static let state = OSAllocatedUnfairLock(initialState: State())

    static func enqueue(_ host: String, _ replies: Reply...) {
        state.withLock { $0.replies[host, default: []] += replies }
    }

    static func bodies(_ host: String) -> [Data] { state.withLock { $0.bodies[host] ?? [] } }

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [QCStubProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    private static func body(of request: URLRequest) -> Data {
        if let data = request.httpBody { return data }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 8192)
        while true {
            let n = stream.read(&buffer, maxLength: buffer.count)
            if n <= 0 { break }
            data.append(buffer, count: n)
        }
        return data
    }

    static func sse(_ text: String) -> Data {
        let delta = try! JSONSerialization.data(withJSONObject: [
            "type": "content_block_delta", "index": 0, "delta": ["type": "text_delta", "text": text],
        ] as [String: Any])
        return Data([
            "event: message_start", #"data: {"type":"message_start","message":{"id":"msg_1"}}"#, "",
            "event: content_block_delta", "data: " + String(decoding: delta, as: UTF8.self), "",
            #"data: {"type":"message_delta","delta":{"stop_reason":"end_turn"}}"#, "",
            #"data: {"type":"message_stop"}"#, "", "",
        ].joined(separator: "\n").utf8)
    }

    override func startLoading() {
        let request = self.request
        let host = request.url?.host ?? ""
        let body = Self.body(of: request)
        let anthropic = request.url?.path.hasSuffix("/v1/messages") == true
        let reply = Self.state.withLock { state -> Reply in
            state.bodies[host, default: []].append(body)
            guard anthropic else { return .status(599) }
            guard var queue = state.replies[host], !queue.isEmpty else {
                return .answer("Answer: " + ((try? QCSent(body))?.lastUser ?? "?"))
            }
            let next = queue.removeFirst()
            state.replies[host] = queue
            return next
        }
        guard let url = request.url else { return }
        switch reply {
        case let .answer(text):
            let http = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": "text/event-stream"])!
            client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Self.sse(text))
        case let .status(code):
            let http = HTTPURLResponse(url: url, statusCode: code, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(#"{"type":"error","error":{"type":"api_error","message":"boom"}}"#.utf8))
        }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// A Claude API request as it was sent.
struct QCSent {
    var raw: Data
    var system: String
    /// (role, text), oldest first.
    var messages: [(role: String, text: String)]

    init(_ data: Data) throws {
        raw = data
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["messages"] as? [[String: Any]] else { throw CocoaError(.coderReadCorrupt) }
        system = json["system"] as? String ?? ""
        messages = list.map { message in
            let text: String
            if let s = message["content"] as? String { text = s }
            else if let parts = message["content"] as? [[String: Any]] { text = parts.compactMap { $0["text"] as? String }.joined() }
            else { text = "" }
            return (message["role"] as? String ?? "", text)
        }
    }

    var lastUser: String { messages.last { $0.role == "user" }?.text ?? "" }
    var body: String { String(decoding: raw, as: UTF8.self) }
}

// MARK: - Keys

private let qcAt = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
private let qcTab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")
private let qcShiftReturn = acceptanceShiftReturn
private let qcCommandReturn = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .command)
private let qcCommandC = KeyEvent(keyCode: 0x08, characters: "c", charactersIgnoringModifiers: "c", modifiers: .command)
private let qcOptionSpace = KeyEvent(keyCode: VirtualKey.space, characters: "\u{A0}", charactersIgnoringModifiers: " ", modifiers: .option)
private func qcOptionDigit(_ n: Int) -> KeyEvent {
    let codes: [UInt16] = [0x1D, 0x12, 0x13, 0x14, 0x15, 0x17, 0x16, 0x1A, 0x1C, 0x19]
    let characters = ["º", "¡", "™", "£", "¢", "∞", "§", "¶", "•", "ª"]
    return KeyEvent(keyCode: codes[n], characters: characters[n],
                    charactersIgnoringModifiers: String(n), modifiers: .option)
}

// MARK: - The input controller, stood in for

/// A composer with a fake pinyin engine, wired to a `Converter` whose provider is `QCStubProtocol` at `host`, and a
/// recent-questions file in a temp folder (never the user's).
final class QCRig {
    let host: String
    let converter: Converter
    let config: Config
    let directory: URL
    let historyURL: URL
    private(set) var engine = FakeEngine()
    private(set) var composer: Composer
    private let actionKey: ActionKey
    private let commands: [Command]
    private let selection: Composer.Selection?
    private let english: Bool
    /// The programs on this Mac ("claude", "gemini", "kiro-cli", a custom agent's): which agents are installed.
    let programs: Set<String>

    /// Secure input on: the composer is told, and requests are refused as the controller refuses them.
    var secure = false { didSet { let on = secure; composer.secureInputActive = { on } } }
    /// The app has no AI (`AppProfile.noAI`): the composer's refusal.
    var noAI: String? { didSet { let refusal = noAI; composer.aiRefusal = { refusal } } }
    /// `Config.rememberQuestions`.
    var rememberQuestions = true

    private(set) var log: [Composer.Effect] = []
    private(set) var committed: [String] = []
    private(set) var replaced: [String] = []
    private(set) var copied: [String] = []
    private(set) var opened: [URL] = []
    /// The agents started in Terminal with the conversation, in order (Claude Code by either effect).
    private(set) var launched: [(agent: AgentKind, prompt: String)] = []
    /// What Claude Code was started with.
    var claudeCode: [String] { launched.filter { $0.agent == .claude }.map(\.prompt) }
    private(set) var notices: [String] = []
    private(set) var updates: [ConversionUpdate] = []

    static let secureMessage = "Secure input is on: nothing was sent"

    init(actionKey: ActionKey = .enter, english: Bool = true, selection: Composer.Selection? = nil,
         commands: [Command] = Command.builtins, programs: Set<String> = ["claude"], history: QuestionHistory? = nil,
         historyJSON: String? = nil, configure: (inout Config) -> Void = { _ in }) {
        host = "qchat-\(UUID().uuidString.lowercased()).test"
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("qchat-acceptance-\(UUID().uuidString)")
        historyURL = directory.appendingPathComponent("recent-questions.json")
        precondition(historyURL.path != QuestionHistory.defaultURL.path)
        var config = Config.default
        config.provider = .anthropic
        config.anthropic = ProviderSettings(baseURL: "https://\(host)")
        config.openai = ProviderSettings(model: "test-model", baseURL: "https://\(host)/v1")
        configure(&config)
        self.config = config
        let fixed = config
        converter = Converter(client: BedrockClient(session: QCStubProtocol.session()), loadConfig: { fixed },
                              loadCredentials: { _ in throw CocoaError(.userCancelled) },
                              loadKey: { _, _ in "sk-test" }, loadJargon: { _ in [] })
        self.actionKey = actionKey
        self.commands = commands
        self.selection = selection
        self.english = english
        self.programs = programs
        composer = Composer(engine: engine, actionKey: actionKey)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let history { try? history.write(to: historyURL) }
        if let historyJSON { try? Data(historyJSON.utf8).write(to: historyURL) }
        setUp()
    }

    deinit { try? FileManager.default.removeItem(at: directory) }

    private func setUp() {
        composer.commands = commands
        if let selection { composer.readSelection = { selection } }
        if english { composer.setInputMode(.english) }
        // As the controller does: the choices from the config and the agents whose program is here, @agent's first; a
        // custom agent named by its program once it has a command.
        let config = self.config, programs = self.programs
        composer.handoffChoices = ChatHandoff.choices(config.questionContinueIn, picked: config.agent, installed: {
            ChatHandoff.installed($0, in: config, program: programs.contains)
        })
        composer.chatMessages = .english
        composer.messages.agentNames = AgentKind.custom.program(custom: config.agentCommand) == nil
            ? [:] : [.custom: AgentKind.custom.displayName(custom: config.agentCommand)]
        let on = secure
        composer.secureInputActive = { on }
        let refusal = noAI
        composer.aiRefusal = { refusal }
    }

    /// Another text field: a new composer, the same converter (its cache) and history file.
    func newField() {
        engine = FakeEngine()
        composer = Composer(engine: engine, actionKey: actionKey)
        setUp()
    }

    var c: Composer { composer }

    /// As the controller does before each key: the history, when nothing is being composed.
    private func reload() {
        guard !composer.isComposing else { return }
        composer.remembersQuestions = rememberQuestions
        composer.questionHistory = QuestionHistory.load(from: historyURL)
    }

    @discardableResult
    func key(_ event: KeyEvent) async -> [Composer.Effect] {
        reload()
        let out = composer.handleKeyDown(event).effects
        await perform(out)
        return out
    }

    /// Each character as a key (Space as the Space key).
    func type(_ text: String) async {
        for ch in text {
            if ch == " " { await key(spaceKey); continue }
            await key(KeyEvent(keyCode: 0, characters: String(ch), modifiers: ch.isUppercase ? .shift : []))
        }
    }

    @discardableResult
    func click(_ index: Int) async -> [Composer.Effect] {
        reload()
        let out = composer.choose(index: index)
        await perform(out)
        return out
    }

    func shiftTap(at t: Double) {
        _ = composer.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: .shift, timestamp: t)
        _ = composer.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [], timestamp: t + 0.1)
    }

    /// "@", the palette letters, Tab: "@name ".
    func pick(_ letters: String) async {
        await key(qcAt)
        await type(letters)
        await key(qcTab)
    }

    /// "@question <question>" ⏎, answered.
    func ask(_ question: String) async {
        await pick("q")
        #expect(composer.draft == "@question ")
        await type(question)
        await key(enterKey)
    }

    /// Types `question` after the answer shown and asks it with ⏎.
    @discardableResult
    func followUp(_ question: String) async -> [Composer.Effect] {
        await type(question)
        return await key(enterKey)
    }

    /// A conversation of `rounds` rounds: "q1", then "q2" … as follow-ups.
    func converse(_ rounds: Int) async {
        await ask("q1")
        for n in stride(from: 2, through: rounds, by: 1) { await followUp("q\(n)") }
    }

    var requests: [QCSent] { QCStubProtocol.bodies(host).compactMap { try? QCSent($0) } }
    var requestCount: Int { QCStubProtocol.bodies(host).count }
    var rawBodies: [Data] { QCStubProtocol.bodies(host) }
    var saved: QuestionHistory { QuestionHistory.load(from: historyURL) }
    var rows: [String] { composer.choices.filter { $0.kind != .original }.map(\.text) }
    var selected: String? { composer.choices.indices.contains(composer.highlighted) ? composer.choices[composer.highlighted].text : nil }
    /// The panel as the user sees it, in English.
    var panel: PanelModel { PanelPresenter(config: config, language: "en").model(for: composer) }
    /// The answer on the row the panel highlights; nil with no row highlighted (0.7.8: the "continue" line selected).
    var highlightedAnswer: String? { panel.highlighted == nil ? nil : selected }

    /// ↑ (or ↓) until the panel highlights the row of `answer`, at most `limit` presses: whether it got there.
    @discardableResult
    func highlight(_ answer: String, with arrow: KeyEvent = upKey, limit: Int = 12) async -> Bool {
        for _ in 0..<limit where highlightedAnswer != answer { await key(arrow) }
        return highlightedAnswer == answer
    }

    func perform(_ effects: [Composer.Effect]) async {
        for effect in effects {
            log.append(effect)
            switch effect {
            case let .startCommand(command, input, id):
                if secure { await perform(composer.fail(Self.secureMessage, id: id)); continue }
                await run(converter.generate(command, input: input), id: id)
            case let .reask(command, input, id):
                if secure { await perform(composer.fail(Self.secureMessage, id: id)); continue }
                await run(converter.generate(command, input: input, fresh: true), id: id)
            case let .startConversion(input, id):
                if secure { await perform(composer.fail(Self.secureMessage, id: id)); continue }
                let command = composer.activeCommand?.kind == .convert ? composer.activeCommand : nil
                let (mode, text) = WritingMode.parse(command, input)
                await run(converter.convert(text, mode: mode), id: id)
            case let .startRefine(refinement, id):
                if secure { await perform(composer.fail(Self.secureMessage, id: id)); continue }
                switch refinement.request {
                case let .writing(command, input):
                    let (mode, text) = WritingMode.parse(command?.kind == .convert ? command : nil, input)
                    await run(converter.convert(text, mode: mode, turns: refinement.turns), id: id)
                case let .command(command, input):
                    await run(converter.generate(command, input: input, fresh: refinement.fresh, turns: refinement.turns), id: id)
                }
            case let .rememberQuestion(entry):
                guard rememberQuestions, !secure else { continue }
                var history = QuestionHistory.load(from: historyURL)
                history.record(entry)
                try? history.write(to: historyURL)
            case let .commit(text): committed.append(text)
            case let .typeOut(text): committed.append(text)
            case let .replaceSelection(text, _): replaced.append(text)
            case let .copy(text): copied.append(text)
            case let .openLink(url): opened.append(url)
            case let .continueInClaudeCode(prompt): launched.append((.claude, prompt))
            case let .continueInAgent(agent, prompt): launched.append((agent, prompt))
            case let .notice(text): notices.append(text)
            default: break
            }
        }
    }

    private func run(_ stream: AsyncThrowingStream<ConversionUpdate, Error>, id: Int) async {
        do {
            for try await update in stream {
                updates.append(update)
                await perform(composer.receive(update.result, isFinal: update.isFinal, id: id))
            }
        } catch {
            await perform(composer.fail("failed: \(error)", id: id))
        }
    }

    /// Whether anything was asked of the model by `effects`.
    static func asks(_ effects: [Composer.Effect]) -> Bool {
        effects.contains {
            switch $0 {
            case .startRefine, .startCommand, .startConversion, .reask: return true
            default: return false
            }
        }
    }
}

/// Effects that touch the text field, hand the conversation over or start anything in Terminal.
func qcLeavesThePanel(_ effects: [Composer.Effect]) -> [Composer.Effect] {
    effects.filter {
        switch $0 {
        case .commit, .replaceSelection, .typeOut, .copy, .openLink, .cancelConversion: return true
        case .continueInClaudeCode, .continueInAgent, .runInTerminal, .launchInTerminal, .startBackgroundAgent: return true
        default: return false
        }
    }
}

/// ⌥ and the number of `destination` among the choices shown (⌥1 the first).
func qcOptionKey(for destination: ChatHandoff.Destination, in rig: QCRig) throws -> KeyEvent {
    let index = try #require(rig.c.handoffChoices.firstIndex(of: destination), "\(destination) not in \(rig.c.handoffChoices)")
    return qcOptionDigit(index + 1)
}

/// The answer the stub gives to `question` (sent as is).
func qcAnswer(_ question: String) -> String { "Answer: " + question }

/// @question's system prompt as release 0.6.3 sent it (55d496e).
let qcSystem063 = "The user is typing in a text field on a Mac, and your reply is inserted at their cursor as is. Reply in the "
    + "language of their message unless they ask for another. Write plain text: line breaks only where they help (code, "
    + "steps, a short list), and code as plain lines with its indentation, exactly as it would be pasted into a file. No "
    + "Markdown (no headings, bold, tables or code fences), no preamble such as \"Sure\" or \"Here is\", and no closing "
    + "remarks. Answer the user's question accurately and concisely: two or three sentences, unless the question asks for "
    + "more. If you are not sure, say so briefly."

/// "What is Rust?" as release 0.6.3 sent it, byte for byte: the Claude API, then OpenAI-compatible (55d496e).
let qcGolden063Anthropic = #"{"max_tokens":6096,"messages":[{"content":"What is Rust?","role":"user"}],"model":"claude-haiku-5-5","output_config":{"effort":"low"},"stream":true,"system":"The user is typing in a text field on a Mac, and your reply is inserted at their cursor as is. Reply in the language of their message unless they ask for another. Write plain text: line breaks only where they help (code, steps, a short list), and code as plain lines with its indentation, exactly as it would be pasted into a file. No Markdown (no headings, bold, tables or code fences), no preamble such as \"Sure\" or \"Here is\", and no closing remarks. Answer the user's question accurately and concisely: two or three sentences, unless the question asks for more. If you are not sure, say so briefly."}"#
let qcGolden063OpenAI = #"{"max_tokens":2000,"messages":[{"content":"The user is typing in a text field on a Mac, and your reply is inserted at their cursor as is. Reply in the language of their message unless they ask for another. Write plain text: line breaks only where they help (code, steps, a short list), and code as plain lines with its indentation, exactly as it would be pasted into a file. No Markdown (no headings, bold, tables or code fences), no preamble such as \"Sure\" or \"Here is\", and no closing remarks. Answer the user's question accurately and concisely: two or three sentences, unless the question asks for more. If you are not sure, say so briefly.","role":"system"},{"content":"What is Rust?","role":"user"}],"model":"test-model","stream":true}"#

/// What 0.6.4 adds after 0.6.3's @question system prompt (the live-data rule; since 0.7.8 the drafts rule after it), read
/// from a system prompt sent: nil when that prompt isn't 0.6.3's followed by " " and more.
func qcLiveRule(in system: String) -> String? {
    guard system.hasPrefix(qcSystem063 + " "), system.count > qcSystem063.count + 1 else { return nil }
    return String(system.dropFirst(qcSystem063.count + 1))
}

/// The rule's own words, as a live-data rule should have them: a few of its subjects, and that it can't check.
func qcLooksLikeTheLiveRule(_ rule: String) -> Bool {
    let lower = rule.lowercased()
    return ["weather", "news", "price", "score"].allSatisfy(lower.contains) && lower.contains("live information")
}

// MARK: - The tests

@Suite("QuestionChatAcceptance")
struct QuestionChatAcceptanceTests {

    // MARK: The conversation

    /// conv: the answer in, typing goes on as the next question (not a refine), ⏎ asks it, and the transcript grows a
    /// round at a time, oldest first, the latest answer selected.
    @Test func conv_typingAfterAnAnswerIsAFollowUpThatReturnAsksAndTheTranscriptGrows() async throws {
        let rig = QCRig()
        await rig.ask("what is rust")
        #expect(rig.requestCount == 1 && rig.c.isQuestionChat && rig.c.chatRound == 1)
        #expect(rig.c.chatRounds == [QuestionChat.Round(question: "what is rust", answer: qcAnswer("what is rust"))])
        // Typing: a line for the next question; nothing is sent yet.
        await rig.type("who made it")
        #expect(rig.c.refineLine == "who made it" && rig.requestCount == 1 && rig.c.isLevelTwo)
        let ask = await rig.key(enterKey)
        #expect(QCRig.asks(ask) && rig.requestCount == 2)
        #expect(rig.c.chatRound == 2 && rig.c.chatRounds.map(\.question) == ["what is rust", "who made it"])
        #expect(rig.c.chatRounds.map(\.answer) == [qcAnswer("what is rust"), qcAnswer("who made it")])
        #expect(rig.c.refineLine == nil || rig.c.refineLine == "")
        // A third round.
        await rig.followUp("when")
        #expect(rig.requestCount == 3 && rig.c.chatRound == 3)
        #expect(rig.c.chatRounds.map(\.question) == ["what is rust", "who made it", "when"])
        // Every round's answer is a row, numbered 1… in round order; the questions aren't rows; the latest is selected.
        #expect(rig.c.choices.map(\.text) == [qcAnswer("what is rust"), qcAnswer("who made it"), qcAnswer("when")])
        #expect(rig.c.choices.map(\.label) == ["1", "2", "3"])
        #expect(rig.selected == qcAnswer("when"))
        #expect(rig.committed.isEmpty)
    }

    /// conv: pinyin in the next question goes through the engine as usual; ⏎ asks what it makes.
    @Test func conv_aFollowUpCanBeTypedInPinyin() async throws {
        let rig = QCRig()
        await rig.ask("greet me")
        rig.shiftTap(at: 10)  // to Chinese
        await rig.type("nihao")
        #expect(rig.requestCount == 1)
        await rig.key(enterKey)
        #expect(rig.requestCount == 2)
        #expect(rig.requests.last?.lastUser == "你好", "sent \(rig.requests.last?.lastUser.debugDescription ?? "nil")")
        #expect(rig.c.chatRounds.last?.question == "你好")
    }

    /// CHANGE 1: Space while typing is a space in the question. Owner 2026-11-15: Space with nothing typed does nothing
    /// (it no longer inserts the selected answer): the conversation stays, nothing is asked; ⇧⏎ inserts it.
    @Test func keys_spaceIsASpaceWhileTypingAndDoesNothingWithNothingTyped() async throws {
        let rig = QCRig()
        await rig.ask("what is rust")
        await rig.type("who made")
        await rig.key(spaceKey)
        await rig.type("it")
        #expect(rig.c.refineLine == "who made it" && rig.committed.isEmpty)
        for _ in "who made it" { await rig.key(backspaceKey) }  // ⌫ clears it (Esc would close: owner 2026-11-15)
        #expect(rig.c.isLevelTwo && rig.c.refineText.isEmpty && rig.c.chatRound == 1 && rig.committed.isEmpty)
        let space = await rig.key(spaceKey)
        #expect(!QCRig.asks(space) && qcLeavesThePanel(space).isEmpty, "Space with nothing typed did: \(space)")
        #expect(rig.committed.isEmpty && rig.requestCount == 1)
        #expect(rig.c.isQuestionChat && rig.c.isLevelTwo && rig.c.chatRound == 1 && rig.c.refineText.isEmpty)
        await rig.key(qcShiftReturn)
        #expect(rig.committed == [qcAnswer("what is rust")] && !rig.c.isComposing)
    }

    /// ⇧⏎ inserts the selected answer even with a follow-up half typed, which is dropped (nothing asked).
    @Test func keys_shiftReturnInsertsTheSelectedAnswerAndDropsAHalfTypedFollowUp() async throws {
        let rig = QCRig()
        await rig.converse(2)
        await rig.type("and th")
        let insert = await rig.key(qcShiftReturn)
        #expect(!QCRig.asks(insert) && rig.requestCount == 2)
        #expect(rig.committed == [qcAnswer("q2")], "inserted \(rig.committed)")
        #expect(!rig.committed.joined().contains("and th") && !rig.c.isComposing)
    }

    /// CHANGE 1: any round's answer: a digit picks it and inserts it at once.
    @Test func keys_aDigitInsertsThatRoundsAnswer() async throws {
        for n in 1...3 {
            let rig = QCRig()
            await rig.converse(3)
            let pick = await rig.key(k(String(n)))
            #expect(!QCRig.asks(pick) && rig.committed == [qcAnswer("q\(n)")], "digit \(n): \(rig.committed)")
            #expect(!rig.c.isComposing)
        }
    }

    /// ↑/↓ move between the answers and ⇧⏎ inserts the one selected. 0.7.8 ("pickable drafts", point 3, the owner's):
    /// the selection starts on the "continue" line, no answer highlighted (it was the latest); ↑ moves into the answers,
    /// the row it lands on first is the implementer's; then ↑ goes to the earlier answer, ↓ to the later one.
    @Test func keys_upAndDownMoveBetweenAnswersAndShiftReturnInsertsIt() async throws {
        let rig = QCRig()
        await rig.converse(3)
        #expect(rig.highlightedAnswer == nil && rig.panel.highlighted == nil)
        await rig.key(upKey)
        let answers = ["q1", "q2", "q3"].map(qcAnswer)
        let entered = try #require(rig.highlightedAnswer.flatMap(answers.firstIndex(of:)), "↑ highlighted no answer")
        // From the latest (or the middle): ↑ the earlier one, ↓ back; from the first: ↓ the next, ↑ back.
        let (there, back) = entered > 0 ? (upKey, downKey) : (downKey, upKey)
        let other = entered > 0 ? entered - 1 : entered + 1
        await rig.key(there)
        #expect(rig.highlightedAnswer == answers[other])
        await rig.key(back)
        #expect(rig.highlightedAnswer == answers[entered])
        #expect(await rig.highlight(answers[0]) && rig.highlightedAnswer == qcAnswer("q1"))
        await rig.key(downKey)
        #expect(rig.highlightedAnswer == qcAnswer("q2"))
        await rig.key(qcShiftReturn)
        #expect(rig.committed == [qcAnswer("q2")] && rig.requestCount == 3)
    }

    /// CHANGE 1: clicking an answer inserts it.
    @Test func keys_clickingAnAnswerInsertsIt() async throws {
        let rig = QCRig()
        await rig.converse(3)
        await rig.click(0)
        #expect(rig.committed == [qcAnswer("q1")])
        let other = QCRig()
        await other.converse(3)
        await other.click(1)
        #expect(other.committed == [qcAnswer("q2")])
    }

    /// CHANGE 1: ⌘C copies the selected answer (the latest, or the one moved to), and the conversation stays up. 0.7.8
    /// (point 3): with the "continue" line selected, no row, "the latest" is what ⇧⏎ there inserts (point 4), the latest
    /// answer; ↑ moves into the answers (point 3), up to the first.
    @Test func keys_commandCCopiesTheSelectedAnswer() async throws {
        let rig = QCRig()
        await rig.converse(2)
        #expect(rig.highlightedAnswer == nil)
        await rig.key(qcCommandC)
        #expect(rig.copied == [qcAnswer("q2")] && rig.c.isQuestionChat && rig.committed.isEmpty)
        #expect(await rig.highlight(qcAnswer("q1")))
        await rig.key(qcCommandC)
        #expect(rig.copied == [qcAnswer("q2"), qcAnswer("q1")])
        #expect(rig.c.chatRound == 2 && rig.committed.isEmpty && rig.c.isQuestionChat)
    }

    /// CHANGE 1: a long answer (several lines) is one selectable item, inserted whole.
    @Test func keys_aLongAnswerIsOneItem() async throws {
        let rig = QCRig()
        let long = "Line one of the answer.\nLine two of the answer.\nLine three of the answer."
        QCStubProtocol.enqueue(rig.host, .answer(long))
        await rig.ask("explain")
        #expect(rig.c.choices.count == 1)
        await rig.key(qcShiftReturn)
        #expect(rig.committed.count == 1)
        #expect(rig.committed.first?.contains("Line one") == true && rig.committed.first?.contains("Line three") == true)
    }

    /// ⏎ with nothing typed inserts nothing and keeps the conversation panel.
    @Test func keys_returnWithNothingTypedKeepsTheConversation() async throws {
        let rig = QCRig()
        await rig.ask("what is rust")
        let out = await rig.key(enterKey)
        #expect(!QCRig.asks(out) && rig.requestCount == 1)
        #expect(rig.committed.isEmpty && rig.c.isQuestionChat && rig.c.isComposing)
        // At a later round too.
        let later = QCRig()
        await later.converse(2)
        await later.key(enterKey)
        #expect(later.requestCount == 2 && later.committed.isEmpty && later.c.isQuestionChat)
    }

    /// Coordinator: the action key (⌥Space here) and ⏎ send a typed follow-up.
    @Test func keys_theActionKeySendsATypedFollowUp() async throws {
        let rig = QCRig(actionKey: .optionSpace)
        await rig.pick("q")
        await rig.type("what is rust")
        await rig.key(qcOptionSpace)
        #expect(rig.requestCount == 1 && rig.c.isQuestionChat)
        await rig.type("who made it")
        await rig.key(qcOptionSpace)
        #expect(rig.requestCount == 2 && rig.c.chatRounds.last?.question == "who made it")
        await rig.type("and")
        await rig.key(enterKey)
        #expect(rig.requestCount == 3 && rig.committed.isEmpty && rig.c.chatRounds.last?.question == "and")
    }

    // MARK: ⌫ and Esc

    /// ⌫ (owner 2026-11-15: this was Esc's, and is now ⌫'s alone): the text typed is deleted first, then the choices
    /// (⌘⏎) are hidden, then a round goes (the last Q and A are dropped, and not sent again), and at round 1 the
    /// conversation is left as before (back to the question's text).
    @Test func back_backspaceDeletesTheTextThenHidesTheChoicesThenGoesBackARoundThenLeaves() async throws {
        let rig = QCRig()
        await rig.converse(3)
        await rig.key(qcCommandReturn)
        #expect(rig.c.showsHandoff)
        await rig.type("more")
        #expect(rig.c.refineLine == "more")
        // 1. The text.
        for _ in "more" { await rig.key(backspaceKey) }
        #expect(rig.c.refineText.isEmpty && rig.c.chatRound == 3)
        #expect(rig.c.showsHandoff, "⌫ with text typed only deletes it")
        // 2. The choices.
        await rig.key(backspaceKey)
        #expect(!rig.c.showsHandoff && rig.c.chatRound == 3 && rig.c.isQuestionChat)
        // 3. A round back: the latest answer is round 2's, selected.
        await rig.key(backspaceKey)
        #expect(rig.c.chatRound == 2 && rig.c.chatRounds.map(\.question) == ["q1", "q2"])
        #expect(rig.c.choices.map(\.text) == [qcAnswer("q1"), qcAnswer("q2")] && rig.selected == qcAnswer("q2"))
        await rig.key(backspaceKey)
        #expect(rig.c.chatRound == 1 && rig.c.chatRounds.map(\.question) == ["q1"] && rig.c.isLevelTwo)
        // The round dropped isn't sent with the next question.
        await rig.followUp("q2b")
        let last = try #require(rig.requests.last)
        #expect(last.messages.map(\.text) == ["q1", qcAnswer("q1"), "q2b"])
        // The saved thread is the conversation as it now is (the saved-answer-replaces rule).
        #expect(rig.saved.entries.map { $0.thread.map(\.question) } == [["q1", "q2b"]])
        await rig.key(backspaceKey)
        // 4. At round 1: left, back to the question as typed; nothing inserted, nothing asked.
        await rig.key(backspaceKey)
        #expect(!rig.c.isLevelTwo && rig.c.draft == "@question q1")
        #expect(rig.committed.isEmpty && rig.requestCount == 4)
    }

    /// Esc (owner 2026-11-15): at any round, whatever is typed on the line and with the choices (⌘⏎) shown or not, the
    /// panel closes at once and nothing goes into the field: it no longer clears the line, hides the choices, goes back a
    /// round or goes back to the question's text. Nothing is asked; the conversation stays in the recent questions.
    @Test(arguments: [1, 3])
    func esc_closesThePanelAtOnceAtAnyRoundLeavingNothing(round: Int) async throws {
        for line in ["", "more"] {
            for handoff in [false, true] {
                let rig = QCRig()
                await rig.converse(round)
                if handoff {
                    await rig.key(qcCommandReturn)
                    #expect(rig.c.showsHandoff)
                }
                await rig.type(line)
                let out = await rig.key(escKey)
                let label = "round \(round), line \"\(line)\", choices \(handoff)"
                #expect(!QCRig.asks(out) && rig.requestCount == round, "\(label): asked")
                #expect(!rig.c.isComposing && !rig.c.isQuestionChat && !rig.c.isLevelTwo, "\(label): \(rig.c.phase)")
                #expect(rig.c.draft.isEmpty && rig.c.chatRounds.isEmpty, "\(label): draft \(rig.c.draft)")
                #expect(rig.committed.isEmpty && rig.replaced.isEmpty, "\(label): inserted \(rig.committed)")
                #expect(rig.copied.isEmpty && rig.opened.isEmpty && rig.launched.isEmpty, "\(label): handed over")
                #expect(rig.saved.entries.first?.thread.map(\.question) == (1...round).map { "q\($0)" }, "\(label)")
            }
        }
    }

    // MARK: The requests

    /// req: a follow-up is a multi-turn request: the same system prompt, the earlier questions and answers as user and
    /// assistant turns, then the new question, as plain messages (not the `<refine>` wording).
    @Test func req_followUpsAreMultiTurnWithPlainUserMessages() async throws {
        let rig = QCRig()
        await rig.converse(3)
        let sent = rig.requests
        try #require(sent.count == 3)
        #expect(sent[0].messages.map(\.role) == ["user"] && sent[0].messages.map(\.text) == ["q1"])
        #expect(sent[1].messages.map(\.role) == ["user", "assistant", "user"])
        #expect(sent[1].messages.map(\.text) == ["q1", qcAnswer("q1"), "q2"])
        #expect(sent[2].messages.map(\.role) == ["user", "assistant", "user", "assistant", "user"])
        #expect(sent[2].messages.map(\.text) == ["q1", qcAnswer("q1"), "q2", qcAnswer("q2"), "q3"])
        // The same system prompt every round, nothing about refining in it or in the turns.
        #expect(sent[1].system == sent[0].system && sent[2].system == sent[0].system)
        for request in sent {
            #expect(!request.body.contains("<refine>") && !request.body.contains("refine"), "\(request.body)")
        }
        // The rest of the request (model, limits, stream) as round 1's.
        func others(_ s: QCSent) throws -> NSDictionary {
            var json = try #require(try JSONSerialization.jsonObject(with: s.raw) as? [String: Any])
            json["messages"] = nil
            return json as NSDictionary
        }
        #expect(try others(sent[2]) == others(sent[0]))
    }

    /// req: round 1 is byte for byte 0.6.3's @question request, apart from the rules added at the end of its system
    /// prompt: the live-data rule and, since 0.7.8, the drafts rule right after it (`AcceptanceLiveRule.added`), nothing
    /// else (Claude API, through the panel; OpenAI-compatible, through the converter).
    @Test func req_roundOneIsByteIdenticalTo063ApartFromTheLiveDataAndDraftsRules() async throws {
        let rig = QCRig()
        await rig.ask("What is Rust?")
        let first = try #require(rig.requests.first)
        let rule = try #require(qcLiveRule(in: first.system), "system: \(first.system)")
        #expect(qcLooksLikeTheLiveRule(rule), "rule: \(rule)")
        #expect(" " + rule == AcceptanceLiveRule.added, "added: \(rule)")
        #expect(AcceptanceLiveRule.strip(first.body, question: true) == qcGolden063Anthropic, "sent \(first.body)")

        // OpenAI-compatible.
        let openai = QCRig { $0.provider = .openai }
        do { for try await _ in openai.converter.generate(.question, input: "What is Rust?") {} } catch {}
        let body = String(decoding: try #require(openai.rawBodies.first), as: UTF8.self)
        #expect(AcceptanceLiveRule.strip(body, question: true) == qcGolden063OpenAI, "sent \(body)")
    }

    /// req: values hidden from the AI are hidden in every round's turns (the questions and the answers sent back), each
    /// with the same placeholder throughout; the answers shown have the real values back.
    @Test func req_redactionAppliesToEveryRound() async throws {
        let rig = QCRig { $0.redaction = RedactionSettings(enabled: true, customWords: ["Phoenix"]) }
        let phone = "+86 138 0013 8000"
        await rig.ask("is Phoenix on track")
        await rig.followUp("call \(phone) about Phoenix")
        await rig.followUp("and Phoenix again")
        let sent = rig.requests
        try #require(sent.count == 3)
        let secrets = ["Phoenix", "phoenix", "138 0013 8000", "13800138000"]
        for (n, data) in rig.rawBodies.enumerated() {
            let body = String(decoding: data, as: UTF8.self)
            for secret in secrets { #expect(!body.contains(secret), "request \(n + 1) has \(secret): \(body)") }
        }
        for (n, request) in sent.enumerated() {
            for message in request.messages {
                for secret in secrets { #expect(!message.text.contains(secret), "request \(n + 1) \(message.role): \(message.text)") }
            }
        }
        // The word has one placeholder, the same in every turn of the last request.
        let third = sent[2].messages.map(\.text)
        let placeholder = try #require(third[0].components(separatedBy: " ").first { $0.hasPrefix("[") && $0.contains("_") })
        #expect(third[0] == "is \(placeholder) on track")
        #expect(third[2].hasSuffix("about \(placeholder)") && third[4] == "and \(placeholder) again")
        #expect(third[1].contains(placeholder) && third[3].contains(placeholder))
        // What is shown has the real values.
        #expect(rig.c.chatRounds.map(\.answer) == [qcAnswer("is Phoenix on track"), qcAnswer("call \(phone) about Phoenix"),
                                                   qcAnswer("and Phoenix again")])
    }

    /// req: a follow-up is cached like other conversions: the same conversation in another field isn't sent again;
    /// another question is.
    @Test func req_followUpsAreCached() async throws {
        let rig = QCRig()
        await rig.converse(2)
        #expect(rig.requestCount == 2)
        rig.newField()
        await rig.converse(2)
        #expect(rig.requestCount == 2, "the same conversation was sent again")
        #expect(rig.c.chatRounds.map(\.answer) == [qcAnswer("q1"), qcAnswer("q2")])
        await rig.followUp("q3")
        #expect(rig.requestCount == 3)
    }

    // MARK: The context limit

    func appleModelSize(_ request: AppleModelRequest) -> Int {
        AppleModel.estimatedTokens(request.instructions) + AppleModel.estimatedTokens(request.prompt)
            + request.examples.reduce(0) { $0 + AppleModel.estimatedTokens($1.prompt) + AppleModel.estimatedTokens($1.response) }
    }

    /// Four long rounds and a last question, as the composer keeps them.
    func longConversation() -> (first: String, turns: [Refinement.Turn], questions: [String], answers: [String]) {
        let questions = (1...5).map { "question number \($0)?" }
        let answers = (1...4).map { "Start of answer \($0). " + String(repeating: "Some words of the answer. ", count: 160) + "End of answer \($0)." }
        let turns = (0..<4).map {
            Refinement.Turn(answer: ConversionResult(versions: [CandidateLine(answers[$0])]), instruction: questions[$0 + 1])
        }
        return (questions[0], turns, questions, answers)
    }

    /// ctx: on the on-device model a conversation too long for the context is fitted: the oldest answers' middles or
    /// the oldest rounds go first, the last question goes whole, and the update says "shortened". It is then answered
    /// (the framework would refuse a request that doesn't fit). With 8K (macOS 27) at least as much is kept as with 4K;
    /// where the whole conversation fits, it goes whole and nothing is said.
    @Test func ctx_theOnDeviceModelGetsAShortenedConversationAndSaysSo() async throws {
        let (first, turns, questions, answers) = longConversation()
        var wholeAnswers: [Int: Int] = [:]
        for contextSize in [4096, 8192] {
            let model = ScriptedAppleModel(.frameworkLike("Fine."), contextSize: contextSize)
            let converter = AppleAcceptance.converter(AppleAcceptance.apple(), model)
            var updates: [ConversionUpdate] = []
            for try await update in converter.generate(.question, input: first, turns: turns) { updates.append(update) }
            let final = try #require(updates.last)
            #expect(final.isFinal && final.result.versions.first?.text == "Fine.", "\(contextSize)")
            let request = try #require(model.log.requests.last)
            let room = min(Config.default.maxTokens, AppleModel.answerRoom, contextSize / 3)
            let wholeSize = AppleModel.estimatedTokens(request.instructions)
                + questions.reduce(0) { $0 + AppleModel.estimatedTokens($1) } + answers.reduce(0) { $0 + AppleModel.estimatedTokens($1) }
            let fitsWhole = wholeSize + room <= contextSize
            #expect(final.shortened == !fitsWhole, "\(contextSize): shortened \(final.shortened), fits whole \(fitsWhole)")
            #expect(contextSize != 4096 || final.shortened, "4K: this conversation can't fit whole")
            #expect(request.prompt == questions[4], "\(contextSize): the last question whole")
            #expect(appleModelSize(request) + room <= contextSize)
            // What's left of the earlier rounds is in order, the newest kept; shortening goes from the oldest.
            let kept = request.examples
            #expect(!kept.isEmpty && kept.count <= 4)
            let offset = 4 - kept.count
            for (i, example) in kept.enumerated() { #expect(example.prompt == questions[offset + i], "\(contextSize)") }
            let whole = kept.enumerated().map { $0.element.response == answers[offset + $0.offset] }
            // Once an answer is whole, every newer one is too.
            if let firstWhole = whole.firstIndex(of: true) { #expect(whole[firstWhole...].allSatisfy { $0 }, "\(contextSize): \(whole)") }
            #expect(whole.last == true, "\(contextSize): the newest answer should be kept whole here")
            for (i, example) in kept.enumerated() where !whole[i] {
                let answer = answers[offset + i]
                // A shortened answer keeps its start (or its end) and is shorter.
                #expect(example.response.count < answer.count)
                #expect(example.response.hasPrefix("Start of answer \(offset + i + 1)") || example.response.hasSuffix("End of answer \(offset + i + 1)."))
            }
            if fitsWhole { #expect(kept.count == 4 && whole.allSatisfy { $0 }, "\(contextSize)") }
            wholeAnswers[contextSize] = whole.filter { $0 }.count
        }
        #expect((wholeAnswers[8192] ?? 0) >= (wholeAnswers[4096] ?? 0))
    }

    /// ctx: a conversation that fits is sent whole to the on-device model, and nothing is said.
    @Test func ctx_aShortConversationIsSentWholeOnDevice() async throws {
        let model = ScriptedAppleModel(.frameworkLike("Fine."), contextSize: 4096)
        let converter = AppleAcceptance.converter(AppleAcceptance.apple(), model)
        let turns = [Refinement.Turn(answer: ConversionResult(versions: [CandidateLine("A language.")]), instruction: "who made it?")]
        var updates: [ConversionUpdate] = []
        for try await update in converter.generate(.question, input: "what is rust?", turns: turns) { updates.append(update) }
        #expect(!updates.isEmpty && updates.allSatisfy { !$0.shortened })
        let request = try #require(model.log.requests.last)
        #expect(request.examples.map(\.prompt) == ["what is rust?"] && request.examples.map(\.response) == ["A language."])
        #expect(request.prompt == "who made it?")
    }

    /// Coordinator: only conversations on the on-device model are trimmed: another provider gets the whole of a long
    /// one, not said to be shortened.
    @Test func ctx_otherProvidersGetTheWholeConversation() async throws {
        let rig = QCRig()
        let (first, turns, questions, answers) = longConversation()
        var updates: [ConversionUpdate] = []
        for try await update in rig.converter.generate(.question, input: first, turns: turns) { updates.append(update) }
        #expect(!updates.isEmpty && updates.allSatisfy { !$0.shortened })
        let sent = try #require(rig.requests.last)
        var want: [String] = []
        for i in 0..<4 { want += [questions[i], answers[i]] }
        #expect(sent.messages.map(\.text) == want + [questions[4]])
    }

    @Test func ctx_shortenedIsOffByDefault() {
        let update = ConversionUpdate(result: .empty, rawText: "", isFinal: true, elapsed: 0, firstTokenLatency: nil, fromCache: false)
        #expect(!update.shortened)
    }

    // MARK: The round limit (none since 0.7.8)

    /// limit, 0.7.8 ("pickable drafts", point 8, the owner's: "这个不限制轮数了"): there is no 5th (or any) last answer:
    /// after it the next-question line is still there, no hand-off row; typing then ⏎ asks a 6th question in the panel,
    /// and nothing typed is inserted.
    @Test func limit_afterTheFifthAnswerNoHandoffRowAndASixthQuestionIsAsked() async throws {
        let rig = QCRig()
        await rig.converse(4)
        #expect(rig.c.chatRound == 4 && !rig.c.showsHandoff)
        await rig.followUp("q5")
        #expect(rig.requestCount == 5 && rig.c.chatRound == 5)
        #expect(!rig.c.showsHandoff && rig.panel.handoff == nil && rig.panel.input != nil)
        // A 6th question is asked here.
        await rig.type("tell me more")
        let out = await rig.key(enterKey)
        #expect(rig.requestCount == 6 && QCRig.asks(out) && rig.c.chatRound == 6 && !rig.c.showsHandoff)
        #expect(rig.c.chatRounds.last == QuestionChat.Round(question: "tell me more", answer: qcAnswer("tell me more")))
        #expect(!rig.committed.contains { $0.contains("tell me more") } && rig.launched.isEmpty)
    }

    /// limit: the text typed goes with the hand-off as its first message (here, to Claude Code), at any round: 0.7.8
    /// (point 8) the choices come only with ⌘⏎, and what was typed before it stays for them.
    @Test func limit_typingThenCommandReturnIsTheHandoffsFirstMessage() async throws {
        let rig = QCRig { $0.questionContinueIn = [.claudeCode, .copy] }
        await rig.converse(5)
        await rig.type("tell me more")
        #expect(!rig.c.showsHandoff)
        await rig.key(qcCommandReturn)
        #expect(rig.c.showsHandoff && rig.c.refineText == "tell me more")
        await rig.key(qcOptionDigit(1))
        let prompt = try #require(rig.claudeCode.first)
        #expect(prompt.hasSuffix("tell me more"), "\(prompt)")
        #expect(prompt.contains("q5") && prompt.contains(qcAnswer("q5")))
        #expect(rig.requestCount == 5)
    }

    /// Coordinator (after review, unchanged by the agent hand-off): ⏎ with text while the choices are shown only shows
    /// them: no agent is started, nothing opened or copied, the text stays for the hand-off, and ⌥1–⌥9 is needed to
    /// pick where it goes. 0.7.8 (point 8): the choices are shown by ⌘⏎ only, never by a last round.
    @Test func limit_returnWithTextWhileTheChoicesAreShownOnlyShowsThem() async throws {
        // The default choices with two agents installed: @agent's (Claude Code by default) on ⌥1, then Gemini CLI.
        let rig = QCRig(programs: ["claude", "gemini"])
        await rig.converse(5)
        await rig.key(qcCommandReturn)
        await rig.type("tell me more")
        let out = await rig.key(enterKey)
        #expect(qcLeavesThePanel(out).isEmpty, "⏎ with the choices shown did: \(qcLeavesThePanel(out))")
        #expect(rig.launched.isEmpty && rig.opened.isEmpty && rig.copied.isEmpty, "⏎ with the choices shown launched a hand-off")
        #expect(rig.requestCount == 5 && rig.committed.isEmpty)
        #expect(rig.c.isQuestionChat && rig.c.showsHandoff, "the choices should be shown")
        #expect(rig.c.refineText == "tell me more", "the text typed should stay, for the hand-off")
        // ⌥1 then hands it off, with the text.
        await rig.key(qcOptionDigit(1))
        #expect(rig.claudeCode.count == 1 && rig.claudeCode.first?.hasSuffix("tell me more") == true)
    }

    /// limit: after many rounds (12, past the old limit's most, 10) ⇧⏎ on the empty line inserts the latest answer and
    /// digits pick answers (no versions here: the rows are every round's answer, point 2).
    @Test func limit_shiftReturnAndDigitsInsertAnswersAfterManyRounds() async throws {
        let rig = QCRig()
        await rig.converse(12)
        #expect(rig.requestCount == 12 && rig.c.chatRound == 12 && !rig.c.showsHandoff)
        await rig.key(qcShiftReturn)
        #expect(rig.committed == [qcAnswer("q12")])
        let digits = QCRig()
        await digits.converse(5)
        await digits.key(k("2"))
        #expect(digits.committed == [qcAnswer("q2")] && digits.opened.isEmpty && digits.copied.isEmpty)
    }

    /// limit: ⌫ with nothing typed goes back a round, where the question can be asked again; never a hand-off. Owner
    /// 2026-11-15: that is ⌫'s, no longer Esc's; Esc closes the panel, nothing inserted.
    @Test func limit_backspaceGoesBackARoundAndEscCloses() async throws {
        let rig = QCRig()
        await rig.converse(5)
        await rig.key(backspaceKey)
        #expect(rig.c.chatRound == 4 && !rig.c.showsHandoff)
        await rig.followUp("q5b")
        #expect(rig.requestCount == 6 && rig.c.chatRound == 5 && !rig.c.showsHandoff)
        #expect(rig.c.chatRounds.map(\.question) == ["q1", "q2", "q3", "q4", "q5b"])
        await rig.key(escKey)
        #expect(!rig.c.isComposing && !rig.c.isQuestionChat && rig.c.draft.isEmpty, "\(rig.c.phase)")
        #expect(rig.committed.isEmpty && rig.requestCount == 6)
        #expect(rig.copied.isEmpty && rig.opened.isEmpty && rig.launched.isEmpty)
    }

    /// limit, 0.7.8 (point 8): the rounds are no longer a setting. A config that still has `questionRounds` (2, the old
    /// least) limits nothing: past 2 and past 10 (the old most) the questions are asked in the panel, no hand-off.
    @Test func limit_anOldRoundsSettingLimitsNothing() async throws {
        let old = try JSONDecoder().decode(Config.self, from: Data(#"{"questionRounds": 2, "questionContinueIn": ["chatgpt", "copy"]}"#.utf8))
        // That config, with the rig's provider (the stub).
        let two = QCRig { config in
            var file = old
            (file.provider, file.anthropic, file.openai) = (config.provider, config.anthropic, config.openai)
            config = file
        }
        #expect(two.config.questionContinueIn == [.chatgpt, .copy])
        await two.converse(3)
        #expect(two.c.chatRound == 3 && two.requestCount == 3 && !two.c.showsHandoff)
        let eleven = QCRig()
        await eleven.converse(11)
        #expect(eleven.c.chatRound == 11 && eleven.requestCount == 11 && !eleven.c.showsHandoff)
        await eleven.key(qcCommandReturn)
        #expect(eleven.c.showsHandoff && eleven.requestCount == 11)
    }

    /// limit, 0.7.8 (point 8): a config file that still has `questionRounds` (any value: out of the old 2–10 too) loads,
    /// the rest of it read; `questionContinueIn` is read and kept as before.
    @Test func limit_anOldConfigWithTheRoundsStillLoads() throws {
        func decoded(_ json: String) throws -> Config { try JSONDecoder().decode(Config.self, from: Data(json.utf8)) }
        for rounds in ["1", "2", "7", "10", "50"] {
            let config = try decoded(#"{"questionRounds": "# + rounds + #", "maxTokens": 1234, "questionContinueIn": ["gemini", "copy"]}"#)
            #expect(config.maxTokens == 1234 && config.questionContinueIn == [.gemini, .copy], "questionRounds \(rounds)")
        }
        // Through a save and a load.
        var config = Config.default
        config.questionContinueIn = [.gemini, .copy]
        let back = try JSONDecoder().decode(Config.self, from: JSONEncoder().encode(config))
        #expect(back.questionContinueIn == [.gemini, .copy])
        // The names in the spec, the agents' too, in the order written; a name this version doesn't know is left out.
        let names = try decoded(#"{"questionContinueIn": ["kiroCLI","claudeCode","geminiCLI","customAgent","claudeWeb","chatgpt","gemini","copy"]}"#)
        #expect(names.questionContinueIn == [.kiroCLI, .claudeCode, .geminiCLI, .customAgent, .claudeWeb, .chatgpt, .gemini, .copy])
        #expect(try decoded(#"{"questionContinueIn": ["geminiCLI","someFutureAgent","copy"]}"#).questionContinueIn == [.geminiCLI, .copy])
        config.questionContinueIn = [.customAgent, .kiroCLI, .geminiCLI, .claudeCode]
        let agents = try JSONDecoder().decode(Config.self, from: JSONEncoder().encode(config))
        #expect(agents.questionContinueIn == [.customAgent, .kiroCLI, .geminiCLI, .claudeCode])
        // `claudeCode` is Claude Code, whatever @agent hands to.
        var gemini = try decoded(#"{"agent": "gemini", "questionContinueIn": ["claudeCode"]}"#)
        #expect(gemini.agent == .gemini && gemini.questionContinueIn == [.claudeCode])
        gemini = try JSONDecoder().decode(Config.self, from: JSONEncoder().encode(gemini))
        #expect(gemini.agent == .gemini && gemini.questionContinueIn == [.claudeCode])
    }

    // MARK: Continuing elsewhere

    /// Coordinator: ⌘⏎ opens the choices at any round (round 1 here), numbered 1, 2 …; ⌥1–⌥9 pick one while they're shown; digits still
    /// pick answers; ⌫ hides them (owner 2026-11-15: Esc there closes the panel instead).
    @Test func handoff_commandReturnOpensTheChoicesAtAnyRound() async throws {
        let beforeChoices = QCRig()
        await beforeChoices.ask("what is rust")
        #expect(!beforeChoices.c.showsHandoff)
        // ⌥1 before the choices are shown must not hand the conversation off.
        await beforeChoices.key(qcOptionDigit(1))
        #expect(beforeChoices.copied.isEmpty && beforeChoices.opened.isEmpty && beforeChoices.launched.isEmpty)

        let rig = QCRig()
        await rig.ask("what is rust")
        #expect(!rig.c.showsHandoff)
        await rig.key(qcCommandReturn)
        #expect(rig.c.showsHandoff && rig.requestCount == 1 && rig.committed.isEmpty)
        #expect(rig.c.handoffChoices.contains(.copy))
        // 0.7.5 (owner): each choice shows its plain number; the footer says "⌥+number continue" once. Key hints.
        let numbers = rig.c.handoffChoices.indices.map { String($0 + 1) }
        var noHints = rig.config
        noHints.keyHints = false
        for (terms, key, chineseKey) in [(PlatformTerms.mac, "⌥+number", "⌥+数字"), (.windows, "Alt+number", "Alt+数字")] {
            let panel = PanelPresenter(config: rig.config, language: "en", terms: terms).model(for: rig.c)
            let shortcuts = try #require(panel.handoff?.choices.map(\.shortcut))
            #expect(shortcuts == numbers)
            #expect(panel.footer.hasPrefix(key + " continue"))
            let chinese = PanelPresenter(config: rig.config, language: "zh-Hans", terms: terms).model(for: rig.c)
            #expect(chinese.handoff?.choices.map(\.shortcut) == numbers)
            #expect(chinese.footer.hasPrefix(chineseKey + " 接着聊"))
            let quiet = PanelPresenter(config: noHints, language: "en", terms: terms).model(for: rig.c)
            #expect(quiet.handoff?.choices.map(\.shortcut) == Array(repeating: "", count: numbers.count))
            #expect(!quiet.footer.contains(key))
        }
        let commandOne = KeyEvent(keyCode: 0x12, characters: "1", modifiers: .command)
        let commandResponse = await rig.key(commandOne)
        #expect(qcLeavesThePanel(commandResponse).isEmpty && rig.c.showsHandoff)
        await rig.key(backspaceKey)
        #expect(!rig.c.showsHandoff && rig.c.isQuestionChat)
        await rig.key(qcCommandReturn)
        // Copy, by its number among the choices.
        await rig.key(try qcOptionKey(for: .copy, in: rig))
        #expect(rig.copied.count == 1 && rig.committed.isEmpty && !rig.c.isComposing)

        // A digit with the choices shown still picks an answer.
        let digits = QCRig()
        await digits.converse(2)
        await digits.key(qcCommandReturn)
        await digits.key(k("1"))
        #expect(digits.committed == [qcAnswer("q1")] && digits.copied.isEmpty && digits.opened.isEmpty)

        // Esc with the choices shown closes the panel (owner 2026-11-15): nothing handed over or inserted.
        let esc = QCRig()
        await esc.ask("what is rust")
        await esc.key(qcCommandReturn)
        #expect(esc.c.showsHandoff)
        await esc.key(escKey)
        #expect(!esc.c.isComposing && !esc.c.isQuestionChat && !esc.c.showsHandoff)
        #expect(esc.copied.isEmpty && esc.opened.isEmpty && esc.launched.isEmpty && esc.committed.isEmpty)
        #expect(esc.requestCount == 1)
    }

    /// Coordinator (after review): ⌘⏎ while an answer is streaming (round 1's, or a follow-up's) is the input method's:
    /// consumed, not passed to the app; nothing is inserted or handed over, and the answer still comes in.
    @Test func handoff_commandReturnWhileAnswerStreamsIsConsumed() async throws {
        // Round 1's answer coming in.
        let first = QCRig()
        await first.pick("q")
        await first.type("q1")
        let start = first.c.handleKeyDown(enterKey).effects  // not performed: the answer is still to come
        #expect(QCRig.asks(start))
        let during = first.c.handleKeyDown(qcCommandReturn)
        #expect(during.handled, "⌘⏎ during round 1's answer went to the app")
        #expect(qcLeavesThePanel(during.effects).isEmpty, "\(during.effects)")
        if case .translating = first.c.phase {} else { Issue.record("round 1: \(first.c.phase)") }
        _ = first.c.receive(ConversionResult(versions: [CandidateLine("A1", isComplete: true)]), isFinal: true, id: 1)
        #expect(first.c.isQuestionChat && first.c.chatRounds.map(\.answer) == ["A1"])

        // A follow-up's answer coming in.
        let later = QCRig()
        await later.ask("q1")
        await later.type("q2")
        let asked = later.c.handleKeyDown(enterKey).effects
        let id = try #require(asked.lazy.compactMap { if case let .startRefine(_, id) = $0 { return id } else { return nil } }.first)
        let duringFollowUp = later.c.handleKeyDown(qcCommandReturn)
        #expect(duringFollowUp.handled, "⌘⏎ during a follow-up's answer went to the app")
        #expect(qcLeavesThePanel(duringFollowUp.effects).isEmpty, "\(duringFollowUp.effects)")
        #expect(later.c.isQuestionChat)
        _ = later.c.receive(ConversionResult(versions: [CandidateLine("A2", isComplete: true)]), isFinal: true, id: id)
        #expect(later.c.chatRound == 2 && later.c.chatRounds.map(\.answer) == [qcAnswer("q1"), "A2"])
        #expect(later.committed.isEmpty && later.launched.isEmpty && later.opened.isEmpty)
    }

    /// Coordinator (after review): a question about a selection hands off without the `<selected_text>` tags: the
    /// question's line is the question alone, and the selection is a block of its own (once, before the answer). The
    /// selection in the field is left as it is. The same for every agent and the web.
    @Test func handoff_aSelectionIsItsOwnBlockWithoutTags() async throws {
        let selected = "Error 404 at the users page"
        for destination in [ChatHandoff.Destination.copy, .claudeCode, .geminiCLI, .kiroCLI, .customAgent, .claudeWeb] {
            let rig = QCRig(selection: Composer.Selection(text: selected, range: 0..<27),
                            programs: ["claude", "gemini", "kiro-cli", "muse"]) {
                $0.questionContinueIn = [destination]
                $0.agentCommand = ["muse", "--"]
            }
            QCStubProtocol.enqueue(rig.host, .answer("The page wasn't found."))
            await rig.pick("q")
            await rig.type("what does this mean")
            await rig.key(enterKey)
            #expect(rig.c.isQuestionChat, "\(destination)")
            await rig.key(qcCommandReturn)
            await rig.key(qcOptionDigit(1))
            let text: String
            switch destination {
            case .copy: text = try #require(rig.copied.first, "\(destination)")
            case .claudeCode, .geminiCLI, .kiroCLI, .customAgent:
                let launch = try #require(rig.launched.first, "\(destination)")
                #expect(rig.launched.count == 1 && launch.agent == destination.agent, "\(destination): started \(launch.agent)")
                text = launch.prompt
            default:
                let url = try #require(rig.opened.first, "\(destination)")
                text = try #require(url.absoluteString.components(separatedBy: "?q=").last?.removingPercentEncoding)
            }
            #expect(!text.contains("<selected_text>") && !text.contains("</selected_text>"), "\(destination): \(text)")
            let blocks = text.components(separatedBy: "\n\n")
            #expect(blocks.contains("**Q:** what does this mean"), "\(destination): \(text)")
            #expect(blocks.contains("**A:** The page wasn't found."), "\(destination): \(text)")
            let selection = blocks.firstIndex { $0.contains(selected) && !$0.hasPrefix("**Q:**") && !$0.hasPrefix("**A:**") }
            let answer = blocks.firstIndex { $0.hasPrefix("**A:**") }
            #expect(selection != nil, "\(destination): the selection isn't a block of its own: \(text)")
            if let selection, let answer { #expect(selection < answer, "\(destination): \(text)") }
            #expect(text.components(separatedBy: selected).count == 2, "\(destination): the selection once")
            #expect(rig.replaced.isEmpty && rig.committed.isEmpty, "\(destination)")
        }
    }

    /// handoff: Claude Code gets the transcript, "Let's continue this discussion" (English), then the follow-up typed;
    /// the panel closes and nothing is inserted.
    @Test func handoff_claudeCodeGetsTheTranscriptAndTheContinuation() async throws {
        let rig = QCRig()
        rig.c.chatMessages = .chinese  // the hand-off text is English whatever the interface's language
        await rig.converse(2)
        await rig.key(qcCommandReturn)
        await rig.type("and in 2020")
        await rig.key(qcOptionDigit(1))
        let prompt = try #require(rig.claudeCode.first)
        #expect(rig.claudeCode.count == 1 && rig.committed.isEmpty && rig.replaced.isEmpty && !rig.c.isComposing)
        let q1 = try #require(prompt.range(of: "q1")), a1 = try #require(prompt.range(of: qcAnswer("q1")))
        let q2 = try #require(prompt.range(of: "q2")), a2 = try #require(prompt.range(of: qcAnswer("q2")))
        let more = try #require(prompt.range(of: "Let's continue this discussion"))
        let typed = try #require(prompt.range(of: "and in 2020"))
        #expect(q1.lowerBound < a1.lowerBound && a1.lowerBound < q2.lowerBound && q2.lowerBound < a2.lowerBound)
        #expect(a2.upperBound <= more.lowerBound && more.upperBound <= typed.lowerBound)
        #expect(rig.requestCount == 2)
    }

    /// handoff: Copy puts the conversation on the clipboard as Markdown, "**Q:**" and "**A:**" lines in order.
    @Test func handoff_copyIsMarkdownWithQAndALines() async throws {
        let rig = QCRig { $0.questionContinueIn = [.copy] }
        await rig.converse(2)
        await rig.key(qcCommandReturn)
        await rig.key(qcOptionDigit(1))
        let text = try #require(rig.copied.first)
        let lines = text.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
        #expect(lines == ["**Q:** q1", "**A:** " + qcAnswer("q1"), "**Q:** q2", "**A:** " + qcAnswer("q2")], "\(text)")
        #expect(rig.committed.isEmpty && !rig.c.isComposing)
    }

    /// handoff: Claude and ChatGPT on the web: the text in `?q=` when it fits a safe length.
    @Test func handoff_theWebGetsTheTextInTheAddressWhenItFits() async throws {
        let rig = QCRig { $0.questionContinueIn = [.claudeWeb, .chatgpt] }
        await rig.ask("what is a & b + c # d = e?")
        await rig.key(qcCommandReturn)
        await rig.key(qcOptionDigit(1))
        let url = try #require(rig.opened.first)
        #expect(url.absoluteString.hasPrefix("https://claude.ai/new?q="), "\(url)")
        let q = try #require(url.absoluteString.components(separatedBy: "?q=").last?.removingPercentEncoding)
        #expect(q.contains("what is a & b + c # d = e?") && q.contains("Let's continue this discussion"), "\(q)")
        #expect(rig.copied.isEmpty, "nothing need go on the clipboard")
        #expect(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.count == 1)

        let gpt = QCRig { $0.questionContinueIn = [.claudeWeb, .chatgpt] }
        await gpt.ask("what is rust")
        await gpt.key(qcCommandReturn)
        await gpt.key(qcOptionDigit(2))
        let chat = try #require(gpt.opened.first)
        #expect(chat.host == "chatgpt.com" && chat.absoluteString.contains("?q="), "\(chat)")
        #expect(chat.absoluteString.components(separatedBy: "?q=").last?.removingPercentEncoding?.contains("what is rust") == true)
    }

    /// handoff: too long for an address: the conversation on the clipboard, the site opened without it, and the notice
    /// says to paste it.
    @Test func handoff_aLongConversationGoesOnTheClipboard() async throws {
        let rig = QCRig { $0.questionContinueIn = [.claudeWeb, .chatgpt] }
        QCStubProtocol.enqueue(rig.host, .answer(String(repeating: "长回答。", count: 1500)))
        await rig.ask("tell me everything")
        await rig.key(qcCommandReturn)
        await rig.key(qcOptionDigit(1))
        let url = try #require(rig.opened.first)
        #expect(url.absoluteString == "https://claude.ai/new" || url.absoluteString == "https://claude.ai/new/", "\(url)")
        let clip = try #require(rig.copied.first)
        #expect(clip.contains("tell me everything") && clip.contains("长回答。") && clip.contains("Let's continue this discussion"))
        #expect(rig.notices.contains { $0.lowercased().contains("clipboard") && $0.lowercased().contains("paste") }, "\(rig.notices)")
    }

    /// handoff: the length rule itself (about 6000 characters): short text in the address, long text on the clipboard,
    /// and no address longer than the limit.
    @Test func handoff_theLengthRule() throws {
        #expect((5000...7000).contains(ChatHandoff.maxURLLength))
        for destination in [ChatHandoff.Destination.claudeWeb, .chatgpt] {
            let short = String(repeating: "a", count: 4000)
            switch ChatHandoff.action(destination, prompt: short, copied: "copied") {
            case let .open(url, clipboard):
                #expect(clipboard == nil && url.absoluteString.contains("?q=") && url.absoluteString.count <= ChatHandoff.maxURLLength)
            default: Issue.record("\(destination): not opened")
            }
            for long in [String(repeating: "a", count: 7000), String(repeating: "中", count: 1000)] {
                switch ChatHandoff.action(destination, prompt: long, copied: "copied") {
                case let .open(url, clipboard):
                    #expect(clipboard == long && !url.absoluteString.contains("?q="), "\(destination)")
                default: Issue.record("\(destination): not opened")
                }
            }
        }
        // Gemini: copied, its app opened (no prefill).
        switch ChatHandoff.action(.gemini, prompt: "hi", copied: "copied") {
        case let .open(url, clipboard): #expect(url.absoluteString == "https://gemini.google.com/app" && clipboard == "hi")
        default: Issue.record("gemini: not opened")
        }
    }

    /// Every agent's program, and the names of the agents a note may name.
    static let allPrograms: Set<String> = ["claude", "gemini", "kiro-cli", "muse"]
    static let agentNames = ["Claude Code", "Gemini CLI", "Kiro CLI", "muse"]
    static let web: [ChatHandoff.Destination] = [.claudeWeb, .chatgpt, .copy]

    /// The choices for `picked` with the agents whose programs are `programs` (a custom agent's command: "muse --").
    func choices(_ configured: [ChatHandoff.Destination]? = nil, picked: AgentKind, programs: Set<String>,
                 agentCommand: [String] = ["muse", "--"]) -> [ChatHandoff.Destination] {
        var config = Config.default
        config.agent = picked
        config.agentCommand = agentCommand
        let fixed = config
        return ChatHandoff.choices(configured, picked: picked, installed: { ChatHandoff.installed($0, in: fixed, program: programs.contains) })
    }

    /// The agent hand-off (spec change, 2026-10-16): by default @agent's agent first (⌥1), then every other installed
    /// agent in the order Claude Code, Gemini CLI, Kiro CLI, the custom one, then Claude on the web, ChatGPT and Copy.
    /// Gemini on the web stays opt-in.
    @Test func handoff_theDefaultChoicesPickedAgentFirstThenTheOtherInstalledAgentsThenTheWeb() async throws {
        #expect(Config.default.questionContinueIn == nil && Config.default.agent == .claude)
        let all = Self.allPrograms
        #expect(choices(picked: .claude, programs: all) == [.claudeCode, .geminiCLI, .kiroCLI, .customAgent] + Self.web)
        #expect(choices(picked: .gemini, programs: all) == [.geminiCLI, .claudeCode, .kiroCLI, .customAgent] + Self.web)
        #expect(choices(picked: .kiro, programs: all) == [.kiroCLI, .claudeCode, .geminiCLI, .customAgent] + Self.web)
        #expect(choices(picked: .custom, programs: all) == [.customAgent, .claudeCode, .geminiCLI, .kiroCLI] + Self.web)
        #expect(choices(picked: .claude, programs: ["claude"]) == [.claudeCode] + Self.web)
        #expect(choices(picked: .claude, programs: []) == Self.web)
        #expect(!choices(picked: .gemini, programs: all).contains(.gemini), "Gemini on the web is opt-in")
        // The same through the defaults themselves.
        #expect(ChatHandoff.defaultChoices(picked: .kiro, installed: { $0 == .kiro || $0 == .claude }) == [.kiroCLI, .claudeCode] + Self.web)
        #expect(ChatHandoff.defaultChoices(picked: .claude, installed: { _ in false }) == Self.web)

        // In the panel: @agent hands to Gemini CLI, Claude Code is installed too.
        let rig = QCRig(programs: ["claude", "gemini"]) { $0.agent = .gemini }
        await rig.ask("what is rust")
        await rig.key(qcCommandReturn)
        #expect(rig.c.handoffChoices == [.geminiCLI, .claudeCode] + Self.web)
        await rig.key(qcOptionDigit(1))
        #expect(rig.launched.map(\.agent) == [.gemini], "⌥1 started \(rig.launched.map(\.agent))")
    }

    /// The agent hand-off: another agent (Gemini CLI, Kiro CLI, a custom one) gets the conversation as Claude Code does,
    /// started as @agent starts it, and the note names the agent it opened.
    @Test func handoff_anotherAgentGetsTheConversationAndTheNoteNamesIt() async throws {
        for (agent, name) in [(AgentKind.gemini, "Gemini CLI"), (.kiro, "Kiro CLI"), (.custom, "muse")] {
            let rig = QCRig(programs: Self.allPrograms) {
                $0.agent = agent
                $0.agentCommand = ["muse", "--"]
            }
            await rig.converse(2)
            await rig.key(qcCommandReturn)
            await rig.type("and then")
            #expect(rig.c.handoffChoices.first == ChatHandoff.Destination(agent: agent))
            await rig.key(qcOptionDigit(1))
            let launch = try #require(rig.launched.first, "\(agent): nothing started")
            #expect(rig.launched.count == 1 && launch.agent == agent, "\(agent): started \(rig.launched.map(\.agent))")
            #expect(rig.claudeCode.isEmpty, "\(agent): Claude Code was started instead")
            let prompt = launch.prompt
            #expect(prompt.contains("**Q:** q1") && prompt.contains("**A:** " + qcAnswer("q2")), "\(agent): \(prompt)")
            #expect(prompt.contains("Let's continue this discussion") && prompt.hasSuffix("and then"), "\(agent): \(prompt)")
            #expect(rig.committed.isEmpty && rig.opened.isEmpty && rig.copied.isEmpty && !rig.c.isComposing)
            // The note: this agent, by name, and no other.
            let note = try #require(rig.notices.last, "\(agent): no note")
            #expect(note.contains(name), "\(agent): the note is \(note)")
            for other in Self.agentNames where other != name { #expect(!note.contains(other), "\(agent): the note is \(note)") }
        }
    }

    /// The agent hand-off: `claudeCode` is Claude Code, also while @agent hands to another agent (⌥2 here, or first in
    /// a configured list), and its note says Claude Code.
    @Test func handoff_claudeCodeMeansClaudeCodeWhileAnotherAgentIsPicked() async throws {
        let rig = QCRig(programs: ["claude", "gemini"]) { $0.agent = .gemini }
        await rig.ask("what is rust")
        await rig.key(qcCommandReturn)
        await rig.key(try qcOptionKey(for: .claudeCode, in: rig))
        #expect(rig.launched.map(\.agent) == [.claude], "started \(rig.launched.map(\.agent))")
        let note = try #require(rig.notices.last)
        #expect(note.contains("Claude Code") && !note.contains("Gemini"), "the note is \(note)")

        let configured = QCRig(programs: ["claude", "kiro-cli"]) {
            $0.agent = .kiro
            $0.questionContinueIn = [.claudeCode, .copy]
        }
        await configured.ask("what is rust")
        await configured.key(qcCommandReturn)
        #expect(configured.c.handoffChoices == [.claudeCode, .copy])
        await configured.key(qcOptionDigit(1))
        #expect(configured.launched.map(\.agent) == [.claude], "started \(configured.launched.map(\.agent))")
    }

    /// The agent hand-off: a list configured in Settings keeps its own order (@agent's agent isn't moved first), each
    /// choice once.
    @Test func handoff_aConfiguredListKeepsItsOrder() async throws {
        let all = Self.allPrograms
        #expect(choices([.copy, .chatgpt, .kiroCLI, .claudeCode], picked: .gemini, programs: all) == [.copy, .chatgpt, .kiroCLI, .claudeCode])
        #expect(choices([.customAgent, .gemini, .geminiCLI, .claudeWeb], picked: .claude, programs: all)
                == [.customAgent, .gemini, .geminiCLI, .claudeWeb])
        #expect(choices([.chatgpt, .kiroCLI, .chatgpt, .kiroCLI], picked: .kiro, programs: all) == [.chatgpt, .kiroCLI])

        let rig = QCRig(programs: all) {
            $0.agent = .gemini
            $0.questionContinueIn = [.copy, .chatgpt, .kiroCLI, .claudeCode]
        }
        await rig.ask("what is rust")
        await rig.key(qcCommandReturn)
        #expect(rig.c.handoffChoices == [.copy, .chatgpt, .kiroCLI, .claudeCode])
        await rig.key(qcOptionDigit(3))
        #expect(rig.launched.map(\.agent) == [.kiro], "⌥3 started \(rig.launched.map(\.agent))")
    }

    /// The agent hand-off: an agent that isn't installed is never offered, configured or not, nor @agent's own; Claude
    /// Code doesn't stand in for it. A custom agent without a command isn't installed.
    @Test func handoff_agentsThatArentInstalledStayHidden() async throws {
        // Configured: only those installed, in their order; nothing put in the place of the others.
        #expect(choices([.geminiCLI, .kiroCLI, .customAgent, .claudeCode, .copy], picked: .claude, programs: ["kiro-cli"]) == [.kiroCLI, .copy])
        #expect(choices([.geminiCLI, .copy], picked: .gemini, programs: ["claude"]) == [.copy])
        #expect(choices([.geminiCLI], picked: .gemini, programs: ["claude"]) == [.copy], "never no choice at all")
        // By default: @agent's agent missing is left out, the others installed stay in their order.
        #expect(choices(picked: .gemini, programs: ["claude", "kiro-cli"]) == [.claudeCode, .kiroCLI] + Self.web)
        #expect(choices(picked: .gemini, programs: []) == Self.web)
        // A custom agent: with no command, not offered even when it's picked.
        #expect(choices(picked: .custom, programs: Self.allPrograms, agentCommand: []) == [.claudeCode, .geminiCLI, .kiroCLI] + Self.web)
        #expect(choices([.customAgent, .copy], picked: .claude, programs: Self.allPrograms, agentCommand: []) == [.copy])
        // Its program not here: not offered either.
        #expect(choices(picked: .custom, programs: ["claude"]) == [.claudeCode] + Self.web)

        // In the panel: Gemini CLI picked but missing; ⌥1 is the first installed (Claude Code), and nothing starts Gemini.
        let rig = QCRig(programs: ["claude"]) { $0.agent = .gemini }
        await rig.ask("what is rust")
        await rig.key(qcCommandReturn)
        #expect(rig.c.handoffChoices == [.claudeCode] + Self.web)
        for agent in [ChatHandoff.Destination.geminiCLI, .kiroCLI, .customAgent] { #expect(!rig.c.handoffChoices.contains(agent)) }
        await rig.key(qcOptionDigit(1))
        #expect(rig.launched.map(\.agent) == [.claude])
        // And nothing installed: ⌥1 is Claude on the web, no Terminal.
        let none = QCRig(programs: [])
        await none.ask("what is rust")
        await none.key(qcCommandReturn)
        #expect(none.c.handoffChoices == Self.web)
        await none.key(qcOptionDigit(1))
        #expect(none.launched.isEmpty && none.opened.first?.host == "claude.ai")
    }

    /// The agent hand-off: with more than 5 choices ⌥6–⌥9 pick them too; a number past the last does nothing.
    @Test func handoff_optionSixToNinePickTheLaterChoices() async throws {
        let eight: [ChatHandoff.Destination] = [.claudeCode, .geminiCLI, .kiroCLI, .customAgent, .claudeWeb, .chatgpt, .gemini, .copy]
        func shown(_ list: [ChatHandoff.Destination]? = nil) async -> QCRig {
            let rig = QCRig(programs: Self.allPrograms) {
                $0.questionContinueIn = list
                $0.agentCommand = ["muse", "--"]
            }
            await rig.ask("what is rust")
            await rig.key(qcCommandReturn)
            return rig
        }
        // The default list with every agent installed: 7 choices; ⌥6 ChatGPT, ⌥7 Copy.
        let six = await shown()
        #expect(six.c.handoffChoices.count == 7)
        await six.key(qcOptionDigit(6))
        #expect(six.opened.first?.host == "chatgpt.com", "⌥6: \(six.opened)")
        let seven = await shown()
        await seven.key(qcOptionDigit(7))
        #expect(seven.copied.count == 1 && seven.opened.isEmpty, "⌥7: \(seven.copied)")
        // All eight: ⌥7 Gemini on the web, ⌥8 Copy, ⌥9 nothing.
        let gemini = await shown(eight)
        #expect(gemini.c.handoffChoices == eight)
        await gemini.key(qcOptionDigit(7))
        #expect(gemini.opened.first?.absoluteString == "https://gemini.google.com/app", "⌥7: \(gemini.opened)")
        let copy = await shown(eight)
        await copy.key(qcOptionDigit(8))
        #expect(copy.copied.count == 1 && copy.opened.isEmpty && copy.launched.isEmpty, "⌥8")
        let nine = await shown(eight)
        let out = await nine.key(qcOptionDigit(9))
        #expect(qcLeavesThePanel(out).isEmpty && nine.c.isQuestionChat && nine.c.showsHandoff, "⌥9 with 8 choices: \(out)")
    }

    // MARK: "@agent's agent" in the list (2026-10-16)

    /// The agents whose programs are `programs`, as `installed` takes them (a custom agent's command: "muse --").
    func installed(_ programs: Set<String>, agentCommand: [String] = ["muse", "--"]) -> (AgentKind) -> Bool {
        var config = Config.default
        config.agentCommand = agentCommand
        let fixed = config
        return { ChatHandoff.installed($0, in: fixed, program: programs.contains) }
    }

    /// The chips Settings shows for `list` (`shownIndices`), and the list after they are edited to `chips`.
    func edit(_ list: [ChatHandoff.Destination], picked: AgentKind, programs: Set<String>,
              _ change: ([ChatHandoff.Destination]) -> [ChatHandoff.Destination]) -> [ChatHandoff.Destination] {
        let shown = ChatHandoff.shownIndices(list, picked: picked, installed: installed(programs))
        return ChatHandoff.edited(list, shown: shown, to: change(shown.map { list[$0] }))
    }

    /// "agent" in a list is whatever @agent hands to, in its place, and follows it when the agent picked changes; the
    /// default list starts with it; a list without it (one configured before) doesn't follow.
    @Test func handoff_aListWithAtAgentFollowsTheAgentPicked() async throws {
        #expect(ChatHandoff.defaultList == [.atAgent, .claudeCode, .geminiCLI, .kiroCLI, .customAgent, .claudeWeb, .chatgpt, .copy])
        let all = Self.allPrograms
        for agent in AgentKind.allCases {
            let own = ChatHandoff.Destination(agent: agent)
            #expect(choices([.copy, .atAgent, .chatgpt], picked: agent, programs: all) == [.copy, own, .chatgpt], "\(agent)")
            #expect(choices(nil, picked: agent, programs: all) == choices(ChatHandoff.defaultList, picked: agent, programs: all))
            #expect(choices(nil, picked: agent, programs: all).first == own, "\(agent): ⌥1")
        }
        // A list without it stays as it was configured.
        #expect(choices([.claudeCode, .geminiCLI, .copy], picked: .gemini, programs: all) == [.claudeCode, .geminiCLI, .copy])
        #expect(choices([.chatgpt, .kiroCLI], picked: .kiro, programs: all) == [.chatgpt, .kiroCLI])
        // In the config file it's "agent".
        let decoded = try JSONDecoder().decode(Config.self, from: Data(#"{"questionContinueIn": ["copy", "agent", "chatgpt"]}"#.utf8))
        #expect(decoded.questionContinueIn == [.copy, .atAgent, .chatgpt])
        let written = String(decoding: try JSONEncoder().encode(decoded), as: UTF8.self)
        #expect(written.contains(#""questionContinueIn":["copy","agent","chatgpt"]"#), "\(written)")

        // In the panel: the same configured list, @agent on Kiro CLI, then on Gemini CLI.
        for (agent, name) in [(AgentKind.kiro, "Kiro CLI"), (.gemini, "Gemini CLI")] {
            let rig = QCRig(programs: all) {
                $0.agent = agent
                $0.questionContinueIn = [.copy, .atAgent, .chatgpt]
            }
            await rig.ask("what is rust")
            await rig.key(qcCommandReturn)
            #expect(rig.c.handoffChoices == [.copy, ChatHandoff.Destination(agent: agent), .chatgpt], "\(agent)")
            await rig.key(qcOptionDigit(2))
            #expect(rig.launched.map(\.agent) == [agent], "\(agent): started \(rig.launched.map(\.agent))")
            #expect(rig.notices.last?.contains(name) == true, "\(agent): \(rig.notices)")
        }
    }

    /// "agent" never makes a choice twice: it stands for the picked agent's own entry, which is left out; it is never a
    /// choice itself; and only installed agents are offered. Every agent picked, every set installed, a few lists.
    @Test func handoff_atAgentNeverMakesDuplicates() {
        #expect(choices([.atAgent, .geminiCLI, .claudeCode, .atAgent], picked: .gemini, programs: Self.allPrograms) == [.geminiCLI, .claudeCode])
        #expect(choices([.geminiCLI, .chatgpt, .atAgent], picked: .gemini, programs: Self.allPrograms) == [.chatgpt, .geminiCLI])
        let lists: [[ChatHandoff.Destination]] = [
            ChatHandoff.defaultList, [.atAgent, .claudeCode, .atAgent, .claudeCode, .copy], [.kiroCLI, .atAgent, .geminiCLI],
            [.customAgent, .claudeWeb, .atAgent, .customAgent, .gemini, .copy], [.copy, .chatgpt],
        ]
        let programs = ["claude", "gemini", "kiro-cli", "muse"]
        for mask in 0..<16 {
            let here = Set(programs.indices.filter { mask & (1 << $0) != 0 }.map { programs[$0] })
            for agent in AgentKind.allCases {
                for list in lists {
                    let offered = choices(list, picked: agent, programs: here)
                    let label = "\(agent), \(here.sorted()), \(list.map(\.rawValue))"
                    #expect(Set(offered).count == offered.count, "duplicates: \(offered) for \(label)")
                    #expect(!offered.contains(.atAgent), "\(label)")
                    #expect(!offered.isEmpty, "\(label)")
                    for destination in offered { if let kind = destination.agent { #expect(installed(here)(kind), "\(destination) for \(label)") } }
                    if list.contains(.atAgent), installed(here)(agent) {
                        #expect(offered.contains(ChatHandoff.Destination(agent: agent)), "the agent picked missing for \(label)")
                    }
                }
            }
        }
    }

    /// "agent" with the agent picked not installed: neither it nor that agent's own entry is offered, in the list or in
    /// the panel (Claude Code doesn't stand in for it).
    @Test func handoff_atAgentForAMissingAgentIsHidden() async throws {
        #expect(choices([.atAgent, .geminiCLI, .claudeCode, .copy], picked: .gemini, programs: ["claude"]) == [.claudeCode, .copy])
        #expect(choices([.atAgent, .copy], picked: .kiro, programs: ["claude", "gemini"]) == [.copy])
        #expect(choices(nil, picked: .kiro, programs: ["claude"]) == [.claudeCode] + Self.web)
        // A custom agent without a command isn't installed.
        #expect(choices([.atAgent, .customAgent, .copy], picked: .custom, programs: Self.allPrograms, agentCommand: []) == [.copy])

        let rig = QCRig(programs: ["claude"]) {
            $0.agent = .gemini
            $0.questionContinueIn = [.atAgent, .geminiCLI, .copy]
        }
        await rig.ask("what is rust")
        await rig.key(qcCommandReturn)
        #expect(rig.c.handoffChoices == [.copy])
        await rig.key(qcOptionDigit(1))
        #expect(rig.copied.count == 1 && rig.launched.isEmpty)
    }

    /// An edit in Settings (a reorder, a chip taken out, one added) keeps the entries not shown now (an agent not
    /// installed, the agent "agent" stands for) in their places; only the chip taken out goes, with any copy of it;
    /// one added goes at the end. An agent installed later is then offered where it was.
    @Test func handoff_editsKeepTheAgentsNotShown() throws {
        let list = ChatHandoff.defaultList
        let shown = ChatHandoff.shownIndices(list, picked: .claude, installed: installed(["claude"]))
        #expect(shown.map { list[$0] } == [.atAgent, .claudeWeb, .chatgpt, .copy])
        // Nothing changed: the same list.
        #expect(ChatHandoff.edited(list, shown: shown, to: shown.map { list[$0] }) == list)

        // Reordered: the chips in their new order, the hidden agents still there and in their places.
        let reordered = edit(list, picked: .claude, programs: ["claude"]) { _ in [.copy, .chatgpt, .atAgent, .claudeWeb] }
        #expect(reordered == [.copy, .claudeCode, .geminiCLI, .kiroCLI, .customAgent, .chatgpt, .atAgent, .claudeWeb], "\(reordered)")
        #expect(choices(reordered, picked: .claude, programs: ["claude"]) == [.copy, .chatgpt, .claudeCode, .claudeWeb])
        // Gemini CLI and Kiro CLI installed later: offered, where they were.
        #expect(choices(reordered, picked: .claude, programs: ["claude", "gemini", "kiro-cli"])
                == [.copy, .geminiCLI, .kiroCLI, .chatgpt, .claudeCode, .claudeWeb])
        // The agent picked changed: "agent" is Gemini CLI now, and Claude Code (which it stood for) is back in its place.
        #expect(choices(reordered, picked: .gemini, programs: ["claude", "gemini"]) == [.copy, .claudeCode, .chatgpt, .geminiCLI, .claudeWeb])

        // A chip taken out: it goes, with its copies; the hidden agents stay.
        let twice: [ChatHandoff.Destination] = [.kiroCLI, .chatgpt, .geminiCLI, .copy, .chatgpt]
        let removed = edit(twice, picked: .claude, programs: []) { $0.filter { $0 != .chatgpt } }
        #expect(removed == [.kiroCLI, .geminiCLI, .copy], "\(removed)")
        // One added: at the end.
        let added = edit([.kiroCLI, .copy, .geminiCLI], picked: .claude, programs: []) { $0 + [.gemini] }
        #expect(added == [.kiroCLI, .copy, .geminiCLI, .gemini], "\(added)")
        // Agents not installed keep their exact places through a reorder.
        let swapped = edit([.kiroCLI, .claudeWeb, .geminiCLI, .copy], picked: .claude, programs: []) { _ in [.copy, .claudeWeb] }
        #expect(swapped == [.kiroCLI, .copy, .geminiCLI, .claudeWeb], "\(swapped)")
        #expect(choices(swapped, picked: .claude, programs: ["kiro-cli", "gemini"]) == [.kiroCLI, .copy, .geminiCLI, .claudeWeb])

        // Saved and loaded: the edited list as it is.
        var config = Config.default
        config.questionContinueIn = reordered
        let back = try JSONDecoder().decode(Config.self, from: JSONEncoder().encode(config))
        #expect(back.questionContinueIn == reordered)
    }

    /// Coordinator: during secure input, and in an app with no AI, the hand-off is refused (no agent started, nothing
    /// opened, the conversation still up), except Copy.
    @Test func handoff_refusedInSecureInputAndNoAIAppsExceptCopy() async throws {
        for refusal in ["secure", "noAI"] {
            let rig = QCRig(programs: Self.allPrograms) { $0.agentCommand = ["muse", "--"] }
            await rig.converse(2)
            if refusal == "secure" { rig.secure = true } else { rig.noAI = "No AI in this app" }
            await rig.key(qcCommandReturn)
            #expect(rig.c.handoffChoices.count == 7, "\(refusal): \(rig.c.handoffChoices)")
            for destination in rig.c.handoffChoices where destination != .copy {
                await rig.key(try qcOptionKey(for: destination, in: rig))
                #expect(rig.opened.isEmpty && rig.launched.isEmpty && rig.copied.isEmpty, "\(refusal) \(destination)")
                #expect(rig.c.isQuestionChat && rig.committed.isEmpty, "\(refusal) \(destination): the conversation should stay up")
                if !rig.c.showsHandoff { await rig.key(qcCommandReturn) }
            }
            #expect(!rig.notices.isEmpty, "\(refusal): nothing said")
            await rig.key(try qcOptionKey(for: .copy, in: rig))
            #expect(rig.copied.count == 1 && rig.copied.first?.contains(qcAnswer("q2")) == true, "\(refusal): copy")
            #expect(rig.requestCount == 2)
        }
    }

    /// Privacy: the hand-off carries the real text, not the placeholders of values hidden from our own requests.
    @Test func handoff_carriesTheRealValuesNotPlaceholders() async throws {
        let rig = QCRig {
            $0.redaction = RedactionSettings(enabled: true, customWords: ["Phoenix"])
            $0.questionContinueIn = [.copy, .claudeCode]
        }
        await rig.ask("is Phoenix on track")
        await rig.followUp("call +86 138 0013 8000 about Phoenix")
        await rig.key(qcCommandReturn)
        await rig.key(qcOptionDigit(1))
        let text = try #require(rig.copied.first)
        #expect(text.contains("is Phoenix on track") && text.contains("+86 138 0013 8000") && text.contains(qcAnswer("is Phoenix on track")))
        #expect(!text.contains("[ITEM_") && !text.contains("[PHONE_") && !text.contains("_1]"), "\(text)")
    }

    // MARK: History

    /// hist: the whole thread is saved, by its first question, once; each round updates it.
    @Test func hist_theWholeThreadIsSavedByItsFirstQuestion() async throws {
        let rig = QCRig()
        await rig.ask("what is rust")
        #expect(rig.saved.entries.map(\.question) == ["what is rust"])
        await rig.followUp("who made it")
        await rig.followUp("when")
        let entries = rig.saved.entries
        try #require(entries.count == 1)
        #expect(entries[0].question == "what is rust" && entries[0].answer == qcAnswer("when"))
        #expect(entries[0].thread == [
            QuestionChat.Round(question: "what is rust", answer: qcAnswer("what is rust")),
            QuestionChat.Round(question: "who made it", answer: qcAnswer("who made it")),
            QuestionChat.Round(question: "when", answer: qcAnswer("when")),
        ])
    }

    /// hist: a file from 0.6.3 (single answers) loads, each entry one round, and can be continued.
    @Test func hist_oldSingleAnswerFilesLoadAsOneRoundAndCanBeContinued() async throws {
        let json = """
            {
              "entries" : [
                {
                  "answer" : "A systems language.",
                  "date" : "2026-10-10T08:00:00Z",
                  "question" : "what is rust"
                },
                {
                  "answer" : "量子比特。",
                  "date" : "2026-10-09T08:00:00Z",
                  "question" : "量子计算是什么"
                }
              ]
            }
            """
        let rig = QCRig(historyJSON: json)
        let loaded = rig.saved.entries
        try #require(loaded.count == 2)
        #expect(loaded[0].thread == [QuestionChat.Round(question: "what is rust", answer: "A systems language.")])
        #expect(loaded[1].thread == [QuestionChat.Round(question: "量子计算是什么", answer: "量子比特。")])
        #expect(loaded[0].rounds == nil || loaded[0].rounds?.count == 1)
        // Picked, then continued.
        await rig.pick("q")
        await rig.key(k("1"))
        #expect(rig.c.showsSavedAnswer && rig.c.chatRounds == loaded[0].thread && rig.requestCount == 0)
        await rig.followUp("who made it")
        let sent = try #require(rig.requests.last)
        #expect(sent.messages.map(\.text) == ["what is rust", "A systems language.", "who made it"])
        let entries = rig.saved.entries
        #expect(entries.count == 2 && entries[0].question == "what is rust" && entries[0].thread.count == 2)
    }

    /// hist: a saved conversation picked shows its transcript and goes on; the saved thread is updated, not doubled.
    @Test func hist_aSavedThreadShowsItsTranscriptAndGoesOn() async throws {
        let rounds = [QuestionChat.Round(question: "what is rust", answer: "A language."),
                      QuestionChat.Round(question: "who made it", answer: "Graydon Hoare.")]
        let history = QuestionHistory(entries: [QuestionHistory.Entry(rounds: rounds, date: Date(timeIntervalSince1970: 1_790_000_000))])
        let rig = QCRig(history: history)
        await rig.pick("q")
        await rig.key(k("1"))
        #expect(rig.c.showsSavedAnswer && rig.requestCount == 0)
        #expect(rig.c.chatRounds == rounds && rig.c.chatRound == 2 && !rig.c.showsHandoff)
        #expect(rig.c.choices.map(\.text) == ["A language.", "Graydon Hoare."])
        await rig.followUp("when")
        let sent = try #require(rig.requests.last)
        #expect(sent.messages.map(\.text) == ["what is rust", "A language.", "who made it", "Graydon Hoare.", "when"])
        #expect(rig.c.chatRound == 3)
        let entries = rig.saved.entries
        try #require(entries.count == 1)
        #expect(entries[0].thread == rounds + [QuestionChat.Round(question: "when", answer: qcAnswer("when"))])
    }

    /// hist: a saved conversation of 5 rounds (the old limit's default; 12 too) picked shows no hand-off row and goes on:
    /// 0.7.8 (point 8) has no round limit. The next question is sent with every round before it.
    @Test func hist_aSavedLongThreadShowsNoHandoffRowAndGoesOn() async throws {
        for count in [5, 12] {
            let rounds = (1...count).map { QuestionChat.Round(question: "q\($0)", answer: "a\($0)") }
            let rig = QCRig(history: QuestionHistory(entries: [QuestionHistory.Entry(rounds: rounds, date: Date(timeIntervalSince1970: 1_790_000_000))]))
            await rig.pick("q")
            await rig.key(k("1"))
            #expect(rig.c.chatRounds == rounds && !rig.c.showsHandoff && rig.panel.handoff == nil, "\(count)")
            await rig.type("more")
            await rig.key(enterKey)
            #expect(rig.requestCount == 1 && rig.c.chatRound == count + 1, "\(count)")
            let sent = try #require(rig.requests.last)
            #expect(sent.messages.map(\.text) == rounds.flatMap { [$0.question, $0.answer] } + ["more"], "\(count)")
        }
    }

    /// Coordinator: ⌘R (and ⌘⇧R) re-asks a saved answer, past the cache; the fresh answer replaces the saved one.
    @Test func hist_commandRReasksASavedAnswer() async throws {
        let rig = QCRig()
        await rig.ask("what is rust")
        await rig.key(qcShiftReturn)
        #expect(rig.requestCount == 1)
        for key in [k("r", mods: .command), k("R", mods: [.command, .shift])] {
            rig.newField()
            await rig.pick("q")
            await rig.key(k("1"))
            #expect(rig.c.showsSavedAnswer)
            let before = rig.requestCount
            QCStubProtocol.enqueue(rig.host, .answer("A fresh answer \(before)."))
            await rig.key(key)
            #expect(rig.requestCount == before + 1, "\(key): not asked again past the cache")
            #expect(rig.requests.last?.messages.map(\.text) == ["what is rust"])
            #expect(rig.c.chatRounds.last?.answer == "A fresh answer \(before).")
            #expect(rig.saved.entries.first?.answer == "A fresh answer \(before).")
            await rig.key(escKey)
            await rig.key(escKey)
            await rig.key(escKey)
        }
    }

    /// Coordinator: ⌘R on a saved conversation asks its latest question again with the rounds before it; the thread
    /// keeps its length, the latest answer replaced.
    @Test func hist_commandRReasksASavedThreadsLatestQuestion() async throws {
        let rounds = [QuestionChat.Round(question: "what is rust", answer: "A language."),
                      QuestionChat.Round(question: "who made it", answer: "Graydon Hoare.")]
        let rig = QCRig(history: QuestionHistory(entries: [QuestionHistory.Entry(rounds: rounds, date: Date(timeIntervalSince1970: 1_790_000_000))]))
        await rig.pick("q")
        await rig.key(k("1"))
        QCStubProtocol.enqueue(rig.host, .answer("Graydon Hoare, at Mozilla."))
        await rig.key(k("r", mods: .command))
        let sent = try #require(rig.requests.last)
        #expect(rig.requestCount == 1)
        #expect(sent.messages.map(\.text) == ["what is rust", "A language.", "who made it"])
        #expect(rig.c.chatRounds.map(\.answer) == ["A language.", "Graydon Hoare, at Mozilla."])
        let entries = rig.saved.entries
        #expect(entries.count == 1 && entries.first?.thread.map(\.answer) == ["A language.", "Graydon Hoare, at Mozilla."])
    }

    /// Coordinator: ⌘R on a saved conversation goes past the cache: the conversation asked here before (cached) is
    /// asked again.
    @Test func hist_commandRReasksASavedThreadPastTheCache() async throws {
        let rig = QCRig()
        await rig.converse(2)
        await rig.key(qcShiftReturn)
        #expect(rig.requestCount == 2)
        rig.newField()
        await rig.pick("q")
        await rig.key(k("1"))
        #expect(rig.c.showsSavedAnswer && rig.c.chatRound == 2)
        await rig.key(k("r", mods: .command))
        #expect(rig.requestCount == 3, "the cached answer was used")
        #expect(rig.requests.last?.messages.map(\.text) == ["q1", qcAnswer("q1"), "q2"])
    }

    /// Coordinator: R is an ordinary letter on a saved answer: it starts a follow-up; nothing is asked.
    @Test func hist_plainRStartsAFollowUp() async throws {
        let rig = QCRig(history: QuestionHistory(entries: [QuestionHistory.Entry(question: "what is rust", answer: "A language.",
                                                                                  date: Date(timeIntervalSince1970: 1_790_000_000))]))
        await rig.pick("q")
        await rig.key(k("1"))
        await rig.key(k("r"))
        #expect(rig.requestCount == 0 && rig.c.refineLine == "r")
        await rig.type("ust history")
        await rig.key(enterKey)
        #expect(rig.requests.last?.messages.map(\.text) == ["what is rust", "A language.", "rust history"])
    }

    // MARK: CHANGE 2: one rule for the result panel

    let improveLines = "EN: I have an apple.\nEN: I've got an apple.\nEN: I own an apple."

    func improveShown(_ rig: QCRig) async {
        QCStubProtocol.enqueue(rig.host, .answer(improveLines))
        await rig.pick("i")
        #expect(rig.c.draft == "@improve ")
        await rig.type("i has a apple")
        await rig.key(enterKey)
        #expect(rig.rows == ["I have an apple.", "I've got an apple.", "I own an apple."])
    }

    /// CHANGE 2 @improve: ⇧⏎ sends the refine (0.6.3's `<refine>` request), ⏎ inserts the selected version dropping a
    /// half-typed instruction, ⇧⏎ with nothing typed inserts as typed, Esc steps back.
    @Test func c2_improveRefinesWithShiftReturnAndReturnInserts() async throws {
        let configure: (inout Config) -> Void = { $0.outputLanguages = [.english]; $0.rewriteStyles = [] }
        // ⏎ with an instruction typed: the selected version goes in, nothing is sent.
        let insert = QCRig(configure: configure)
        await improveShown(insert)
        await insert.type("shorter")
        #expect(insert.c.refineLine == "shorter")
        let out = await insert.key(enterKey)
        #expect(!QCRig.asks(out) && insert.requestCount == 1 && insert.committed == ["I have an apple."])

        // ⇧⏎: the refine, as 0.6.3 sent it.
        let refine = QCRig(configure: configure)
        await improveShown(refine)
        await refine.type("shorter")
        QCStubProtocol.enqueue(refine.host, .answer("EN: An apple.\nEN: Got an apple.\nEN: Apple here."))
        let run = await refine.key(qcShiftReturn)
        #expect(run.contains { if case .startRefine = $0 { return true } else { return false } })
        let sent = try #require(refine.requests.last)
        #expect(refine.requestCount == 2 && sent.lastUser.contains("<refine>") && sent.lastUser.contains("shorter"), "\(sent.lastUser)")
        #expect(refine.rows == ["An apple.", "Got an apple.", "Apple here."])
        #expect(refine.c.refineHistory == ["shorter"])
        // Esc steps back to the versions before it.
        await refine.key(escKey)
        #expect(refine.rows == ["I have an apple.", "I've got an apple.", "I own an apple."])

        // ⇧⏎ with nothing typed: as typed.
        let typed = QCRig(configure: configure)
        await improveShown(typed)
        let draft = typed.c.draft
        let asTyped = await typed.key(qcShiftReturn)
        #expect(!QCRig.asks(asTyped) && typed.committed == [draft] && typed.requestCount == 1)
    }

    /// CHANGE 2 prompt commands: the same keys.
    @Test func c2_promptCommandsRefineWithShiftReturnAndReturnInserts() async throws {
        let catalog = Command.catalog([CustomCommand(name: "respond", type: .prompt, prompt: "Write a polite reply.")])
        for shift in [false, true] {
            let rig = QCRig(commands: catalog)
            QCStubProtocol.enqueue(rig.host, .answer("Thank you, I'd be glad to come."), .answer("Thanks, I'll come."))
            await rig.pick("resp")
            #expect(rig.c.draft == "@respond ")
            await rig.type("thanks for the invite")
            await rig.key(enterKey)
            #expect(rig.requestCount == 1 && rig.c.canRefine)
            await rig.type("shorter")
            await rig.key(shift ? qcShiftReturn : enterKey)
            if shift {
                #expect(rig.requestCount == 2 && rig.requests.last?.lastUser.contains("<refine>") == true)
                #expect(rig.rows.last == "Thanks, I'll come." && rig.committed.isEmpty)
                #expect(!rig.c.isQuestionChat)
            } else {
                #expect(rig.requestCount == 1 && rig.committed == ["Thank you, I'd be glad to come."])
            }
        }
    }

    /// CHANGE 2 selection commands: on a selection, ⏎ replaces it with the selected version (an instruction typed is
    /// dropped); ⇧⏎ refines.
    @Test func c2_selectionCommandsFollowTheSameKeys() async throws {
        let selection = Composer.Selection(text: "i has a apple", range: 4..<17)
        let configure: (inout Config) -> Void = { $0.outputLanguages = [.english]; $0.rewriteStyles = [] }
        for shift in [false, true] {
            let rig = QCRig(selection: selection, configure: configure)
            QCStubProtocol.enqueue(rig.host, .answer(improveLines), .answer("EN: An apple.\nEN: Got an apple.\nEN: Apple here."))
            await rig.pick("i")
            #expect(rig.c.selectionInUse == "i has a apple")
            await rig.key(enterKey)
            #expect(rig.rows == ["I have an apple.", "I've got an apple.", "I own an apple."])
            await rig.type("shorter")
            await rig.key(shift ? qcShiftReturn : enterKey)
            if shift {
                #expect(rig.requestCount == 2 && rig.requests.last?.lastUser.contains("<refine>") == true)
                #expect(rig.rows == ["An apple.", "Got an apple.", "Apple here."] && rig.replaced.isEmpty && rig.committed.isEmpty)
            } else {
                #expect(rig.requestCount == 1 && rig.replaced == ["I have an apple."] && rig.committed.isEmpty)
            }
        }
    }

    /// CHANGE 2 @translate: no refine. Typing after its results goes back to its text (the results dropped, the letters
    /// continuing it), and ⏎ translates the edited text again as a normal request.
    @Test func c2_translateHasNoRefineTypingGoesBackToItsText() async throws {
        let rig = QCRig { $0.outputLanguages = [.english] }
        QCStubProtocol.enqueue(rig.host, .answer("EN: Hello."), .answer("EN: Hello there."))
        await rig.pick("t")
        #expect(rig.c.draft == "@translate ")
        await rig.type("hello")
        await rig.key(enterKey)
        #expect(rig.requestCount == 1 && rig.c.isLevelTwo && !rig.c.canRefine)
        await rig.type("s")
        #expect(!rig.c.isLevelTwo && rig.c.refineLine == nil && rig.c.draft == "@translate hellos", "\(rig.c.draft)")
        let again = await rig.key(enterKey)
        #expect(again.contains(.startConversion(input: "hellos", id: 2)), "\(again)")
        #expect(rig.requestCount == 2 && rig.c.isLevelTwo && !rig.c.canRefine)
        let sent = try #require(rig.requests.last)
        #expect(!sent.lastUser.contains("<refine>") && sent.lastUser == "hellos")
        #expect(sent.messages.count == rig.requests[0].messages.count)
        // ⇧⏎ on its results with nothing typed: as typed.
        let draft = rig.c.draft
        await rig.key(qcShiftReturn)
        #expect(rig.committed == [draft] && rig.requestCount == 2)
    }

    // MARK: The live-data rule

    /// live: the rule is in @question's system prompt only (every round, and a question about a selection); @improve,
    /// @translate, a prompt command and a command on a selection don't have it, nor 0.7.8's drafts rule after it.
    @Test func live_theRuleIsInQuestionOnly() async throws {
        let question = QCRig()
        await question.converse(2)
        let rule = try #require(qcLiveRule(in: question.requests[0].system))
        #expect(qcLooksLikeTheLiveRule(rule))
        #expect(question.requests.allSatisfy { $0.system == qcSystem063 + " " + rule })

        let about = QCRig(selection: Composer.Selection(text: "Error 404 at the users page", range: 0..<27))
        await about.pick("q")
        await about.type("what does this mean")
        await about.key(enterKey)
        #expect(about.requests.first.map { $0.system.hasSuffix(rule) } == true)

        var others: [(String, QCSent)] = []
        let configure: (inout Config) -> Void = { $0.outputLanguages = [.english] }
        let improve = QCRig(configure: configure)
        await improve.pick("i")
        await improve.type("i has a apple")
        await improve.key(enterKey)
        others += improve.requests.map { ("@improve", $0) }
        let translate = QCRig(configure: configure)
        await translate.pick("t")
        await translate.type("hello")
        await translate.key(enterKey)
        others += translate.requests.map { ("@translate", $0) }
        let reply = QCRig(commands: Command.catalog([CustomCommand(name: "respond", type: .prompt, prompt: "Write a polite reply.")]))
        await reply.pick("resp")
        await reply.type("thanks")
        await reply.key(enterKey)
        others += reply.requests.map { ("prompt command", $0) }
        let edit = QCRig(selection: Composer.Selection(text: "this sentance have a error", range: 0..<26), configure: configure)
        await edit.pick("i")
        await edit.type("more formal")
        await edit.key(enterKey)
        others += edit.requests.map { ("edit on a selection", $0) }
        #expect(others.count == 4)
        for (name, sent) in others {
            #expect(!sent.body.contains(rule) && !sent.system.lowercased().contains("live information")
                    && !sent.system.contains(Prompt.draftsRule), "\(name): \(sent.system)")
        }
    }
}
