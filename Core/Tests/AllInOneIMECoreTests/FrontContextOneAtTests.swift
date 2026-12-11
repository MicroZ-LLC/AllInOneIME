import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// One @'s keys while the window in front is read (0.7.7, revision 6): ⏎, Tab and the action key pick no row while
/// "Reading…" shows, unless ↑↓ moved the highlight; once read, Ask AI is first and the next key asks the AI with it. After
/// a read that timed out, Ask AI stays first.
@Suite(FrontContextSwitchedOn())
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

    func sendAgain(_ c: Composer) -> Effect { .notice(FrontContext.sendAgain(InterfaceWords(language: c.messages.language))) }

    // MARK: - While "Reading…" shows

    /// ⏎ or Tab while the window is read (the third review's #1): no row is picked, nothing starts, the rows stay; once
    /// read, Ask AI is first (as it is for free text from the start: 0.7.8), and the same key asks the AI with the window.
    @Test(arguments: [true, false])
    func aKeyWhileReadingPicksNoRow(enter: Bool) throws {
        let c = composer()
        let id = try readingAfterAPause(c)
        let rows = c.oneAtRows
        #expect(rows.first == OneAt.Action.write(.question), "free text: Ask AI first (0.7.8): \(rows)")
        let key = enter ? enterKey : tab
        let during = c.handleKeyDown(key).effects
        #expect(started(during) == nil && c.draft == "@summarize this" && c.oneAt != nil && c.oneAtRows == rows)
        #expect(during.contains(.notice(FrontContext.reading(InterfaceWords(language: c.messages.language)))))
        let read = c.frontContextRead(slack, id: id)
        #expect(started(read) == nil && read.contains(sendAgain(c)) && c.oneAtRows.first == OneAt.Action.write(.question))
        let (command, input) = try #require(started(c.handleKeyDown(key).effects))
        #expect(command == .question && input == Prompt.withFrontContext("summarize this", slack, limit: FrontContext.limit(c.provider)))
    }

    /// The same with pinyin: "总结这个" points at once, ⏎ while it is read picks no row.
    @Test func pinyinThenAKeyWhileReadingPicksNoRow() throws {
        let engine = FakeEngine()
        engine.dictionary["zongjiezhege"] = ["总结这个"]
        let c = composer(engine, mode: .chinese)
        _ = c.handleKeyDown(at)
        type("zongjiezhege", c)
        let id = try #require(asks(c.handleKeyDown(spaceKey).effects).first)
        #expect(c.draft == "@总结这个" && c.oneAtRows.first == OneAt.Action.write(.question))
        #expect(started(c.handleKeyDown(enterKey).effects) == nil && c.oneAt != nil)
        _ = c.frontContextRead(slack, id: id)
        #expect(c.oneAtRows.first == OneAt.Action.write(.question))
        let (command, input) = try #require(started(c.handleKeyDown(enterKey).effects))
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

    /// Nothing readable after a key held so: the row the key was pressed on is done then, Tab as Tab does it.
    @Test func nothingReadableDoesTheRowAsTheKeyWould() throws {
        let c = composer()
        let id = try readingAfterAPause(c)
        let row = try #require(c.oneAtRows.first)
        _ = c.handleKeyDown(tab)
        let effects = c.frontContextRead(nil, id: id)
        guard case let .write(command) = row else {
            Issue.record("the first row: \(row)")
            return
        }
        #expect(started(effects)?.0 == command && c.attachment == nil, "\(effects)")
    }

    /// ... but only on the text the key was pressed on (the fourth review's F1): retyped since ("@3*7") and nothing
    /// readable, nothing is done (no "21" goes in), only the notice says why; the draft and its rows stay.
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
        let highlighted = c.oneAtHighlighted
        let effects = c.frontContextRead(nil, id: id)
        #expect(started(effects) == nil && c.draft == "@summarize this" && c.oneAtHighlighted == highlighted, "\(effects)")
    }

    /// The same text with nothing readable: ⏎ held while "Reading…" showed does its row then, no further key.
    @Test func nothingReadableOnTheSameTextDoesTheRow() throws {
        let c = composer()
        let id = try readingAfterAPause(c)
        let row = try #require(c.oneAtRows.first)
        _ = c.handleKeyDown(enterKey)
        let effects = c.frontContextRead(nil, id: id)
        guard case let .write(command) = row else {
            Issue.record("the first row: \(row)")
            return
        }
        #expect(started(effects)?.0 == command, "\(effects)")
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

    // MARK: - After a timeout

    /// A read that timed out in one @ (the third review's #6): Ask AI first for the draft (as before the read, for free
    /// text: 0.7.8), and ⏎, as the notice says, asks the AI without the window.
    @Test func afterATimeoutAskAIIsFirst() throws {
        let c = composer()
        let id = try readingAfterAPause(c)
        #expect(c.oneAtRows.first == OneAt.Action.write(.question))
        _ = c.handleKeyDown(enterKey)
        _ = c.frontContextFailed("too long", id: id)
        #expect(c.oneAtRows.first == OneAt.Action.write(.question) && c.attachment == nil)
        let (command, input) = try #require(started(c.handleKeyDown(enterKey).effects))
        #expect(command == .question && input == "summarize this")
    }
}
