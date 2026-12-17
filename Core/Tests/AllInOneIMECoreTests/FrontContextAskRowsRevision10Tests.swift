import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// Ask AI's two rows as 0.7.8 ships them (spec revision 10), and the review of the two-row build (F1, F3, F5-F7): the key
/// acts on the rows as the panel showed them; nothing readable dims the second row in its place; a pending pause or read
/// goes with the focus; the rows' checks are worked out once a text; a single Latin token (a mention, a command's name)
/// reads nothing and offers no second row.
extension FrontContextAskRowsTests {
    static let dimmedText = "Ask AI · with what's in front"
    static let cantRead = "Can't read this app"

    /// "@question " written, then `text` typed (English).
    func question(_ text: String, _ c: Composer) -> [Effect] {
        c.handleKeyDown(at).effects + type("question", c) + c.handleKeyDown(tab).effects + type(text, c)
    }

    /// The status line under the rows ("" without one).
    func status(_ model: PanelModel) -> String {
        switch model.status {
        case let .hint(text), let .loading(text), let .error(text): return text
        default: return ""
        }
    }

    // MARK: - F1, R10.6: the key acts on the rows as shown

    /// One @: "@summarize this" with no pause shows the second row right after Ask AI ("this" at the end counts only once
    /// typing pauses). Return at once does the highlighted row as shown, as it does where the window can't be offered:
    /// no read, nothing of the window.
    @Test func f1_oneAtReturnBeforeThePauseActsOnTheRowAsShown() throws {
        let twin = composer(reads: false)
        _ = twin.handleKeyDown(at)
        type("summarize this", twin)
        let expected = try #require(started(twin.handleKeyDown(enterKey).effects))
        let c = composer()
        _ = c.handleKeyDown(at)
        type("summarize this", c)
        let shown = c.oneAtRows
        #expect(shown.first != withFront && shown[c.oneAtHighlighted] != withFront, "\(shown)")
        let effects = c.handleKeyDown(enterKey).effects
        #expect(asks(effects).isEmpty, "the key read the window: \(effects)")
        let (command, input) = try #require(started(effects), "\(effects)")
        #expect(command == expected.0 && input == expected.1, "\(command) \(input); as shown: \(expected)")
        #expect(c.attachment == nil)
    }

    /// `@question`: a read that stands, then " this" typed with no pause: the panel highlights the plain row (the pointer
    /// at the end doesn't count yet). Return sends the typed words only: the key doesn't make the text point for itself.
    @Test func f1_questionReturnBeforeThePauseSendsWhatThePanelHighlighted() throws {
        let c = composer()
        _ = c.frontContextRead(slack, id: try pause(after: question("summarize all", c), c))
        for _ in 0..<3 { _ = c.handleKeyDown(backspaceKey) }
        type("this", c)
        #expect(panel(c).rows.first?.text == "Ask AI" && panel(c).highlighted == 0, "\(panel(c).rows)")
        let (command, input) = try #require(started(c.handleKeyDown(enterKey).effects))
        #expect(command == .question && input == "summarize this", "\(input)")
    }

    /// `@question` while pinyin is composed: its rows aren't on the panel (the candidates are). The action key (⌥Space
    /// here: it puts the pinyin in, as Space would pick it) sends the typed words only, never the window its rows would
    /// have offered once the pinyin is put in.
    @Test func f1_questionWhileComposedTheKeyNeverTakesTheWindow() throws {
        let engine = FakeEngine()
        engine.dictionary = ["zongjiexia": ["总结下"], "zhege": ["这个"]]
        let c = Composer(engine: engine, actionKey: .optionSpace)
        c.setInputMode(.chinese)
        c.commands = Command.catalog([])
        c.readsFrontContext = { true }
        var effects = c.handleKeyDown(at).effects + type("question", c) + c.handleKeyDown(tab).effects
        effects += write(pinyin: "zongjiexia", c)
        _ = c.frontContextRead(slack, id: try pause(after: effects, c))
        type("zhege", c)
        #expect(c.engineState.isComposing && c.questionAskRows.isEmpty)
        let optionSpace = KeyEvent(keyCode: VirtualKey.space, characters: " ", charactersIgnoringModifiers: " ", modifiers: .option)
        let (command, input) = try #require(started(c.handleKeyDown(optionSpace).effects))
        #expect(command == .question && input == "总结下这个", "\(input)")
    }

    /// `@question`'s rows: Tab does the highlighted row, as ⏎ does (rule 1: Return and Tab alike), the row with what's
    /// in front too.
    @Test func questionTabDoesTheHighlightedRow() throws {
        let c = composer()
        _ = c.frontContextRead(slack, id: try pause(after: question("summarize briefly", c), c))
        _ = c.handleKeyDown(downKey)
        let (command, input) = try #require(started(c.handleKeyDown(tab).effects))
        #expect(command == .question && input == withContext("summarize briefly", slack, c))
        let plain = composer()
        _ = question("summarize briefly", plain)
        let (_, typed) = try #require(started(plain.handleKeyDown(tab).effects))
        #expect(typed == "summarize briefly")
    }

    // MARK: - F3, R10.4: nothing readable dims the second row in its place

    /// Nothing readable: the rows and the highlight as they were, the second row dimmed with why; its key sends nothing
    /// and keeps the draft; Ask AI sends the typed words; never read again. Where the text doesn't point, the line says
    /// how only once a key was used on the dimmed row; where it points, at once.
    @Test func f3_nothingReadableDimsTheSecondRowInItsPlace() throws {
        let plain = composer(mode: .chinese)
        _ = plain.handleKeyDown(at)
        let id = try pause(after: write(pinyin: "zongjiexia", plain), plain)
        let before = plain.oneAtRows
        _ = plain.frontContextRead(nil, id: id)
        #expect(plain.oneAtRows == before && before == [ask, withFront, translate, improve], "\(plain.oneAtRows)")
        #expect(plain.oneAtHighlighted == 0)
        var model = panel(plain)
        let dimmed = try #require(row(Self.dimmedText, in: model))
        #expect(dimmed.comment == Self.cantRead && dimmed.kind == .original && dimmed.saysWhy, "\(dimmed)")
        #expect(!status(model).contains(Self.cantRead), "no pointer, no key: \(status(model))")
        try highlight(withFront, plain)
        let pressed = plain.handleKeyDown(enterKey).effects
        #expect(started(pressed) == nil && asks(pressed).isEmpty && plain.draft == "@总结下", "\(pressed)")
        model = panel(plain)
        #expect(status(model).contains(Self.cantRead) && status(model).contains("screenshot"), "\(status(model))")
        #expect(plain.oneAtRows == before && plain.oneAtRows[plain.oneAtHighlighted] == withFront)
        #expect(pauses(type("a", plain)).isEmpty, "read again")
        _ = plain.handleKeyDown(backspaceKey)
        try highlight(ask, plain)
        let (command, input) = try #require(started(plain.handleKeyDown(enterKey).effects))
        #expect(command == .question && input == "总结下")

        let pointed = composer(mode: .chinese)
        _ = pointed.handleKeyDown(at)
        _ = pointed.frontContextRead(nil, id: try pause(after: write(pinyin: "zongjiezhege", pointed), pointed))
        #expect(pointed.oneAtRows.prefix(2) == [withFront, ask] && pointed.oneAtHighlighted == 0, "\(pointed.oneAtRows)")
        #expect(status(panel(pointed)).contains(Self.cantRead), "\(status(panel(pointed)))")
        let tabbed = pointed.handleKeyDown(tab).effects
        #expect(started(tabbed) == nil && pointed.draft == "@总结这个")
    }

    /// A read too slow is nothing readable: the row dimmed in its place, the order and the highlight kept (no Ask AI
    /// moved first), a pick waiting for it sends nothing.
    @Test func f3_aTimeoutIsNothingReadable() throws {
        let c = composer(mode: .chinese)
        _ = c.handleKeyDown(at)
        write(pinyin: "zongjiezhege", c)
        let rows = c.oneAtRows
        let id = try #require(asks(c.handleKeyDown(enterKey).effects).first)
        let failed = c.frontContextFailed("too long", id: id)
        #expect(started(failed) == nil && !c.startsWhenFrontRead)
        #expect(c.oneAtRows == rows && c.oneAtRows.first == withFront && c.oneAtHighlighted == 0, "\(c.oneAtRows)")
        #expect(row(Self.dimmedText, in: panel(c))?.comment == Self.cantRead)
        #expect(status(panel(c)).contains(Self.cantRead))
        #expect(started(c.handleKeyDown(enterKey).effects) == nil, "the dimmed row sent")
    }

    /// `@question`: the same dimmed row, and a click on it only says why.
    @Test func f3_questionsDimmedRowOnlySaysWhy() throws {
        let c = composer()
        _ = c.frontContextRead(nil, id: try pause(after: question("summarize briefly", c), c))
        let model = panel(c)
        #expect(model.rows.map(\.text).prefix(2) == ["Ask AI", Self.dimmedText], "\(model.rows)")
        let dimmed = try #require(model.rows.dropFirst().first, "\(model.rows)")
        #expect(dimmed.comment == Self.cantRead && dimmed.saysWhy && model.highlighted == 0)
        let clicked = c.oneAtClicked(1)
        #expect(started(clicked) == nil && c.draft == "@question summarize briefly", "\(clicked)")
        #expect(status(panel(c)).contains(Self.cantRead))
        _ = c.handleKeyDown(downKey)
        #expect(started(c.handleKeyDown(enterKey).effects) == nil)
        _ = c.handleKeyDown(upKey)
        let (_, input) = try #require(started(c.handleKeyDown(enterKey).effects))
        #expect(input == "summarize briefly")
    }

    // MARK: - R10.3, R10.9: a held key, a moved highlight

    /// A held pick is dropped once the highlight moves, even back to the row before the read answers.
    @Test func r10_3_aHeldPickMovedAwayAndBackSendsNothing() throws {
        let c = composer(mode: .chinese)
        _ = c.handleKeyDown(at)
        write(pinyin: "zongjiezhege", c)
        let id = try #require(asks(c.handleKeyDown(enterKey).effects).first)
        _ = c.handleKeyDown(downKey)
        _ = c.handleKeyDown(upKey)
        #expect(started(c.frontContextRead(slack, id: id)) == nil && !c.startsWhenFrontRead)
    }

    /// A held pick is dropped when another app is in front by the time the read answers.
    @Test func r10_3_aHeldPickInAnotherAppSendsNothing() throws {
        let c = composer(mode: .chinese)
        var app = "com.example.notes"
        c.appInUse = { app }
        _ = c.handleKeyDown(at)
        write(pinyin: "zongjiezhege", c)
        let id = try #require(asks(c.handleKeyDown(enterKey).effects).first)
        app = "com.example.other"
        #expect(started(c.frontContextRead(slack, id: id)) == nil)
    }

    /// The highlight moved to the second row stays on it when the read answers (with the window, or nothing readable).
    @Test(arguments: [false, true])
    func r10_9_aHighlightMovedToTheSecondRowStaysOnIt(readable: Bool) throws {
        let c = composer(mode: .chinese)
        _ = c.handleKeyDown(at)
        let effects = write(pinyin: "zongjiexia", c)
        try highlight(withFront, c)
        _ = c.frontContextRead(readable ? slack : nil, id: try pause(after: effects, c))
        #expect(c.oneAtRows[c.oneAtHighlighted] == withFront, "\(c.oneAtRows) \(c.oneAtHighlighted)")
    }

    /// Where the second row goes after all (the field told to be a password field), a highlight moved onto it goes to
    /// the plain row beside it, never to another action.
    @Test func r10_9_theSecondRowGoneTheHighlightGoesToThePlainRow() throws {
        var reads = true
        let c = composer(mode: .chinese)
        c.readsFrontContext = { reads }
        _ = c.handleKeyDown(at)
        write(pinyin: "zongjiexia", c)
        try highlight(withFront, c)
        reads = false
        _ = c.aheadGateChanged()
        #expect(!c.oneAtRows.contains(withFront) && c.oneAtRows[c.oneAtHighlighted] == ask, "\(c.oneAtRows)")
    }

    // MARK: - F5, R10.8: a pending pause or read goes with the focus

    /// The pending pause and read dropped (the field lost the focus, the Mac locked): the pause's end reads nothing, and
    /// a read that answers sends nothing for a pick held before.
    @Test func f5_aPendingPauseOrReadIsDropped() throws {
        let c = composer(mode: .chinese)
        _ = c.handleKeyDown(at)
        let effects = write(pinyin: "zongjiexia", c)
        let pause = try #require(pauses(effects).last)
        c.dropAheadPending()
        #expect(asks(c.frontPaused(id: pause)).isEmpty)

        let held = composer(mode: .chinese)
        _ = held.handleKeyDown(at)
        write(pinyin: "zongjiezhege", held)
        let id = try #require(asks(held.handleKeyDown(enterKey).effects).first)
        held.dropAheadPending()
        #expect(started(held.frontContextRead(slack, id: id)) == nil && !held.startsWhenFrontRead)
    }

    /// Through the session: the field loses the focus (its draft kept) or the user goes away before the pause ends: the
    /// window is never read.
    @Test(arguments: [false, true])
    func f5_theSessionDropsThePauseOnBlurOrAway(away: Bool) {
        let asked = Locked(initialState: 0)
        var services = SessionServices(loadSettings: { Config.default })
        services.frontContext = { _ in { @Sendable in asked.withLock { $0 += 1 }; return nil } }
        services.frontPause = 0.1
        let host = FakeHost(services: services)
        host.focus()
        host.composer.setInputMode(.english)
        host.type("@summarize briefly")
        if away { host.userAway() } else { host.send(.blur) }
        _ = host.settle(timeout: 0.5) { false }
        #expect(asked.withLock { $0 } == 0)
    }

    // MARK: - F6: worked out once a text

    /// The rows are read many times a key; whether the window may go with them is worked out once for a text.
    @Test func f6_theRowsChecksAreWorkedOutOnceAText() {
        let calls = Locked(initialState: 0)
        let c = composer()
        c.readsFrontContext = { calls.withLock { $0 += 1 }; return true }
        _ = c.handleKeyDown(at)
        type("summarize briefly", c)
        let before = calls.withLock { $0 }
        for _ in 0..<10 { _ = c.oneAtRows; _ = panel(c) }
        #expect(calls.withLock { $0 } == before, "\(calls.withLock { $0 } - before) more checks for the same text")
    }

    // MARK: - F7, R10.7: one Latin token

    /// One token of Latin letters, digits and punctuation (a mention, a command's name, a sum, an address): no second row
    /// and no pause; a space and more words, or other scripts, bring both.
    @Test(arguments: ["john", "tr", "3*7", "john.doe", "Zoë"])
    func f7_oneLatinTokenOffersNoSecondRow(token: String) {
        let c = composer()
        _ = c.handleKeyDown(at)
        let effects = type(token, c)
        #expect(!c.oneAtRows.contains(withFront) && pauses(effects).isEmpty, "\(token): \(c.oneAtRows)")
    }

    @Test func f7_aSpaceOrAnotherScriptOffersIt() {
        let spaced = composer()
        _ = spaced.handleKeyDown(at)
        #expect(!pauses(type("john what does this mean", spaced)).isEmpty && spaced.oneAtRows.contains(withFront))
        let chinese = composer(mode: .chinese)
        _ = chinese.handleKeyDown(at)
        #expect(!pauses(write(pinyin: "zongjiexia", chinese)).isEmpty && chinese.oneAtRows.contains(withFront))
        let asked = composer()
        #expect(pauses(question("why", asked)).isEmpty && asked.questionAskRows.isEmpty)
        #expect(!pauses(type(" not", asked)).isEmpty && !asked.questionAskRows.isEmpty)
    }

    // MARK: - The switch off

    /// With the window in front switched off (`Features.frontContext`), no second row in one @ nor `@question`.
    @Test func theSwitchOffOffersNoSecondRow() {
        Features.$frontContextInTests.withValue(false) {
            let c = composer()
            _ = c.handleKeyDown(at)
            #expect(pauses(type("summarize briefly", c)).isEmpty && !c.oneAtRows.contains(withFront))
            let asked = composer()
            #expect(pauses(question("summarize briefly", asked)).isEmpty && asked.questionAskRows.isEmpty)
        }
    }
}
