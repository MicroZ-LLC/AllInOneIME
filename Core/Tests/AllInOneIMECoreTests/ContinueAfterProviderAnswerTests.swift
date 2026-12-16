import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Reproduces a bug seen on the owner's Mac (AGENTS.md rule 20): Settings send @question to the input method's own Kiro
// CLI session; the provider answered in its place (the session unavailable, or failing before it answered); the
// conversation's continue button then resumed the input method's Kiro session (`.claudeSession`,
// `.continueClaudeSession`: `kiro-cli chat --resume-id`), which never had the conversation: Kiro opened an empty chat.
// Written from the spec by a separate agent (rules 11 and 20), not by whoever fixes it. The spec: once any answer of the
// conversation came from the provider, the conversation isn't in the session, so neither the button nor ⌘⏎'s list
// offers going on in it; they behave as when the questions go to the provider: the button goes to `providerContinue`
// (the provider model's maker's CLI, the whole conversation its first message), and ⌘⏎'s session row is replaced as
// `handoffShown` replaces it for `askedWithFront` (the session's agent started afresh) or removed. Where every answer
// came from the session, nothing changes; a new conversation starts over. How it is read here:
//  R1. "In a field": a real `InputSession` in `FakeHost`, its question session a fake CLI (`FakeClaude`: Kiro CLI
//      answering as `kiro-cli acp` does, or Claude Code), the provider the Claude API stubbed (`QHAcceptanceURLProtocol`,
//      no network, an obviously fake key). This Mac has Claude Code and Kiro CLI; `@agent` hands to Kiro CLI, so ⌘⏎'s
//      first other choice (Kiro CLI) is never taken for the maker's (Claude Code: the provider's model is a Claude one).
//  R2. "The session can't answer": its program isn't there (`FakeClaude.missing`), or its turn fails signed out before
//      any of the answer (the provider answers then, `ConversionUpdate.answeredBy == .provider`).
//  R3. ⌘⏎'s list: none of `handoffShown` is `.claudeSession`, its panel rows name no "(this session)", and every other
//      choice the list would have without the session is still offered; whether the session's agent takes its place
//      (`.kiroCLI`) or not is left to the fix. Picked, ⌘⏎'s first starts a CLI with the whole conversation.
//  R4. What a click or a pick did: the CLI started in Terminal (`SessionServices.continueInAgent`) and the session
//      resumed (`continueClaudeSession`), as the shell would be asked to.
//  R5. "A new conversation" is a new `@question` after leaving the one before with Esc.

struct ContinueAfterProviderAnswerTests {
    typealias Destination = ChatHandoff.Destination

    static let commandReturn = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .command)
    static let programs: Set<String> = ["claude", "kiro-cli"]

    let folder = TestScratch.temporary("continue-after-provider-\(UUID().uuidString)")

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

        init(_ agent: SessionAgent, folder: URL) {
            let (fake, stub) = (FakeClaude(), "capa-\(UUID().uuidString.lowercased()).test")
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
            let fixed = config, programs = ContinueAfterProviderAnswerTests.programs, engine = FakeEngine()
            let converter = Converter(client: BedrockClient(session: QHAcceptanceURLProtocol.session()), loadConfig: { fixed },
                                      loadCredentials: { _ in throw CocoaError(.userCancelled) },
                                      loadKey: { _, _ in "sk-test-EXAMPLE" }, loadJargon: { _ in [] },
                                      questionSessions: [agent: session], hasAWSProfile: { _ in false })
            var services = SessionServices(converter: converter, loadSettings: { fixed })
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

    /// ⌘⏎'s list has no "go on in the input method's session", and keeps every other choice (R3).
    static func expectNoSessionInList(_ rig: Rig, own: Destination, sourceLocation: SourceLocation = #_sourceLocation) {
        let shown = rig.host.composer.handoffShown
        #expect(!shown.contains(.claudeSession), "⌘⏎'s list: \(shown)", sourceLocation: sourceLocation)
        let installed: (AgentKind) -> Bool = { $0.program().map(programs.contains) ?? false }
        let others = ChatHandoff.choices(nil, picked: .kiro, installed: installed).filter { $0 != own }
        #expect(others.allSatisfy(shown.contains), "\(others) not all in \(shown)", sourceLocation: sourceLocation)
    }

    /// The button goes to the provider's maker's CLI (Claude Code: a Claude model answered), so named (R1).
    static func expectButtonGoesToTheMaker(_ rig: Rig, sourceLocation: SourceLocation = #_sourceLocation) {
        let composer = rig.host.composer
        #expect(composer.continueTarget == .claudeCode, "the button: \(String(describing: composer.continueTarget))",
                sourceLocation: sourceLocation)
        let button = rig.host.panel?.chat?.continueButton
        #expect(button?.accessibilityLabel == "Continue in Claude Code", "\(String(describing: button))", sourceLocation: sourceLocation)
    }

    // MARK: - 1. The provider answered the question

    /// Kiro CLI's session (and Claude Code's) chosen, its program not there: the provider answers; the button starts
    /// Claude Code with the conversation, never the session; ⌘⏎'s list has no session row.
    @Test(arguments: [SessionAgent.kiro, .claude])
    func providerAnsweredTheQuestion_theButtonGoesToTheMakerNotTheSession(agent: SessionAgent) async throws {
        try await withInterfaceLanguage("en") {
            let rig = Rig(agent, folder: folder)
            defer { rig.session.stop() }
            rig.fake.missing = true
            rig.provider(answers: "Rust is a language.")
            rig.ask("what is rust")
            try #require(rig.answered("Rust is a language.", round: 1) == .provider, "the premise: the provider answered")
            #expect(rig.host.composer.continueTarget != .claudeSession, "the button resumes the session that never had it")
            Self.expectButtonGoesToTheMaker(rig)
            Self.expectNoSessionInList(rig, own: Destination(agent: agent.agentKind ?? .claude))
            rig.handOff()
            #expect(rig.resumedNow.isEmpty, "the session was resumed (an empty chat): \(rig.resumedNow)")
            let started = rig.startedNow
            #expect(started.map(\.arguments) == [["claude", "--"]], "started in Terminal: \(started.map(\.arguments))")
            let prompt = started.first?.prompt ?? ""
            #expect(prompt.contains("what is rust") && prompt.contains("Rust is a language."), "the first message: \(prompt)")
        }
    }

    // MARK: - 2. The session answered, then the provider

    /// Kiro CLI's session answered round 1; round 2 it failed signed out and the provider answered: any answer of the
    /// provider's takes the session off the button and ⌘⏎'s list; ⌘⏎'s first starts a CLI with both rounds.
    @Test func providerAnsweredAFollowUp_theSessionIsOfferedNoMore() async throws {
        try await withInterfaceLanguage("en") {
            let rig = Rig(.kiro, folder: folder)
            defer { rig.session.stop() }
            rig.ask("what is rust")
            try #require(rig.kiro(answering: "Rust is a systems language."), "the premise: Kiro was asked")
            try #require(rig.answered("Rust is a systems language.", round: 1) == .kiroSession, "the premise: Kiro answered")
            rig.provider(answers: "Rust: fast and safe.")
            rig.followUp("shorter")
            try #require(rig.kiro(answering: nil), "the premise: Kiro was asked again")
            try #require(rig.answered("Rust: fast and safe.", round: 2) == .provider, "the premise: the provider answered round 2")
            #expect(rig.host.composer.continueTarget != .claudeSession, "the button resumes the session that missed round 2")
            Self.expectButtonGoesToTheMaker(rig)
            Self.expectNoSessionInList(rig, own: .kiroCLI)
            rig.host.press(Self.commandReturn)
            let rows = rig.host.panel?.handoff?.choices.map(\.name) ?? []
            #expect(!rows.isEmpty && !rows.contains { $0.contains("(this session)") }, "⌘⏎'s rows: \(rows)")
            rig.handOff(1)
            #expect(rig.resumedNow.isEmpty, "⌘⏎'s first resumed the session: \(rig.resumedNow)")
            let started = rig.startedNow
            let prompt = started.first?.prompt ?? ""
            #expect(started.count == 1, "started in Terminal: \(started.map(\.arguments))")
            #expect(["what is rust", "Rust is a systems language.", "shorter", "Rust: fast and safe."].allSatisfy(prompt.contains),
                    "the first message: \(prompt)")
        }
    }

    // MARK: - 3. The session answered every round (unchanged)

    @Test func sessionAnsweredEveryRound_goesOnInTheSessionAsBefore() async throws {
        try await withInterfaceLanguage("en") {
            let rig = Rig(.kiro, folder: folder)
            defer { rig.session.stop() }
            rig.ask("what is rust")
            try #require(rig.kiro(answering: "Rust is a systems language."), "the premise: Kiro was asked")
            try #require(rig.answered("Rust is a systems language.", round: 1) == .kiroSession, "the premise: Kiro answered")
            rig.followUp("shorter")
            try #require(rig.kiro(answering: "Rust: fast."), "the premise: Kiro was asked again")
            try #require(rig.answered("Rust: fast.", round: 2) == .kiroSession, "the premise: Kiro answered round 2")
            #expect(rig.host.composer.continueTarget == .claudeSession, "\(String(describing: rig.host.composer.continueTarget))")
            #expect(rig.host.composer.handoffShown.first == .claudeSession, "\(rig.host.composer.handoffShown)")
            // Kiro: starts afresh with the conversation (owner 2026-12-15: its chat resumes without showing the rounds)
            rig.handOff()
            #expect(rig.resumedNow.isEmpty, "resumed: \(rig.resumedNow)")
            let started = rig.startedNow
            #expect(started.count == 1, "started in Terminal: \(started.map(\.arguments))")
            let prompt = started.first?.prompt ?? ""
            #expect(["what is rust", "Rust is a systems language.", "shorter", "Rust: fast."].allSatisfy(prompt.contains),
                    "the first message: \(prompt)")
        }
    }

    // MARK: - 4. A new conversation starts over

    /// After a conversation the provider answered (Kiro CLI not there), Kiro CLI installed and a new `@question` it
    /// answers: that one goes on in the session again.
    @Test func aNewConversationTheSessionAnswers_goesOnInTheSessionAgain() async throws {
        try await withInterfaceLanguage("en") {
            let rig = Rig(.kiro, folder: folder)
            defer { rig.session.stop() }
            rig.fake.missing = true
            rig.provider(answers: "Rust is a language.")
            rig.ask("what is rust")
            try #require(rig.answered("Rust is a language.", round: 1) == .provider, "the premise: the provider answered")
            #expect(rig.host.composer.continueTarget == .claudeCode,
                    "the provider's conversation: \(String(describing: rig.host.composer.continueTarget))")
            #expect(!rig.host.composer.handoffShown.contains(.claudeSession), "\(rig.host.composer.handoffShown)")
            rig.leave()
            try #require(!rig.host.composer.isQuestionChat, "the premise: out of the conversation")
            rig.fake.missing = false
            rig.ask("what is go")
            try #require(rig.kiro(answering: "Go is a language."), "the premise: Kiro was asked")
            try #require(rig.answered("Go is a language.", round: 1) == .kiroSession, "the premise: Kiro answered the new one")
            #expect(rig.host.composer.continueTarget == .claudeSession,
                    "the session's conversation: \(String(describing: rig.host.composer.continueTarget))")
            #expect(rig.host.composer.handoffShown.first == .claudeSession, "\(rig.host.composer.handoffShown)")
            // Kiro: starts afresh with the conversation (owner 2026-12-15: its chat resumes without showing the rounds)
            rig.handOff()
            let started = rig.startedNow
            #expect(rig.resumedNow.isEmpty && started.count == 1, "resumed \(rig.resumedNow), started \(started.map(\.arguments))")
            let prompt = started.first?.prompt ?? ""
            #expect(["what is go", "Go is a language."].allSatisfy(prompt.contains), "the first message: \(prompt)")
        }
    }
}
