import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// The window in front goes with its chip: a word that ends the request points once typing pauses on it
/// (`Composer.Effect.frontPause`, `frontPaused`), so the chip is normally up before the action key; the key that brings
/// the window itself is held and sends once it is read, the chip shown with the request (0.7.7, revision 8: one key);
/// "I know that" + Improve is as before the feature (FrontPointerTests: "that" and its like).
struct FrontContextShownFirstTests {
    typealias Effect = Composer.Effect
    let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")
    let slack = FrontContext(app: "Slack", source: .conversation(name: "general", messages: ["Alice: lunch at 12?", "Bob: ok"]))

    // MARK: - Helpers

    /// The notice saying nothing can be read, in `c`'s interface language.
    func nothingReadable(_ c: Composer) -> Effect { .notice(FrontContext.nothingReadable(InterfaceWords(language: c.messages.language))) }

    func composer() -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.setInputMode(.english)
        c.readsFrontContext = { true }
        return c
    }

    @discardableResult
    func type(_ text: String, _ c: Composer) -> [Effect] {
        text.flatMap { c.handleKeyDown($0 == " " ? spaceKey : k(String($0))).effects }
    }

    /// "@command text", every effect on the way.
    @discardableResult
    func draft(_ c: Composer, _ command: String, _ text: String) -> [Effect] {
        var effects = c.handleKeyDown(at).effects
        effects += type(command, c)
        effects += c.handleKeyDown(tab).effects
        return effects + type(text, c)
    }

    func asks(_ effects: [Effect]) -> [Int] {
        effects.compactMap { if case let .readFrontContext(id) = $0 { id } else { nil } }
    }

    func pauses(_ effects: [Effect]) -> [Int] {
        effects.compactMap { if case let .frontPause(id) = $0 { id } else { nil } }
    }

    func started(_ effects: [Effect]) -> (Command, String)? {
        for effect in effects {
            switch effect {
            case let .startCommand(command, input, _): return (command, input)
            case let .startConversion(input, _): return (.translate, input)
            default: continue
            }
        }
        return nil
    }

    // MARK: - The typing pause

    /// "summarize this": "this" may still become "thistle"; once typing pauses on it, it points, and the chip shows
    /// before any key.
    @Test func aPauseOnTheLastWordAsksForTheWindow() throws {
        let c = composer()
        let typed = draft(c, "question", "summarize this")
        #expect(asks(typed).isEmpty && c.attachment == nil)
        let pause = try #require(pauses(typed).last)
        let effects = c.frontPaused(id: pause)
        #expect(asks(effects).count == 1 && c.attachment == .front(.reading) && effects.contains(.showPanel))
        #expect(c.frontPaused(id: pause).isEmpty)  // once
    }

    /// The next key ends the pause: a word typed on, the text back as it was or a key that leaves it so (another pause
    /// then), the draft gone.
    @Test func theNextKeyOrTheDraftsEndCancelsThePause() throws {
        let c = composer()
        let first = try #require(pauses(draft(c, "question", "summarize this")).last)
        #expect(pauses(type("t", c)).isEmpty)  // "thist": nothing to wait for
        #expect(c.frontPaused(id: first).isEmpty && c.attachment == nil)
        let second = try #require(pauses(c.handleKeyDown(backspaceKey).effects).last)
        #expect(second != first)
        #expect(c.frontPaused(id: first).isEmpty)
        _ = c.handleKeyDown(escKey)
        #expect(c.draft.isEmpty && c.frontPaused(id: second).isEmpty)
        // A key that leaves the text as it is (the caret moved) starts the pause again.
        let d = composer()
        let pause = try #require(pauses(draft(d, "question", "summarize this")).last)
        let moved = try #require(pauses(d.handleKeyDown(KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}")).effects).last)
        #expect(d.frontPaused(id: pause).isEmpty)
        #expect(asks(d.frontPaused(id: moved)).count == 1)
    }

    /// No pause where it changes nothing: a text that points already, one that won't, a command that takes no window, the
    /// switch off. One waited for on the way ("summarize this" to "summarize this?") ends unheard.
    @Test func noPauseWhereItChangesNothing() {
        for (command, text) in [("question", "summarize this?"), ("question", "please improve this sentence")] {
            let c = composer()
            let typed = draft(c, command, String(text.dropLast()))
            #expect(pauses(type(String(text.last ?? " "), c)).isEmpty, "\(text)")
            for pause in pauses(typed) { #expect(asks(c.frontPaused(id: pause)).isEmpty, "\(text)") }
        }
        #expect(pauses(draft(composer(), "note", "remember this")).isEmpty)
        let off = composer()
        off.readsFrontContext = { false }
        #expect(pauses(draft(off, "question", "summarize this")).isEmpty)
    }

    /// The window set aside while the last word is typed is back after the pause; typed on and back to the paused text,
    /// at once.
    @Test func aPauseBringsTheWindowBackFromAside() throws {
        let c = composer()
        let id = try #require(asks(draft(c, "question", "summarize this?")).first)
        _ = c.frontContextRead(slack, id: id)
        #expect(c.attachment == .front(.ready(slack)))
        let pause = try #require(pauses(c.handleKeyDown(backspaceKey).effects).last)  // "summarize this": being typed
        #expect(c.attachment == nil)
        #expect(c.frontPaused(id: pause).contains(.showPanel) && c.attachment == .front(.ready(slack)))
        type("x", c)
        #expect(c.attachment == nil)
        _ = c.handleKeyDown(backspaceKey)
        #expect(c.attachment == .front(.ready(slack)))
    }

    // MARK: - The action key that brings the window

    /// The chip shown before the key (a pause): the key sends with it, no second key needed.
    @Test func theChipShownBeforeTheKeyGoesWithIt() throws {
        let c = composer()
        let pause = try #require(pauses(draft(c, "question", "summarize this")).last)
        let id = try #require(asks(c.frontPaused(id: pause)).first)
        _ = c.frontContextRead(slack, id: id)
        let (_, input) = try #require(started(c.handleKeyDown(enterKey).effects))
        #expect(input == Prompt.withFrontContext("summarize this", slack, limit: FrontContext.limit(c.provider)))
    }

    /// Back from aside with the key: the window goes with the request at once, its chip shown with it (revision 8 A).
    @Test func theWindowBackWithTheKeyGoesWithIt() throws {
        let c = composer()
        let id = try #require(asks(draft(c, "question", "summarize this?")).first)
        _ = c.frontContextRead(slack, id: id)
        _ = c.handleKeyDown(backspaceKey)
        #expect(c.attachment == nil)
        let (_, input) = try #require(started(c.handleKeyDown(enterKey).effects))
        #expect(input == Prompt.withFrontContext("summarize this", slack, limit: FrontContext.limit(c.provider)))
        #expect(c.isLevelTwo && c.attachment == .front(.ready(slack)))
    }

    /// The key asks; another key during the read is held too: the request goes once, with the window, when it is read.
    @Test func keysDuringTheReadSendOnceItIsRead() throws {
        let c = composer()
        draft(c, "question", "summarize this")
        let id = try #require(asks(c.handleKeyDown(enterKey).effects).first)
        let second = c.handleKeyDown(enterKey).effects
        #expect(started(second) == nil && asks(second).isEmpty && !c.isLevelTwo)
        #expect(second.contains(.notice(FrontContext.reading(InterfaceWords(language: c.messages.language)))))
        let effects = c.frontContextRead(slack, id: id)
        let (_, input) = try #require(started(effects))
        #expect(input == Prompt.withFrontContext("summarize this", slack, limit: FrontContext.limit(c.provider)))
        #expect(c.attachment == .front(.ready(slack)) && c.frontContextRead(slack, id: id).isEmpty)
    }

    /// One @ ("@summarize this", ⏎ at once): the key is held (the draft stays, the window is asked for); another key
    /// during the read changes nothing; once read, Ask AI is first and the AI is asked with the window.
    @Test func oneAtsKeyAtOnceSendsOnceRead() throws {
        let c = composer()
        _ = c.handleKeyDown(at)
        type("summarize this", c)
        let held = c.handleKeyDown(enterKey).effects
        let id = try #require(asks(held).first)
        #expect(started(held) == nil && !c.isLevelTwo && c.draft == "@summarize this" && c.oneAt != nil)
        let during = c.handleKeyDown(enterKey).effects
        #expect(started(during) == nil && asks(during).isEmpty && c.draft == "@summarize this")
        let (command, input) = try #require(started(c.frontContextRead(slack, id: id)))
        #expect(command == .question && input.contains("Alice: lunch at 12?"), "\(input)")
    }

    /// One @, the key at once, nothing readable: nothing is done, the notice says why; the draft stays, Ask AI disabled.
    @Test func oneAtsKeyWithNothingReadableDoesNothing() throws {
        let c = composer()
        _ = c.handleKeyDown(at)
        type("summarize this", c)
        let id = try #require(asks(c.handleKeyDown(enterKey).effects).first)
        let effects = c.frontContextRead(nil, id: id)
        #expect(started(effects) == nil && effects.contains(nothingReadable(c)) && c.attachment == nil)
        #expect(c.oneAt != nil && c.draft == "@summarize this" && c.oneAtUnavailable(.write(.question)) == .frontUnreadable)
    }

    /// Nothing readable after the key asked: nothing of the window can go, so nothing goes (revision 8 B); the draft stays.
    @Test func nothingReadableAfterTheKeySendsNothing() throws {
        let c = composer()
        draft(c, "question", "summarize this")
        let id = try #require(asks(c.handleKeyDown(enterKey).effects).first)
        let effects = c.frontContextRead(nil, id: id)
        #expect(started(effects) == nil && c.attachment == nil && c.draft == "@question summarize this")
        #expect(effects.contains(nothingReadable(c)))
    }

    /// ... the key while "Reading…" shows too; retyped since so that it doesn't point, nothing is sent either, and the
    /// next key sends the new text, as usual (point 33).
    @Test(arguments: [true, false])
    func nothingReadableWithAKeyHeldSendsNothing(edited: Bool) throws {
        let c = composer()
        let id = try #require(asks(draft(c, "question", "summarize this?")).first)
        #expect(started(c.handleKeyDown(enterKey).effects) == nil && c.readingFrontContext)
        if edited {
            for _ in 0..<"this?".count { _ = c.handleKeyDown(backspaceKey) }
            type("the news", c)
        }
        let effects = c.frontContextRead(nil, id: id)
        #expect(effects.contains(nothingReadable(c)) && started(effects) == nil && c.attachment == nil, "\(effects)")
        let next = c.handleKeyDown(enterKey).effects
        guard edited else {
            #expect(started(next) == nil && c.draft == "@question summarize this?", "\(next)")
            return
        }
        #expect(started(next)?.1 == "summarize the news")
    }

    // MARK: - "that" and its like

    /// "I know that" + Improve is as before the feature: never asked, at the action key nor after a pause.
    @Test func iKnowThatIsAsBefore() throws {
        let c = composer()
        let typed = draft(c, "improve", "I know that")
        #expect(asks(typed).isEmpty && pauses(typed).isEmpty)
        let effects = c.handleKeyDown(enterKey).effects
        #expect(asks(effects).isEmpty)
        #expect(started(effects)?.1 == "I know that")
    }

    // MARK: - The session

    /// The session waits for the pause (here shorter: `SessionServices.frontPause`), never blocking a key: the shell is
    /// asked then, the chip shows, and the action key sends with it at once.
    @Test func theSessionAsksOnceTypingPauses() throws {
        let asked = Locked(initialState: 0)
        var services = SessionServices(loadSettings: { Config.default })
        let read = slack
        services.frontContext = { _ in
            asked.withLock { $0 += 1 }
            return { read }
        }
        services.frontPause = 0.05
        let host = FakeHost(services: services)
        host.focus()
        host.composer.setInputMode(.english)
        host.type("@question")
        _ = host.press(tab)
        host.type("summarize this")
        #expect(asked.withLock { $0 } == 0 && host.composer.attachment == nil)
        #expect(host.settle { host.composer.attachment == .front(.ready(read)) })
        #expect(asked.withLock { $0 } == 1)
        _ = host.press(enterKey)
        #expect(host.composer.isLevelTwo)
    }

    /// The action key at once, no pause: the shell asked, and once it answers the chip shows and the request goes, no
    /// second key (revision 8 A).
    @Test func theSessionsActionKeyAtOnceSendsOnceRead() throws {
        let asked = Locked(initialState: 0)
        var services = SessionServices(loadSettings: { Config.default })
        let read = slack
        services.frontContext = { _ in
            asked.withLock { $0 += 1 }
            return { read }
        }
        services.frontPause = 60  // never within the test
        let host = FakeHost(services: services)
        host.focus()
        host.composer.setInputMode(.english)
        host.type("@question")
        _ = host.press(tab)
        host.type("summarize this")
        _ = host.press(enterKey)
        #expect(asked.withLock { $0 } == 1)
        #expect(host.settle { host.composer.isLevelTwo })
        #expect(host.composer.attachment == .front(.ready(read)))
        #expect(host.panel?.header.contains("Slack: conversation, 2 messages") == true, "\(host.panel?.header ?? [])")
    }

    /// The shell reads nothing: the key held sends nothing; the panel's line says why and how to give it a screenshot.
    @Test func theSessionsKeyWithNothingReadableSendsNothing() throws {
        var services = SessionServices(loadSettings: { Config.default })
        services.frontContext = { _ in { nil } }
        services.frontPause = 60
        let host = FakeHost(services: services)
        host.focus()
        host.composer.setInputMode(.english)
        host.type("@question")
        _ = host.press(tab)
        host.type("summarize this")
        _ = host.press(enterKey)
        #expect(host.settle { host.composer.frontBlocked })
        #expect(!host.composer.isLevelTwo && host.composer.draft == "@question summarize this")
        let line = ["en", "zh-Hans"].map { FrontContext.nothingReadable(InterfaceWords(language: $0)) }
        #expect(line.contains(host.panel?.statusText ?? ""), "\(String(describing: host.panel?.status))")
    }

    // MARK: - ⌘R

    /// A saved question asked again (⌘R) never reads the window (revision 5): it was asked about another one.
    @Test func reaskingASavedQuestionNeverReadsTheWindow() throws {
        let c = composer()
        let entry = QuestionHistory.Entry(question: "what does this mean", answer: "It means hello.", date: Date(timeIntervalSince1970: 1))
        c.questionHistory = QuestionHistory(entries: [entry])
        _ = c.handleKeyDown(at)
        type("q", c)
        _ = c.handleKeyDown(tab)
        _ = c.handleKeyDown(k("1"))
        #expect(c.showsSavedAnswer)
        let effects = c.handleKeyDown(k("r", mods: .command)).effects
        #expect(asks(effects).isEmpty && c.attachment == nil)
        #expect(effects.contains { if case .reask(.question, "what does this mean", _) = $0 { true } else { false } }, "\(effects)")
    }
}
