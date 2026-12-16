import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Written from the spec by a separate agent (rule 11). The spec: (1) when @question goes to the input method's own Kiro
// CLI session and it answered every round, "go on in the session" (`.claudeSession`) starts Kiro CLI afresh in Terminal
// with the whole conversation (as `.kiroCLI` does), never `continueClaudeSession`; Claude Code's session is unchanged.
// (2) A saved conversation picked again from the recent questions is never handed to the session: the button and ⌘⏎
// go elsewhere, never `continueClaudeSession`.

struct HandoffKiroAndReopenedTests {
    typealias Destination = ChatHandoff.Destination

    static let commandReturn = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .command)
    static let programs: Set<String> = ["claude", "kiro-cli"]

    let folder = TestScratch.temporary("handoff-kiro-reopened-\(UUID().uuidString)")

    struct Started: Sendable {
        var arguments: [String]
        var prompt: String
    }

    /// A field whose `@question` goes to `agent`'s session (R1), and what its hand-offs asked of the shell (R4).
    final class Rig {
        let host: FakeHost
        let fake: FakeClaude
        let session: ClaudeSessionManager
        let stub: String
        let started = Locked<[Started]>(initialState: [])
        let resumed = Locked<[String]>(initialState: [])
        /// The Kiro requests replied to, by process and id.
        private var replied = Set<String>()
        private var sessions = 0

        init(_ agent: SessionAgent, folder: URL, history: QuestionHistory = QuestionHistory()) {
            let (fake, stub) = (FakeClaude(), "hkr-\(UUID().uuidString.lowercased()).test")
            (self.fake, self.stub) = (fake, stub)
            var config = Config.default
            config.uiLanguage = "en"
            config.setOrder([Language.chinese, .english])
            config.provider = .anthropic
            config.anthropic = ProviderSettings(baseURL: "https://\(stub)")
            config.questionBackend = QuestionBackend(agent)
            config.agent = .kiro
            if agent == .kiro {
                var kiro = ACPBackend.kiro
                kiro.base = folder.appendingPathComponent("kiro")
                session = ClaudeSessionManager(backend: kiro, launcher: fake)
            } else {
                session = ClaudeSessionManager(launcher: fake, store: ClaudeSessionStore(directory: folder.appendingPathComponent("claude")),
                                               userSettings: { nil })
            }
            let fixed = config, programs = HandoffKiroAndReopenedTests.programs, engine = FakeEngine()
            let converter = Converter(client: BedrockClient(session: QHAcceptanceURLProtocol.session()), loadConfig: { fixed },
                                      loadCredentials: { _ in throw CocoaError(.userCancelled) },
                                      loadKey: { _, _ in "sk-test-EXAMPLE" }, loadJargon: { _ in [] },
                                      questionSessions: [agent: session], hasAWSProfile: { _ in false })
            var services = SessionServices(converter: converter, loadSettings: { fixed })
            services.loadQuestionHistory = { history }
            services.levelOne = { .engine(engine) }
            services.agentInstalled = { kind, custom in kind.program(custom: custom).map(programs.contains) ?? false }
            let (started, resumed) = (started, resumed)
            services.continueInAgent = { arguments, prompt in started.withLock { $0.append(Started(arguments: arguments, prompt: prompt)) } }
            services.continueClaudeSession = { followUp in resumed.withLock { $0.append(followUp) } }
            host = FakeHost(services: services)
            host.focus()
            host.composer.setInputMode(.english)
        }

        /// The provider's next answers.
        func provider(answers: String...) { QHAcceptanceURLProtocol.script(answers, for: stub) }

        /// "@question `text`" ⏎: a new conversation.
        func ask(_ text: String) {
            host.press(FakeHost.at)
            host.type("question")
            host.press(FakeHost.tab)
            host.type(text)
            host.press(FakeHost.enter)
        }

        /// The next question of the conversation.
        func followUp(_ text: String) {
            host.type(text)
            host.press(FakeHost.enter)
        }

        /// Out of the conversation (R5).
        func leave() {
            for _ in 0..<3 where host.composer.isQuestionChat || host.panel != nil { host.press(FakeHost.escape) }
        }

        /// Waits for round `round`'s answer, `text`, to be in; who answered it (nil: it didn't come).
        func answered(_ text: String, round: Int) -> QuestionBackend? {
            let host = self.host
            let done = host.settle(timeout: 20) {
                host.composer.isQuestionChat && host.composer.phase == .choosing && host.composer.chatRound == round
                    && String(describing: host.panel).contains(text)
            }
            return done ? host.session.lastAnswer?.by : nil
        }

        /// Kiro CLI as `kiro-cli acp` answers (R1): the handshake and new sessions as they come, in the input method's
        /// mode, until its next prompt, which it answers `text`, or (nil) fails signed out before any of an answer (R2).
        /// False: no prompt came.
        func kiro(answering text: String?) -> Bool {
            let modes: [String: Any] = ["currentModeId": ACPBackend.kiroMode, "availableModes": [["id": ACPBackend.kiroMode]]]
            let deadline = Date().addingTimeInterval(20)
            while Date() < deadline {
                guard let process = fake.last else {
                    host.settle(timeout: 0.02) { false }
                    continue
                }
                for line in process.lines {
                    guard let method = line["method"] as? String, let id = line["id"],
                          replied.insert("\(ObjectIdentifier(process)) \(id)").inserted else { continue }
                    func reply(_ outcome: [String: Any]) { process.say(["jsonrpc": "2.0", "id": id].merging(outcome) { $1 }) }
                    switch method {
                    case "initialize": reply(["result": ["protocolVersion": 1, "agentCapabilities": ["loadSession": true]]])
                    case "session/new":
                        sessions += 1
                        reply(["result": ["sessionId": "sess_\(sessions)", "modes": modes]])
                    case "session/load": reply(["result": ["modes": modes]])
                    case "session/prompt":
                        guard let text else {
                            reply(["error": ["code": -32000, "message": "Authentication required. Not logged in."]])
                            return true
                        }
                        let sessionID = (line["params"] as? [String: Any])?["sessionId"] as? String ?? ""
                        process.say(["jsonrpc": "2.0", "method": "session/update",
                                     "params": ["sessionId": sessionID, "update": ["sessionUpdate": "agent_message_chunk",
                                                                            "content": ["type": "text", "text": text]]]])
                        reply(["result": ["stopReason": "end_turn"]])
                        return true
                    default: reply(["result": [String: Any]()])
                    }
                }
                host.settle(timeout: 0.02) { false }
            }
            return false
        }

        /// The conversation's button clicked (`SessionEvent.handoff(0)`), or ⌘⏎'s `digit`-th picked.
        func handOff(_ digit: Int = 0) {
            host.send(.handoff(digit))
            // A session resumed is asked for off the key's thread: given the time it takes to come, if it does.
            let resumed = self.resumed
            host.settle(timeout: 1) { !resumed.withLock { $0.isEmpty } }
        }

        var startedNow: [Started] { started.withLock { $0 } }
        var resumedNow: [String] { resumed.withLock { $0 } }
    }


    @Test func kiroSessionAnsweredEveryRound_startsKiroAfreshWithTheConversation() async throws {
        try await withInterfaceLanguage("en") {
            let rig = Rig(.kiro, folder: folder)
            defer { rig.session.stop() }
            rig.ask("what is rust")
            try #require(rig.kiro(answering: "Rust is a systems language."), "the premise: Kiro was asked")
            try #require(rig.answered("Rust is a systems language.", round: 1) == .kiroSession, "the premise: Kiro answered")
            rig.followUp("shorter")
            try #require(rig.kiro(answering: "Rust: fast."), "the premise: Kiro was asked again")
            try #require(rig.answered("Rust: fast.", round: 2) == .kiroSession, "the premise: Kiro answered round 2")
            rig.handOff()
            #expect(rig.resumedNow.isEmpty, "the session was resumed: \(rig.resumedNow)")
            let started = rig.startedNow
            #expect(started.count == 1 && started.first?.arguments.first == "kiro-cli", "started: \(started.map(\.arguments))")
            let prompt = started.first?.prompt ?? ""
            #expect(["what is rust", "Rust is a systems language.", "shorter", "Rust: fast."].allSatisfy(prompt.contains),
                    "the first message: \(prompt)")
        }
    }

    @Test func claudeSessionAnsweredEveryRound_stillResumesTheSession() async throws {
        try await withInterfaceLanguage("en") {
            let rig = Rig(.claude, folder: folder)
            defer { rig.session.stop() }
            rig.ask("what is rust")
            let deadline = Date().addingTimeInterval(20)
            while rig.fake.last == nil, Date() < deadline { rig.host.settle(timeout: 0.02) { false } }
            let process = try #require(rig.fake.last, "the premise: Claude Code was asked")
            process.started()
            process.text("Rust is a language.")
            process.done("Rust is a language.")
            try #require(rig.answered("Rust is a language.", round: 1) == .claudeSession, "the premise: the session answered")
            try #require(rig.host.composer.continueTarget == .claudeSession, "\(String(describing: rig.host.composer.continueTarget))")
            rig.handOff()
            #expect(rig.resumedNow.count == 1, "resumed: \(rig.resumedNow)")
            #expect(rig.startedNow.isEmpty, "started: \(rig.startedNow.map(\.arguments))")
        }
    }

    @Test func reopenedSavedConversation_isNeverHandedToTheSession() async throws {
        try await withInterfaceLanguage("en") {
            let thread = [QuestionChat.Round(question: "what is rust", answer: "Rust is a language."),
                          QuestionChat.Round(question: "shorter", answer: "Rust: fast.")]
            let rig = Rig(.claude, folder: folder,
                          history: QuestionHistory(entries: [QuestionHistory.Entry(rounds: thread, date: Date(timeIntervalSince1970: 1))]))
            defer { rig.session.stop() }
            rig.host.composer.now = { Date(timeIntervalSince1970: 9) }
            rig.host.press(FakeHost.at)
            rig.host.type("question")
            rig.host.press(FakeHost.tab)
            rig.host.type("1")
            try #require(rig.host.composer.showsSavedAnswer, "the premise: the saved conversation is shown")
            let composer = rig.host.composer
            #expect(composer.continueTarget != .claudeSession, "\(String(describing: composer.continueTarget))")
            #expect(!composer.handoffShown.contains(.claudeSession), "\(composer.handoffShown)")
            rig.handOff()
            #expect(rig.resumedNow.isEmpty, "the session was resumed: \(rig.resumedNow)")
            let started = rig.startedNow
            #expect(started.count == 1, "started: \(started.map(\.arguments))")
            let prompt = started.first?.prompt ?? ""
            #expect(["what is rust", "Rust is a language.", "shorter", "Rust: fast."].allSatisfy(prompt.contains), "the first message: \(prompt)")
        }
    }
}
