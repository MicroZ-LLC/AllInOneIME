import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// Ask AI's two rows after the review of the merged build (B1, S1, S2, N3): a key acts on the rows as the panel last
/// showed them, whatever changed since, and a late answer from the session redraws the panel at once (R10.6 as
/// clarified); no hand-off of a conversation asked with the window carries any of it (R10.11); a pause, a read or a key
/// held for it, dropped as the field is left, stays dropped (R10.8); the row never names a read older than its bound: past
/// it the row says "Reading…" though nothing is read until the text is edited (after a pause) or a key picks the row,
/// which reads again first; a kept draft whose read was dropped is read again on its return.
/// A read, or the row it names, is waited for up to `FakeHost.settle`'s 10 s: the session's work runs on dispatch's
/// threads, which a loaded test run (the Mac mini's two runners at once) kept from it past the 2 s these once allowed.
extension FrontContextAskRowsTests {
    static let window = FrontContext(app: "Slack", source: .conversation(name: "general", messages: ["Alice: lunch at 12?", "Bob: ok"]))
    /// Words of `window` that no question or answer below has.
    static let windowWords = ["Alice", "lunch at 12", "Bob: ok", "general"]
    static let secondRow = "Ask AI · with what's in front"

    /// A session in an English interface whose shell reads `read` for the window (each read counted in `reads`), its typing
    /// pause short.
    func host(reads: Locked<Int>, read: @escaping @Sendable (Int) -> FrontContext?) -> FakeHost {
        var config = Config.default
        config.uiLanguage = "en"
        var services = SessionServices(loadSettings: { config })
        services.frontContext = { _ in { @Sendable in read(reads.withLock { $0 += 1; return $0 }) } }
        services.frontPause = 0.1
        let host = FakeHost(services: services)
        host.focus()
        host.composer.setInputMode(.english)
        return host
    }

    /// The panel's row with what's in front, as the host shows it now.
    func secondRow(_ host: FakeHost) -> PanelModel.Row? {
        host.panel?.rows.first { $0.text == Self.secondRow }
    }

    // MARK: - B1, R10.6: the rows as last shown

    /// The panel showed no second row (the field not told yet); the session's answer comes and nothing is shown yet: ⏎
    /// and a click act on the rows shown (Ask AI: the typed words only, nothing read), though the rows now would lead with
    /// the second row. Once that panel is shown, the key acts on it.
    @Test(arguments: ["", "question"])
    func b1_aKeyActsOnTheRowsAsLastShownWhateverChangedSince(command: String) throws {
        func answeredLate() -> Composer {
            var reads = false
            let c = composer()
            c.readsFrontContext = { reads }
            if command.isEmpty {
                _ = c.handleKeyDown(at)
                type("what does this page say", c)
            } else {
                _ = question("what does this page say", c)
            }
            #expect(!c.offersAhead)
            c.panelShown(true)  // as a session tells the panel: no second row on it
            reads = true
            _ = c.aheadGateChanged()  // the answer; the panel it redraws not told yet
            let now = command.isEmpty ? c.oneAtRows.first : c.questionAskRows.first
            #expect(now == withFront, "the rows now: \(c.oneAtRows) \(c.questionAskRows)")
            return c
        }
        let key = answeredLate(), effects = key.handleKeyDown(enterKey).effects
        #expect(asks(effects).isEmpty, "read for a key on a panel without the row: \(effects)")
        let (sent, input) = try #require(started(effects), "\(effects)")
        #expect(sent == .question && input == "what does this page say" && key.attachment == nil, "\(input)")
        // A click on the first row shown: one @'s Ask AI; `@question`'s panel showed no row there.
        let click = answeredLate(), clicked = click.choose(index: 0)
        #expect(asks(clicked).isEmpty && click.attachment == nil, "\(clicked)")
        #expect(command.isEmpty ? started(clicked)?.1 == "what does this page say" : started(clicked) == nil, "\(clicked)")

        let shown = composer()
        _ = shown.handleKeyDown(at)
        type("what does this page say", shown)
        shown.panelShown(true)
        #expect(shown.oneAtRows.first == withFront)
        let picked = shown.handleKeyDown(enterKey).effects
        #expect(asks(picked).count == 1 && started(picked) == nil, "the second row shown, picked: \(picked)")
    }

    /// Through the session: the field's "no password field" answer comes after the request was typed (the second row
    /// not offered till then); the panel is shown with the second row at once, no key after it, and read after a pause.
    @Test func b1_aLateAnswerRedrawsThePanelAtOnce() {
        let reads = Locked(initialState: 0)
        let host = host(reads: reads) { _ in Self.window }
        host.fieldReadsWait = true
        var pending = host.context
        (pending.passwordFieldUnknown, pending.passwordFieldFollows) = (true, true)
        for character in "@what does this page say" {
            let key = character == "@" ? FakeHost.at : character == " " ? FakeHost.space : KeyEvent(keyCode: 0, characters: String(character))
            host.press(key, with: pending)
        }
        _ = host.settle(timeout: 0.3) { false }
        #expect(secondRow(host) == nil && reads.withLock { $0 } == 0, "\(host.panel?.rows.map(\.text) ?? [])")
        host.answerFieldReads()
        #expect(host.panel?.rows.first?.text == Self.secondRow && host.panel?.highlighted == 0,
                "not redrawn at the answer: \(host.panel?.rows.map(\.text) ?? [])")
        // The pause and the read run on dispatch's threads: on GitHub's Linux runner, with the core's tests in parallel,
        // they took longer than `settle`'s 10 s. Only a failure waits out the minute.
        #expect(host.settle(timeout: 60) { secondRow(host)?.comment == "Slack: conversation, 2 messages" },
                "not read after the answer: \(secondRow(host)?.comment ?? "no row")")
        #expect(reads.withLock { $0 } == 1)
    }

    // MARK: - S1, R10.11 (revised 2026-12-15): a hand-off carries the first-sent window text once, as a Context block

    /// The follow-up `effects` asked (`Effect.startRefine`): its id.
    func refineID(_ effects: [Effect]) -> Int? {
        for case let .startRefine(_, id) in effects { return id }
        return nil
    }

    /// What `effects` hand over: the clipboard's text, a web address's, an agent's first message.
    func handed(_ effects: [Effect]) -> String {
        effects.compactMap { effect -> String? in
            switch effect {
            case let .copy(text): return text
            case let .openLink(url):
                return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "q" }?.value ?? url.absoluteString
            case let .continueInClaudeCode(prompt), let .continueInAgent(_, prompt): return prompt
            default: return nil
            }
        }.joined(separator: "\n")
    }

    /// "@summarize this page" asked with the window (the second row, first), answered, a second question answered, then
    /// ⌘⏎; `choices` where it can go on.
    func askedWithTheWindow(_ choices: [ChatHandoff.Destination], session: SessionAgent? = nil) throws -> Composer {
        let c = composer()
        c.handoffChoices = choices
        c.remembersQuestions = true
        if let session { (c.questionSession, c.questionSessionAgent) = (true, session) }
        _ = c.handleKeyDown(at)
        _ = c.frontContextRead(Self.window, id: try pause(after: type("summarize this page", c), c))
        let sent = try #require(startedWithID(c.handleKeyDown(enterKey).effects))
        try #require(sent.input == withContext("summarize this page", Self.window, c), "the premise: \(sent.input)")
        let first = c.receive(ConversionResult(versions: [CandidateLine("A plan for noon.")]), isFinal: true, id: sent.id)
        try #require(c.isQuestionChat)
        type("and then", c)
        let next = try #require(refineID(c.handleKeyDown(enterKey).effects))
        let second = c.receive(ConversionResult(versions: [CandidateLine("Then a walk.")]), isFinal: true, id: next)
        // Saved history: a conversation asked with the window isn't kept.
        #expect(!(first + second).contains { if case .rememberQuestion = $0 { true } else { false } }, "kept: \(first + second)")
        _ = c.handleKeyDown(KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .command))
        try #require(c.showsHandoff)
        return c
    }

    /// What a hand-off may carry of the window (owner 2026-12-15): the text sent the first time, once, as a block
    /// "**Context (Slack: conversation):**" with its lines quoted; no tag, no more of the window.
    func expectContextOnce(_ text: String, _ c: Composer) {
        let sent = Self.window.text(limit: FrontContext.limit(c.provider))
        #expect(text.contains("**Context (Slack: conversation):**"), "\(text)")
        #expect(text.components(separatedBy: "Bob: ok").count - 1 == 1, "the window's text isn't there exactly once: \(text)")
        #expect(sent.split(separator: "\n").allSatisfy { text.contains($0) }, "not the text first sent: \(text)")
        #expect(!text.contains("front_window"), "\(text)")
    }

    /// Every target: copying, the web chats, the coding agents in Terminal: the questions as shown and the answers, and
    /// the window's text first sent, once, as the Context block.
    @Test(arguments: [ChatHandoff.Destination.copy, .claudeWeb, .chatgpt, .gemini, .claudeCode, .geminiCLI, .kiroCLI])
    func s1_aHandOffCarriesTheQuestionsAsShownAndTheFirstSentWindowOnce(destination: ChatHandoff.Destination) throws {
        let c = try askedWithTheWindow([destination])
        let text = handed(c.handOff(digit: 1))
        #expect(text.contains("summarize this page") && text.contains("and then"), "\(text)")
        #expect(text.contains("A plan for noon.") && text.contains("Then a walk."), "\(text)")
        expectContextOnce(text, c)
    }

    /// The input method's own session holds the window in its history: not offered for such a conversation; its agent
    /// started afresh with the conversation as shown takes its place where it has one (Claude Code), none else (Codex).
    /// A conversation asked without the window keeps it.
    @Test func s1_theSessionsOwnIsNotOfferedForAConversationWithTheWindow() throws {
        let choices = ChatHandoff.withSession([.claudeCode, .claudeWeb, .copy])
        let claude = try askedWithTheWindow(choices, session: .claude)
        #expect(claude.handoffShown == [.claudeCode, .claudeWeb, .copy], "\(claude.handoffShown)")
        #expect(claude.handOff(to: .claudeSession).isEmpty)
        let text = handed(claude.handOff(digit: 1))
        #expect(text.contains("A plan for noon."), "\(text)")
        expectContextOnce(text, claude)
        let codex = try askedWithTheWindow(choices, session: .codex)
        #expect(codex.handoffShown == [.claudeWeb, .copy], "\(codex.handoffShown)")

        let plain = composer()
        plain.handoffChoices = choices
        (plain.questionSession, plain.questionSessionAgent) = (true, .claude)
        _ = plain.handleKeyDown(at)
        type("summarize briefly", plain)
        let sent = try #require(startedWithID(plain.handleKeyDown(enterKey).effects))
        _ = plain.receive(ConversionResult(versions: [CandidateLine("Short.")]), isFinal: true, id: sent.id)
        _ = plain.handleKeyDown(KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .command))
        #expect(plain.handoffShown == choices && plain.handOff(digit: 1).contains { if case .continueClaudeSession = $0 { true } else { false } })
    }

    // MARK: - S2, R10.8: a draft kept for its field

    /// ⏎ on the second row while it is read (held for the read), then the field loses the focus, the draft kept for it;
    /// back in it, told no password field, the read answers: nothing is sent (the key was dropped with the focus).
    @Test func s2_aKeyHeldForTheReadGoesWithTheFocusThoughTheDraftIsKept() {
        let reads = Locked(initialState: 0)
        let first = DispatchSemaphore(value: 0)
        defer { first.signal() }
        let host = host(reads: reads) { read in
            if read == 1 { first.wait() }
            return Self.window
        }
        host.type("@summarize this page")
        #expect(host.settle { reads.withLock { $0 } == 1 }, "not read")
        #expect(host.composer.oneAtRows.first == withFront && secondRow(host)?.comment == "Reading…")
        host.press(FakeHost.enter)  // held for the read
        host.send(.blur)
        #expect(host.session.keepsDraft)
        host.focus()
        #expect(!host.session.keepsDraft && host.composer.draft == "@summarize this page")
        host.send(.passwordField(false, focus: host.session.fieldSession))
        first.signal()
        _ = host.settle(timeout: 1) { host.composer.attachment != nil || host.composer.isLevelTwo }
        #expect(host.composer.attachment == nil && !host.composer.isLevelTwo, "sent after the focus came back")
    }

    // MARK: - N3: never a stale name; "Reading…" past the bound, a kept draft read again

    /// A read named in the row, then older than its bound (`aheadFor`): by the clock, or told by the session, the row says
    /// "Reading…", and a pick reads again first and sends the new read.
    @Test func n3_aReadOlderThanItsBoundIsNamedNoMore() throws {
        let c = composer()
        let clock = clocked(c)
        _ = c.handleKeyDown(at)
        let id = try pause(after: type("summarize briefly", c), c)
        _ = c.frontContextRead(slack, id: id)
        #expect(row(Self.secondRow, in: panel(c))?.comment == "Slack: conversation, 2 messages")
        clock.now += Composer.aheadFor + 0.5
        #expect(row(Self.secondRow, in: panel(c))?.comment == "Reading…", "\(panel(c).rows)")

        let told = composer()
        _ = told.handleKeyDown(at)
        let read = try pause(after: type("summarize briefly", told), told)
        _ = told.frontContextRead(slack, id: read)
        #expect(told.frontPaused(id: read) == [.showPanel], "the end of the read's bound redraws nothing")
        #expect(row(Self.secondRow, in: panel(told))?.comment == "Reading…", "\(panel(told).rows)")
        try highlight(withFront, told)
        let picked = told.handleKeyDown(enterKey).effects
        let again = try #require(asks(picked).first, "not read again: \(picked)")
        #expect(started(picked) == nil)
        let (_, input) = try #require(started(told.frontContextRead(later, id: again)))
        #expect(input == withContext("summarize briefly", later, told), "\(input)")
    }

    /// The field left while its draft's read was under way (the draft kept, the read dropped): back in the field, the
    /// window is read again, so the row's "Reading…" is so.
    @Test func n3_aKeptDraftWhoseReadWasDroppedIsReadAgainOnReturn() {
        let reads = Locked(initialState: 0)
        let first = DispatchSemaphore(value: 0)
        defer { first.signal() }
        let host = host(reads: reads) { read in
            if read == 1 { first.wait() }
            return Self.window
        }
        host.type("@summarize briefly")
        #expect(host.settle { reads.withLock { $0 } == 1 }, "not read")
        host.send(.blur)
        first.signal()  // answers while the field is left: dropped
        _ = host.settle(timeout: 0.3) { false }
        host.focus()
        host.send(.passwordField(false, focus: host.session.fieldSession))
        #expect(secondRow(host)?.comment == "Reading…")
        #expect(host.settle { secondRow(host)?.comment == "Slack: conversation, 2 messages" },
                "not read again: read \(reads.withLock { $0 }) times; \(secondRow(host)?.comment ?? "no row")")
        #expect(reads.withLock { $0 } == 2)
    }
}
