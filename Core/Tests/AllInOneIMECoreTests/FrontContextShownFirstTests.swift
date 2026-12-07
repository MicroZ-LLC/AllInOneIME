import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// Nothing of the window in front is sent before its chip was shown (0.7.7, revision 3): a word that ends the request
/// points once typing pauses on it (`Composer.Effect.frontPause`, `frontPaused`), and the action key that brings the window
/// itself only shows it; "I know that" + Improve is as before the feature (FrontPointerTests: "that" and its like).
@Suite(FrontContextSwitchedOn())
struct FrontContextShownFirstTests {
    typealias Effect = Composer.Effect
    let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")
    let slack = FrontContext(app: "Slack", source: .conversation(name: "general", messages: ["Alice: lunch at 12?", "Bob: ok"]))

    // MARK: - Helpers

    /// The notice saying the next key sends the window, in `c`'s interface language.
    func sendAgain(_ c: Composer) -> Effect { .notice(FrontContext.sendAgain(InterfaceWords(language: c.messages.language))) }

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

    /// Back from aside with the key: shown, the notice at once, nothing sent; the next key sends.
    @Test func theWindowBackWithTheKeyIsShownNotSent() throws {
        let c = composer()
        let id = try #require(asks(draft(c, "question", "summarize this?")).first)
        _ = c.frontContextRead(slack, id: id)
        _ = c.handleKeyDown(backspaceKey)
        #expect(c.attachment == nil)
        let held = c.handleKeyDown(enterKey).effects
        #expect(started(held) == nil && !c.isLevelTwo && c.attachment == .front(.ready(slack)))
        #expect(held.contains(sendAgain(c)))
        #expect(started(c.handleKeyDown(enterKey).effects)?.0 == .question)
    }

    /// The key asks; during the read, another key sends nothing (revision 5): the window goes only once its chip named
    /// what was read, and the key after that sends.
    @Test func aSecondKeyDuringTheReadSendsNothing() throws {
        let c = composer()
        draft(c, "question", "summarize this")
        let id = try #require(asks(c.handleKeyDown(enterKey).effects).first)
        #expect(c.startsWhenFrontRead)
        let second = c.handleKeyDown(enterKey).effects
        #expect(started(second) == nil && asks(second).isEmpty && !c.isLevelTwo)
        #expect(second.contains(.notice(FrontContext.reading(InterfaceWords(language: c.messages.language)))))
        let effects = c.frontContextRead(slack, id: id)
        #expect(started(effects) == nil && effects.contains(sendAgain(c)) && c.attachment == .front(.ready(slack)))
        let (_, input) = try #require(started(c.handleKeyDown(enterKey).effects))
        #expect(input == Prompt.withFrontContext("summarize this", slack, limit: FrontContext.limit(c.provider)))
    }

    /// One @ ("@summarize this", ⏎ at once): the key picks no row (revision 5): the draft stays, the window is asked for;
    /// another key during the read does nothing; once read, Ask AI is first, and ⏎ asks the AI with the window.
    @Test func oneAtsKeyAtOnceShowsTheWindowFirst() throws {
        let c = composer()
        _ = c.handleKeyDown(at)
        type("summarize this", c)
        let held = c.handleKeyDown(enterKey).effects
        let id = try #require(asks(held).first)
        #expect(started(held) == nil && !c.isLevelTwo && c.draft == "@summarize this" && c.oneAt != nil)
        let during = c.handleKeyDown(enterKey).effects
        #expect(started(during) == nil && asks(during).isEmpty && c.draft == "@summarize this")
        #expect(started(c.frontContextRead(slack, id: id)) == nil && c.attachment == .front(.ready(slack)))
        #expect(c.oneAtRows.first == .write(.question))
        let (command, input) = try #require(started(c.handleKeyDown(enterKey).effects))
        #expect(command == .question && input.contains("Alice: lunch at 12?"), "\(input)")
    }

    /// One @, the key at once, nothing readable: the row the key was pressed on is done then, as without the window.
    @Test func oneAtsKeyWithNothingReadableDoesTheRow() throws {
        let c = composer()
        _ = c.handleKeyDown(at)
        type("summarize this", c)
        let row = try #require(c.oneAtRows.first)
        let id = try #require(asks(c.handleKeyDown(enterKey).effects).first)
        let effects = c.frontContextRead(nil, id: id)
        #expect(c.attachment == nil && c.oneAt == nil)
        guard case let .write(command) = row else {
            Issue.record("the first row: \(row)")
            return
        }
        #expect(started(effects)?.0 == command && c.draftCommand == command, "\(row): \(effects)")
    }

    /// Nothing readable after the key asked: nothing of the window can go, so the request goes now, as the key meant.
    @Test func nothingReadableAfterTheKeySendsAtOnce() throws {
        let c = composer()
        draft(c, "question", "summarize this")
        let id = try #require(asks(c.handleKeyDown(enterKey).effects).first)
        let effects = c.frontContextRead(nil, id: id)
        let (_, input) = try #require(started(effects))
        #expect(input == "summarize this" && c.attachment == nil)
        #expect(effects.contains(.notice(FrontContext.nothingReadable(InterfaceWords(language: c.messages.language)))))
    }

    /// ... the key while "Reading…" shows too, but only on the text it was pressed on (the fourth review's F1): retyped
    /// since, nothing readable, nothing is sent without a key, only the notice shows; the next key sends the new text.
    @Test(arguments: [true, false])
    func nothingReadableSendsOnlyTheTextTheKeyWasPressedOn(edited: Bool) throws {
        let c = composer()
        let id = try #require(asks(draft(c, "question", "summarize this?")).first)
        #expect(started(c.handleKeyDown(enterKey).effects) == nil && c.readingFrontContext)
        if edited {
            for _ in 0..<"this?".count { _ = c.handleKeyDown(backspaceKey) }
            type("the news", c)
        }
        let effects = c.frontContextRead(nil, id: id)
        #expect(effects.contains(.notice(FrontContext.nothingReadable(InterfaceWords(language: c.messages.language)))))
        guard edited else {
            #expect(started(effects)?.1 == "summarize this?", "\(effects)")
            return
        }
        #expect(started(effects) == nil && c.draft == "@question summarize the news" && c.attachment == nil, "\(effects)")
        #expect(started(c.handleKeyDown(enterKey).effects)?.1 == "summarize the news")
    }

    /// The notice is said once a draft.
    @Test func theNoticeIsSaidOnce() throws {
        let c = composer()
        draft(c, "question", "summarize this")
        let id = try #require(asks(c.handleKeyDown(enterKey).effects).first)
        #expect(c.frontContextRead(slack, id: id).filter { $0 == sendAgain(c) }.count == 1)
        for _ in 0..<4 { _ = c.handleKeyDown(backspaceKey) }
        type("these", c)  // "these" may still be being typed: aside
        #expect(c.attachment == nil)
        let again = c.handleKeyDown(enterKey).effects  // back with the key
        #expect(started(again) == nil && c.attachment == .front(.ready(slack)) && !again.contains(sendAgain(c)))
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

    /// The action key at once, no pause: the shell asked, the chip shown, nothing sent; the next key sends.
    @Test func theSessionsActionKeyAtOnceShowsTheWindowFirst() throws {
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
        #expect(asked.withLock { $0 } == 1 && !host.composer.isLevelTwo)
        #expect(host.settle { host.composer.attachment == .front(.ready(read)) })
        #expect(!host.composer.isLevelTwo)
        #expect(host.panel?.header.contains("Slack: conversation, 2 messages") == true, "\(host.panel?.header ?? [])")
        _ = host.press(enterKey)
        #expect(host.composer.isLevelTwo)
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
