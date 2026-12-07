import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// One @'s keys while the window in front is read (0.7.7, revision 8): ⏎, Tab and the action key while "Reading…" shows
/// are held, unless ↑↓ moved the highlight; once read, Ask AI is first and the held key asks the AI with it, no second key.
/// Nothing readable (or not in time): the held key is dropped, and Ask AI, first, is disabled while the text points at the
/// window; the other rows work as before.
struct FrontContextOneAtTests {
    typealias Effect = Composer.Effect
    let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")
    let slack = FrontContext(app: "Slack", source: .conversation(name: "general", messages: ["Alice: lunch at 12?", "Bob: ok"]))

    // MARK: - Helpers

    func composer(_ engine: FakeEngine = FakeEngine(), mode: Language = .english) -> Composer {
        let c = Composer(engine: engine, actionKey: .enter)
        c.setInputMode(mode)
        c.readsFrontContext = { true }
        return c
    }

    @discardableResult
    func type(_ text: String, _ c: Composer) -> [Effect] {
        text.flatMap { c.handleKeyDown($0 == " " ? spaceKey : k(String($0))).effects }
    }

    func asks(_ effects: [Effect]) -> [Int] {
        effects.compactMap { if case let .readFrontContext(id) = $0 { id } else { nil } }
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

    /// "@summarize this" and the pause after it: the window being read. Its read's id.
    func readingAfterAPause(_ c: Composer) throws -> Int {
        _ = c.handleKeyDown(at)
        let pause = try #require(type("summarize this", c).compactMap { if case let .frontPause(id) = $0 { id } else { nil } }.last)
        let id = try #require(asks(c.frontPaused(id: pause)).first)
        #expect(c.readingFrontContext)
        return id
    }

    func nothingReadable(_ c: Composer) -> Effect { .notice(FrontContext.nothingReadable(InterfaceWords(language: c.messages.language))) }

    // MARK: - While "Reading…" shows

    /// ⏎ or Tab while the window is read: held, no row picked yet, nothing starts, the rows stay; once read, Ask AI is
    /// first and the held key asks the AI with the window (point 28: one request, no second key).
    @Test(arguments: [true, false])
    func aKeyWhileReadingAsksTheAIOnceRead(enter: Bool) throws {
        let c = composer()
        let id = try readingAfterAPause(c)
        let rows = c.oneAtRows
        #expect(rows.first != OneAt.Action.write(.question), "the premise: Ask AI isn't first yet: \(rows)")
        let key = enter ? enterKey : tab
        let during = c.handleKeyDown(key).effects
        #expect(started(during) == nil && c.draft == "@summarize this" && c.oneAt != nil && c.oneAtRows == rows)
        #expect(during.contains(.notice(FrontContext.reading(InterfaceWords(language: c.messages.language)))))
        let (command, input) = try #require(started(c.frontContextRead(slack, id: id)))
        #expect(command == .question && input == Prompt.withFrontContext("summarize this", slack, limit: FrontContext.limit(c.provider)))
    }

    /// The same with pinyin: "总结这个" points at once, ⏎ while it is read is held, and sends once it is.
    @Test func pinyinThenAKeyWhileReadingSendsOnceRead() throws {
        let engine = FakeEngine()
        engine.dictionary["zongjiezhege"] = ["总结这个"]
        let c = composer(engine, mode: .chinese)
        _ = c.handleKeyDown(at)
        type("zongjiezhege", c)
        let id = try #require(asks(c.handleKeyDown(spaceKey).effects).first)
        #expect(c.draft == "@总结这个" && c.oneAtRows.first != OneAt.Action.write(.question))
        #expect(started(c.handleKeyDown(enterKey).effects) == nil && c.oneAt != nil)
        let (command, input) = try #require(started(c.frontContextRead(slack, id: id)))
        #expect(command == .question && input.contains("Alice: lunch at 12?"), "\(input)")
    }

    /// The key that makes the text point ("summarize this", no pause) asks for the window and is held: it sends once the
    /// window is read (point 29).
    @Test func theKeyThatMakesItPointSendsOnceRead() throws {
        let c = composer()
        _ = c.handleKeyDown(at)
        type("summarize this", c)
        let held = c.handleKeyDown(enterKey).effects
        let id = try #require(asks(held).first)
        #expect(started(held) == nil && c.oneAt != nil)
        let (command, input) = try #require(started(c.frontContextRead(slack, id: id)))
        #expect(command == .question && input.contains("Alice: lunch at 12?"), "\(input)")
    }

    /// The owner's "@ 总结下这个": the bare 下 as 一下, it points at once, and the AI is asked with the window, not with the
    /// five characters alone.
    @Test func theBareXiaByPinyinTakesTheWindow() throws {
        let engine = FakeEngine()
        engine.dictionary["zongjiexiazhege"] = ["总结下这个"]
        let c = composer(engine, mode: .chinese)
        _ = c.handleKeyDown(at)
        type("zongjiexiazhege", c)
        let id = try #require(asks(c.handleKeyDown(spaceKey).effects).first)
        #expect(c.draft == "@总结下这个" && c.readingFrontContext)
        _ = c.frontContextRead(slack, id: id)
        #expect(c.oneAtRows.first == OneAt.Action.write(.question))
        let (command, input) = try #require(started(c.handleKeyDown(enterKey).effects))
        #expect(command == .question && input.contains("Alice: lunch at 12?"), "\(input)")
    }

    /// Nothing readable after a key held so (Tab too): nothing is done, the notice says why (point 32); Ask AI, first now,
    /// is disabled, the draft stays.
    @Test func nothingReadableDropsTheHeldKey() throws {
        let c = composer()
        let id = try readingAfterAPause(c)
        _ = c.handleKeyDown(tab)
        let effects = c.frontContextRead(nil, id: id)
        #expect(started(effects) == nil && effects.contains(nothingReadable(c)) && c.draft == "@summarize this", "\(effects)")
        #expect(c.oneAtRows.first == OneAt.Action.write(.question) && c.oneAtUnavailable(.write(.question)) == .frontUnreadable)
    }

    /// ... on any text: retyped since ("@3*7") and nothing readable, nothing is done either (no "21" goes in), only the
    /// notice says why; the draft and its rows stay, the sum's row first (the text doesn't point).
    @Test(arguments: [true, false])
    func nothingReadableAfterTheTextChangedDoesNothing(enter: Bool) throws {
        let c = composer()
        let id = try readingAfterAPause(c)
        #expect(started(c.handleKeyDown(enter ? enterKey : tab).effects) == nil)
        for _ in 0..<"summarize this".count { _ = c.handleKeyDown(backspaceKey) }
        type("3*7", c)
        #expect(c.draft == "@3*7" && c.oneAtRows.first == OneAt.Action.value("21"), "the premise: \(c.oneAtRows)")
        let effects = c.frontContextRead(nil, id: id)
        #expect(started(effects) == nil && c.draft == "@3*7" && c.oneAt != nil, "\(effects)")
        #expect(!effects.contains(.commit("21")) && c.attachment == nil, "\(effects)")
        #expect(effects.contains(.notice(FrontContext.nothingReadable(InterfaceWords(language: c.messages.language)))))
    }

    /// ... nor once the highlight was moved with ↓ after the key: that row wasn't the key's.
    @Test func nothingReadableAfterTheHighlightMovedDoesNothing() throws {
        let c = composer()
        let id = try readingAfterAPause(c)
        _ = c.handleKeyDown(enterKey)
        _ = c.handleKeyDown(downKey)
        let highlighted = c.oneAtRows[c.oneAtHighlighted]
        let effects = c.frontContextRead(nil, id: id)
        #expect(started(effects) == nil && c.draft == "@summarize this" && c.oneAtRows[c.oneAtHighlighted] == highlighted, "\(effects)")
    }

    /// The same text with nothing readable: ⏎ held while "Reading…" showed does nothing, nor ⏎ again on Ask AI, disabled
    /// (point 31); the draft stays.
    @Test func nothingReadableOnTheSameTextDoesNothing() throws {
        let c = composer()
        let id = try readingAfterAPause(c)
        _ = c.handleKeyDown(enterKey)
        #expect(started(c.frontContextRead(nil, id: id)) == nil)
        let again = c.handleKeyDown(enterKey).effects
        #expect(started(again) == nil && again.contains(nothingReadable(c)) && c.draft == "@summarize this" && c.oneAt != nil)
    }

    /// A row moved to with ↓ is done as chosen while the window is read: Translate on the typed words at once.
    @Test func aRowMovedToRunsWhileReading() throws {
        let c = composer()
        _ = try readingAfterAPause(c)
        let rows = c.oneAtRows
        let translate = try #require(rows.firstIndex(of: OneAt.Action.write(.translate)), "\(rows)")
        for _ in 0..<(translate == 0 ? rows.count : translate) { _ = c.handleKeyDown(downKey) }
        #expect(c.oneAtRows[c.oneAtHighlighted] == OneAt.Action.write(.translate))
        let effects = c.handleKeyDown(enterKey).effects
        #expect(started(effects).map { $0.0 == .translate && $0.1 == "summarize this" } == true, "\(effects)")
    }

    // MARK: - Nothing readable

    /// Nothing readable (the session's answer to a read past the timeout too): Ask AI first, dimmed with why, the panel's
    /// line says so; ⏎, a click or its number on it send nothing. The rows that never take the window are as before:
    /// ↓ to Translate translates the typed words (revision 8 B).
    @Test func nothingReadableDisablesAskAIOnlyAndThePanelSaysSo() throws {
        let c = composer()
        let id = try readingAfterAPause(c)
        _ = c.frontContextRead(nil, id: id)
        #expect(c.oneAtRows.first == OneAt.Action.write(.question) && c.attachment == nil && c.frontBlocked)
        let panel = PanelPresenter(config: .default, language: "en", terms: .mac).model(for: c)
        let ask = try #require(panel.rows.first)
        #expect(ask.text == "Ask AI" && ask.comment == "Can't read this app" && ask.kind == .original && !ask.pickable && ask.saysWhy)
        #expect(ask.action == nil && panel.rows.dropFirst().allSatisfy { !$0.saysWhy }, "\(panel.rows)")
        #expect(panel.statusText == FrontContext.nothingReadable(InterfaceWords(language: "en"), terms: .mac))
        #expect(started(c.handleKeyDown(enterKey).effects) == nil && started(c.chooseOneAt(0)) == nil && c.oneAt != nil)
        #expect(started(c.oneAtClicked(0)) == nil && c.draft == "@summarize this")
        let rows = c.oneAtRows
        let translate = try #require(rows.firstIndex(of: OneAt.Action.write(.translate)), "\(rows)")
        for _ in 0..<translate { _ = c.handleKeyDown(downKey) }
        let effects = c.handleKeyDown(enterKey).effects
        #expect(started(effects).map { $0.0 == .translate && $0.1 == "summarize this" } == true, "\(effects)")
    }

    /// The text edited so that it doesn't point any more: Ask AI enabled, in its place, and sent without the window
    /// (point 33).
    @Test func nothingReadableThenTheTextNoLongerPoints() throws {
        let c = composer()
        let id = try readingAfterAPause(c)
        _ = c.frontContextRead(nil, id: id)
        for _ in 0..<"this".count { _ = c.handleKeyDown(backspaceKey) }
        type("the news", c)
        #expect(!c.frontBlocked && c.oneAtUnavailable(.write(.question)) == nil)
        let rows = c.oneAtRows
        let ask = try #require(rows.firstIndex(of: OneAt.Action.write(.question)), "\(rows)")
        let panel = PanelPresenter(config: .default, language: "en", terms: .mac).model(for: c)
        #expect(!panel.rows.contains { $0.saysWhy } && panel.statusText == nil, "\(panel.rows) \(panel.status)")
        for _ in 0..<ask { _ = c.handleKeyDown(downKey) }
        let (command, input) = try #require(started(c.handleKeyDown(enterKey).effects))
        #expect(command == .question && input == "summarize the news")
    }
}
