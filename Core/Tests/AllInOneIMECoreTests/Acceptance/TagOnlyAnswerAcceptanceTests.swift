import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for "an answer that is only a control tag is not an answer" (fixes after 0.7.8, G1), written from
// the spec by a separate agent (AGENTS.md rules 11 and 20), not by whoever fixes it. The owner's case: "@ 总结这个" in
// Slack, answered by the input method's Claude Code session; the whole answer was `<reasoning_effort>10</reasoning_effort>`,
// shown as the answer. The spec: an answer whose whole text (trimmed) is only one or more XML-like tags with no other
// words is never shown as the answer or inserted; it is treated like an empty answer: asked again once automatically
// (same request, same backend); if the second answer is also only tags or empty, the existing "no answer" failure state
// is shown. Every backend, every AI conversation (@question, AI commands, @reply). Answers with tags among real text are
// untouched. How it is read here:
//  T1. "Through the product": a real `InputSession` in `FakeHost` (keys in, panels and insertions out), its `Converter`
//      answering from a stand-in backend: the on-device model (`ScriptedModel`, every request kept), the Claude API
//      (`QCStubProtocol`, every request kept, no network, an obviously fake key), or Kiro CLI's session
//      (`ContinueAfterProviderAnswerTests.Rig`, `FakeClaude` answering as `kiro-cli acp` does).
//  T2. "Asked again once": the backend gets exactly two requests for the round (a tag-only answer, then a real one);
//      exactly two and then the failure for two tag-only (or tag-only then empty) answers; exactly one for an answer
//      that is real text, tags among it or not. Counted after a quiet spell, so a third request would be seen.
//  T3. "Never shown": no panel the session drew, from the key that asked to the end, has the tag-only answer's text
//      (nor what is inside its tags); "never inserted": nothing put in the field has it.
//  T4. "The failure state": the panel says what went wrong (`PanelModel.status` `.error`), nothing is still being asked,
//      and no answer of the round is shown; for @question's first round the existing retry (Space, as its footer says)
//      asks once more.
//  T5. A follow-up round: the earlier round's answer stays; only the new round is asked again.

struct TagOnlyAnswerAcceptanceTests {
    /// The owner's answer.
    static let ownersTags = "<reasoning_effort>10</reasoning_effort>"
    /// What patience a wait for what should come gets: it ends once that has come, so only a failure waits it out.
    static let patience: TimeInterval = 20
    /// How long nothing more must come for a count to be final.
    static let quiet: TimeInterval = 0.8

    /// Answers whose whole text is only tags, and words that must never be on screen or in the field for each.
    struct TagOnly: Sendable, CustomTestStringConvertible {
        var text: String
        var markers: [String]
        var testDescription: String { text.debugDescription }
    }

    static let tagOnlyAnswers: [TagOnly] = [
        TagOnly(text: ownersTags, markers: ["reasoning_effort"]),
        TagOnly(text: "<thinking>Let me look at the window first.</thinking>", markers: ["<thinking", "Let me look at the window"]),
        TagOnly(text: "<foo/>", markers: ["<foo"]),
        TagOnly(text: "\n  <a>1</a>\n<b/>  \n", markers: ["<a>", "<b/>"]),
    ]

    // MARK: - Stand-ins

    /// The on-device model (`Provider.apple`): answers its requests from a script, in order ("Fallback answer." after
    /// it), each request kept.
    final class ScriptedModel: AppleModelBackend, @unchecked Sendable {
        let availability = AppleModelAvailability.available
        let contextSize = 4096
        let supportedLanguages: Set<String> = ["de", "en", "es", "fr", "ja", "ko", "zh"]
        private let state = Locked<(asked: [AppleModelRequest], script: [String])>(initialState: ([], []))

        var requests: [AppleModelRequest] { state.withLock { $0.asked } }
        func script(_ answers: [String]) { state.withLock { $0.script += answers } }

        func respond(to request: AppleModelRequest) -> AsyncThrowingStream<AppleModelSnapshot, Error> {
            let answer = state.withLock { state -> String in
                state.asked.append(request)
                return state.script.isEmpty ? "Fallback answer." : state.script.removeFirst()
            }
            return AsyncThrowingStream { continuation in
                continuation.yield(AppleModelSnapshot(text: answer))
                continuation.finish()
            }
        }
    }

    enum Backend: String, CaseIterable, Sendable, CustomTestStringConvertible {
        case onDevice = "the on-device model"
        case provider = "the Claude API"
        var testDescription: String { rawValue }
    }

    /// A text field whose AI is `backend` (T1).
    final class Rig {
        let host: FakeHost
        let backend: Backend
        let model = ScriptedModel()
        let stub = "tag-only-\(UUID().uuidString.lowercased()).test"

        init(_ backend: Backend) {
            self.backend = backend
            var config = Config.default
            config.uiLanguage = "en"
            config.setOrder([Language.chinese, .english])
            config.claudeInBackground = false
            config.commandTrigger = "@"
            config.questionBackend = nil
            switch backend {
            case .onDevice: config.provider = .apple
            case .provider:
                config.provider = .anthropic
                config.anthropic = ProviderSettings(baseURL: "https://\(stub)")
            }
            let fixed = config, engine = FakeEngine()
            let converter = Converter(client: BedrockClient(session: QCStubProtocol.session()), loadConfig: { fixed },
                                      loadCredentials: { _ in throw CocoaError(.userCancelled) },
                                      loadKey: { _, _ in "sk-test-EXAMPLE" }, loadJargon: { _ in [] }, appleModel: model,
                                      hasAWSProfile: { _ in false })
            var services = SessionServices(converter: converter, loadSettings: { fixed })
            services.levelOne = { .engine(engine) }
            services.page = { _ in nil }
            host = FakeHost(services: services)
            host.focus()
            host.composer.setInputMode(.english)
        }

        /// The backend's next answers, in order.
        func script(_ answers: String...) {
            switch backend {
            case .onDevice: model.script(answers)
            case .provider: for answer in answers { QCStubProtocol.enqueue(stub, .answer(answer)) }
            }
        }

        /// The requests the backend got so far.
        var requests: Int {
            switch backend {
            case .onDevice: model.requests.count
            case .provider: QCStubProtocol.bodies(stub).count
            }
        }

        // MARK: Keys

        /// "@name" Tab: the command picked.
        func pick(_ name: String) {
            host.type("@" + name)
            host.press(FakeHost.tab)
        }

        /// "@question `text`" ⏎.
        func ask(_ text: String) {
            pick("question")
            host.type(text)
            host.press(FakeHost.enter)
        }

        /// The next round: `text` on the conversation's line, ⏎.
        func followUp(_ text: String) {
            host.type(text)
            host.press(FakeHost.enter)
        }

        /// "@improve `text`" ⏎: an AI command's conversation.
        func improve(_ text: String) {
            pick("improve")
            host.type(text)
            host.press(FakeHost.enter)
        }

        /// "@reply", the message pasted with ⌃V (attached), ⏎. False: it was never attached.
        func reply(to message: String) -> Bool {
            host.clipboard = .text(message)
            pick("reply")
            host.press(FakeHost.controlV)
            let host = self.host
            let attached = host.settle(timeout: TagOnlyAnswerAcceptanceTests.patience) {
                host.panel?.header.contains { $0.contains("Copied message") } ?? false
            }
            host.press(FakeHost.enter)
            return attached
        }

        // MARK: What it shows

        var answering: Bool {
            if case .translating = host.composer.phase { return true }
            return false
        }

        /// The panel says something went wrong (T4).
        var failureShown: Bool {
            if case .error? = host.panel?.status { return true }
            return false
        }

        /// All the panel says now.
        var panelText: String { host.panel.map(FrontContextAcceptanceTests.text(of:)) ?? "" }

        /// All every panel drawn so far said, one string each (T3).
        var panelsShown: [String] {
            host.outputs.compactMap { output in
                if case let .panel(model?) = output { return FrontContextAcceptanceTests.text(of: model) }
                return nil
            }
        }

        /// Everything put in the field.
        var inserted: [String] {
            host.outputs.compactMap { output in
                switch output {
                case let .commit(text), let .commitAfterKey(text), let .typeOut(text), let .replace(text, _): return text
                default: return nil
                }
            }
        }

        /// The work handed over until `condition` holds (false: not within `timeout`).
        @discardableResult
        func settle(_ timeout: TimeInterval = TagOnlyAnswerAcceptanceTests.patience, until condition: () -> Bool) -> Bool {
            host.settle(timeout: timeout, until: condition)
        }

        /// The work handed over for `seconds`, whatever comes.
        func wait(_ seconds: TimeInterval = TagOnlyAnswerAcceptanceTests.quiet) { host.settle(timeout: seconds) { false } }

        /// Waits for `text` to be shown as the answer, nothing asked any more, then a quiet spell.
        @discardableResult
        func shows(_ text: String) -> Bool {
            let shown = settle { !answering && panelText.contains(text) }
            wait()
            return shown
        }

        /// Waits for the failure, nothing asked any more, then a quiet spell.
        @discardableResult
        func fails() -> Bool {
            let failed = settle { !answering && failureShown }
            wait()
            return failed
        }
    }

    // MARK: - Checks

    /// T3: nothing drawn or inserted has any of `markers`.
    static func expectNeverShownOrInserted(_ rig: Rig, _ markers: [String], sourceLocation: SourceLocation = #_sourceLocation) {
        let shown = rig.panelsShown.filter { panel in markers.contains { panel.contains($0) } }
        #expect(shown.isEmpty, "the tag-only answer was shown: \(shown.prefix(3))", sourceLocation: sourceLocation)
        let inserted = rig.inserted.filter { text in markers.contains { text.contains($0) } }
        #expect(inserted.isEmpty, "the tag-only answer was inserted: \(inserted)", sourceLocation: sourceLocation)
        #expect(!markers.contains { rig.host.document.contains($0) }, "in the field: \(rig.host.document)",
                sourceLocation: sourceLocation)
    }

    // MARK: - 1. @question, round 1

    /// A tag-only first answer: asked again once (two requests), the second answer shown and inserted; the tags never.
    @Test(arguments: Backend.allCases, tagOnlyAnswers)
    func question_tagOnlyThenAnAnswer_asksAgainOnceAndShowsTheAnswer(backend: Backend, tags: TagOnly) async throws {
        try await withInterfaceLanguage("en") {
            let rig = Rig(backend)
            rig.script(tags.text, "Rust is a systems language.")
            rig.ask("what is rust")
            let shown = rig.shows("Rust is a systems language.")
            #expect(rig.requests == 2, "requests: \(rig.requests) (one ask, then once again)")
            #expect(shown, "the second answer isn't shown: \(rig.panelText)")
            Self.expectNeverShownOrInserted(rig, tags.markers)
            #expect(rig.host.composer.chatRounds.map(\.answer) == ["Rust is a systems language."],
                    "the conversation: \(rig.host.composer.chatRounds)")
            try #require(shown)
            rig.host.press(acceptanceShiftReturn)
            #expect(rig.inserted == ["Rust is a systems language."], "inserted: \(rig.inserted)")
            Self.expectNeverShownOrInserted(rig, tags.markers)
        }
    }

    /// Tag-only twice, or tag-only then empty: two requests, then the failure; nothing of the tags shown or inserted.
    @Test(arguments: Backend.allCases, ["<thinking>still thinking</thinking>", "", "  \n "])
    func question_tagOnlyTwice_failsAfterTwoRequests(backend: Backend, second: String) async throws {
        try await withInterfaceLanguage("en") {
            let rig = Rig(backend)
            rig.script(Self.ownersTags, second)
            rig.ask("what is rust")
            let failed = rig.fails()
            #expect(rig.requests == 2, "requests: \(rig.requests) (one ask, then once again, then no more)")
            #expect(failed, "no failure shown: \(rig.panelText)")
            Self.expectNeverShownOrInserted(rig, ["reasoning_effort", "<thinking", "still thinking"])
            #expect(rig.host.composer.chatRounds.allSatisfy { $0.answer.isEmpty }, "an answer: \(rig.host.composer.chatRounds)")
        }
    }

    /// The failure after two tag-only answers is the existing one: its retry (Space) asks once more, and a real answer
    /// then is shown.
    @Test func question_failureAfterTagOnlyTwice_retriesOnce() async throws {
        try await withInterfaceLanguage("en") {
            let rig = Rig(.onDevice)
            rig.script(Self.ownersTags, Self.ownersTags, "Rust is a systems language.")
            rig.ask("what is rust")
            let failed = rig.fails()
            #expect(rig.requests == 2, "requests before the retry: \(rig.requests)")
            try #require(failed, "no failure shown: \(rig.panelText)")
            rig.host.press(FakeHost.space)
            let shown = rig.shows("Rust is a systems language.")
            #expect(shown, "the retry's answer isn't shown: \(rig.panelText)")
            #expect(rig.requests == 3, "requests after the retry: \(rig.requests) (exactly one more)")
            Self.expectNeverShownOrInserted(rig, ["reasoning_effort"])
        }
    }

    /// Real text, tags among it or not: one request, the answer shown and inserted as it came.
    @Test(arguments: Backend.allCases, ["Rust is a systems language.", "Use <br> here to break the line.",
                                        "Wrap it like this:\n<p>Hello</p>", "<b>Rust</b> is a systems language."])
    func question_realText_oneRequestShownAsItCame(backend: Backend, answer: String) async throws {
        try await withInterfaceLanguage("en") {
            let rig = Rig(backend)
            rig.script(answer)
            rig.ask("what is rust")
            let shown = rig.settle { !rig.answering && rig.host.composer.chatRounds.first?.answer == answer }
            rig.wait()
            #expect(shown, "the answer isn't the conversation's: \(rig.host.composer.chatRounds)")
            #expect(rig.requests == 1, "requests: \(rig.requests)")
            #expect(!rig.failureShown, "a failure shown: \(rig.panelText)")
            rig.host.press(acceptanceShiftReturn)
            #expect(rig.inserted == [answer], "inserted: \(rig.inserted)")
        }
    }

    // MARK: - 2. @question, a follow-up round

    /// Round 2's answer tag-only: round 2 is asked again once (three requests in all), its second answer shown, round
    /// 1's kept.
    @Test(arguments: Backend.allCases)
    func questionFollowUp_tagOnlyThenAnAnswer_asksTheRoundAgainOnce(backend: Backend) async throws {
        try await withInterfaceLanguage("en") {
            let rig = Rig(backend)
            rig.script("Rust is a systems language.", Self.ownersTags, "Rust: fast and safe.")
            rig.ask("what is rust")
            try #require(rig.shows("Rust is a systems language."), "the premise: round 1 answered: \(rig.panelText)")
            try #require(rig.requests == 1, "the premise: one request for round 1: \(rig.requests)")
            rig.followUp("shorter")
            let shown = rig.shows("Rust: fast and safe.")
            #expect(rig.requests == 3, "requests: \(rig.requests) (round 1, round 2, round 2 once again)")
            #expect(shown, "round 2's second answer isn't shown: \(rig.panelText)")
            #expect(rig.host.composer.chatRounds.map(\.answer) == ["Rust is a systems language.", "Rust: fast and safe."],
                    "the conversation: \(rig.host.composer.chatRounds)")
            Self.expectNeverShownOrInserted(rig, ["reasoning_effort"])
        }
    }

    /// Round 2's answer tag-only twice: three requests, then round 2's failure; round 1's answer stays, nothing of the
    /// tags shown.
    @Test(arguments: Backend.allCases)
    func questionFollowUp_tagOnlyTwice_failsTheRoundAfterTwoRequests(backend: Backend) async throws {
        try await withInterfaceLanguage("en") {
            let rig = Rig(backend)
            rig.script("Rust is a systems language.", Self.ownersTags, "<foo/>")
            rig.ask("what is rust")
            try #require(rig.shows("Rust is a systems language."), "the premise: round 1 answered: \(rig.panelText)")
            rig.followUp("shorter")
            let failed = rig.fails()
            #expect(rig.requests == 3, "requests: \(rig.requests) (round 1, round 2, round 2 once again, no more)")
            #expect(failed, "no failure shown: \(rig.panelText)")
            #expect(rig.host.composer.chatRounds.first?.answer == "Rust is a systems language.",
                    "round 1's answer: \(rig.host.composer.chatRounds)")
            #expect(!rig.host.composer.chatRounds.dropFirst().contains { !$0.answer.isEmpty },
                    "an answer for round 2: \(rig.host.composer.chatRounds)")
            Self.expectNeverShownOrInserted(rig, ["reasoning_effort", "<foo"])
        }
    }

    // MARK: - 3. An AI command's conversation (@improve)

    /// @improve's first answer tag-only: asked again once, the second answer's version shown and inserted.
    @Test(arguments: Backend.allCases)
    func improve_tagOnlyThenVersions_asksAgainOnce(backend: Backend) async throws {
        try await withInterfaceLanguage("en") {
            let rig = Rig(backend)
            rig.script(Self.ownersTags, "I have an apple.")
            rig.improve("i has a apple")
            let shown = rig.shows("I have an apple.")
            #expect(rig.requests == 2, "requests: \(rig.requests) (one ask, then once again)")
            #expect(shown, "the second answer's version isn't shown: \(rig.panelText)")
            Self.expectNeverShownOrInserted(rig, ["reasoning_effort"])
            try #require(shown)
            rig.host.press(acceptanceShiftReturn)
            #expect(rig.inserted == ["I have an apple."], "inserted: \(rig.inserted)")
            Self.expectNeverShownOrInserted(rig, ["reasoning_effort"])
        }
    }

    /// @improve's answer tag-only twice: two requests, then round 1's failure; no version of tags offered or inserted.
    @Test(arguments: Backend.allCases)
    func improve_tagOnlyTwice_failsAfterTwoRequests(backend: Backend) async throws {
        try await withInterfaceLanguage("en") {
            let rig = Rig(backend)
            rig.script(Self.ownersTags, "<thinking>hmm</thinking>")
            rig.improve("i has a apple")
            let failed = rig.fails()
            #expect(rig.requests == 2, "requests: \(rig.requests) (one ask, then once again, no more)")
            #expect(failed, "no failure shown: \(rig.panelText)")
            #expect(!rig.host.composer.choices.contains { $0.kind != .original && !$0.text.isEmpty },
                    "versions offered: \(rig.host.composer.choices.map(\.text))")
            Self.expectNeverShownOrInserted(rig, ["reasoning_effort", "<thinking", "hmm"])
        }
    }

    /// @improve answered with real text: one request, its version shown.
    @Test(arguments: Backend.allCases)
    func improve_realText_oneRequest(backend: Backend) async throws {
        try await withInterfaceLanguage("en") {
            let rig = Rig(backend)
            rig.script("I have an apple.")
            rig.improve("i has a apple")
            #expect(rig.shows("I have an apple."), "not shown: \(rig.panelText)")
            #expect(rig.requests == 1, "requests: \(rig.requests)")
        }
    }

    // MARK: - 4. @reply

    /// @reply's answer tag-only: asked again once, the second answer's reply shown and inserted.
    @Test(arguments: Backend.allCases)
    func reply_tagOnlyThenAReply_asksAgainOnce(backend: Backend) async throws {
        try await withInterfaceLanguage("en") {
            let rig = Rig(backend)
            rig.script(Self.ownersTags, "Yes, see you at noon.")
            try #require(rig.reply(to: "Are we still on for lunch tomorrow?"), "the premise: the message attached: \(rig.panelText)")
            let shown = rig.shows("Yes, see you at noon.")
            #expect(rig.requests == 2, "requests: \(rig.requests) (one ask, then once again)")
            #expect(shown, "the second answer's reply isn't shown: \(rig.panelText)")
            Self.expectNeverShownOrInserted(rig, ["reasoning_effort"])
            try #require(shown)
            rig.host.press(FakeHost.enter)
            #expect(rig.inserted == ["Yes, see you at noon."], "inserted: \(rig.inserted)")
            Self.expectNeverShownOrInserted(rig, ["reasoning_effort"])
        }
    }

    /// @reply's answer tag-only twice: two requests, then the failure; no reply of tags offered or inserted.
    @Test(arguments: Backend.allCases)
    func reply_tagOnlyTwice_failsAfterTwoRequests(backend: Backend) async throws {
        try await withInterfaceLanguage("en") {
            let rig = Rig(backend)
            rig.script(Self.ownersTags, Self.ownersTags)
            try #require(rig.reply(to: "Are we still on for lunch tomorrow?"), "the premise: the message attached: \(rig.panelText)")
            let failed = rig.fails()
            #expect(rig.requests == 2, "requests: \(rig.requests) (one ask, then once again, no more)")
            #expect(failed, "no failure shown: \(rig.panelText)")
            Self.expectNeverShownOrInserted(rig, ["reasoning_effort"])
        }
    }

    /// @reply answered with real text: one request, the reply shown.
    @Test(arguments: Backend.allCases)
    func reply_realText_oneRequest(backend: Backend) async throws {
        try await withInterfaceLanguage("en") {
            let rig = Rig(backend)
            rig.script("Yes, see you at noon.")
            try #require(rig.reply(to: "Are we still on for lunch tomorrow?"), "the premise: the message attached: \(rig.panelText)")
            #expect(rig.shows("Yes, see you at noon."), "not shown: \(rig.panelText)")
            #expect(rig.requests == 1, "requests: \(rig.requests)")
        }
    }

    // MARK: - 5. The input method's own session (Kiro CLI)

    let folder = TestScratch.temporary("tag-only-answer-\(UUID().uuidString)")

    /// The prompts the session's agent was sent.
    static func prompts(_ rig: ContinueAfterProviderAnswerTests.Rig) -> Int {
        rig.fake.processes.flatMap(\.lines).filter { $0["method"] as? String == "session/prompt" }.count
    }

    /// The session answers tag-only: the same session is asked again once (two prompts, the provider never), its second
    /// answer shown; the tags never.
    @Test func session_tagOnlyThenAnAnswer_asksTheSessionAgainOnce() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ContinueAfterProviderAnswerTests.Rig(.kiro, folder: folder)
            defer { rig.session.stop() }
            rig.ask("summarize this")
            try #require(rig.kiro(answering: Self.ownersTags), "the premise: Kiro was asked")
            let again = rig.kiro(answering: "The thread is about lunch plans.")
            #expect(again, "the session wasn't asked again")
            let by = rig.answered("The thread is about lunch plans.", round: 1)
            #expect(by == .kiroSession, "who answered: \(String(describing: by))")
            rig.host.settle(timeout: Self.quiet) { false }
            #expect(Self.prompts(rig) == 2, "prompts to the session: \(Self.prompts(rig))")
            #expect(QHAcceptanceURLProtocol.requests(rig.stub).isEmpty, "the provider was asked: \(QHAcceptanceURLProtocol.requests(rig.stub).count)")
            let shown = rig.host.outputs.compactMap { output -> String? in
                if case let .panel(model?) = output { return FrontContextAcceptanceTests.text(of: model) }
                return nil
            }
            #expect(!shown.contains { $0.contains("reasoning_effort") }, "the tag-only answer was shown")
            #expect(!rig.host.document.contains("reasoning_effort"), "in the field: \(rig.host.document)")
        }
    }

    /// The session answers tag-only twice: two prompts, then the failure; never the provider.
    @Test func session_tagOnlyTwice_failsAfterTwoPrompts() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ContinueAfterProviderAnswerTests.Rig(.kiro, folder: folder)
            defer { rig.session.stop() }
            rig.ask("summarize this")
            try #require(rig.kiro(answering: Self.ownersTags), "the premise: Kiro was asked")
            let again = rig.kiro(answering: Self.ownersTags)
            #expect(again, "the session wasn't asked again")
            let host = rig.host
            let failed = host.settle(timeout: Self.patience) {
                if case .translating = host.composer.phase { return false }
                if case .error? = host.panel?.status { return true }
                return false
            }
            host.settle(timeout: Self.quiet) { false }
            #expect(failed, "no failure shown: \(host.panel.map(FrontContextAcceptanceTests.text(of:)) ?? "no panel")")
            #expect(Self.prompts(rig) == 2, "prompts to the session: \(Self.prompts(rig))")
            #expect(QHAcceptanceURLProtocol.requests(rig.stub).isEmpty, "the provider was asked")
            let shown = host.outputs.compactMap { output -> String? in
                if case let .panel(model?) = output { return FrontContextAcceptanceTests.text(of: model) }
                return nil
            }
            #expect(!shown.contains { $0.contains("reasoning_effort") }, "the tag-only answer was shown")
            #expect(!host.document.contains("reasoning_effort"), "in the field: \(host.document)")
        }
    }
}
