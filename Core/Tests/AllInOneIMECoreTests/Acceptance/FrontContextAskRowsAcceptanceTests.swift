import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for the two ask rows (spec revision 10, 0.7.8: "design A with revision 9's rules on its two rows"):
// One @ with free text and `@question` list "Ask AI" (the typed words only) and "Ask AI · with what's in front" next to
// each other; the window is read on the device after a typing pause; the words choose only which row is first; one key
// sends; nothing readable dims the second row. Points R10.1-R10.9 and 28'-34', written from the spec by a separate agent
// (AGENTS.md rule 11), through a field's session with FrontContextAcceptanceTests' stand-ins, the panel read as
// FrontContextAskRowsRig.swift says (R1-R9). The owner's own cases and R10.5/R10.7 are in
// FrontContextAskRowsOwnerAcceptanceTests.swift; a read that times out and the read's 10 s, which wait in real time, in
// FrontContextAskRowsSlowAcceptanceTests below. Besides:
//  S1. "Held": the key pressed sends nothing while "Reading…" shows; "sent once the read answers": a request comes after
//      the stand-in's read is let go, with no other key.
//  S2. "The app in front changed": the field lost the focus and another app's field took it.
//  S3. Point 29' with the plain row shown first ("summarize this", ⏎ before the pause) is
//      FrontContextFollowsTextAcceptanceTests' `point16_actionKeyAtOnceActsOnTheRowsAsShown`; point 32' for a key held on
//      the second row first is FrontContextAcceptanceTests' `point06_nothingReadableTheKeyWhileReadingSendsNothing`.

@Suite(.serialized, FrontContextOn())
struct FrontContextAskRowsAcceptanceTests {
    typealias Rig = AskRowsRig
    typealias Suite = FrontContextAcceptanceTests
    typealias Field = FrontContextAcceptanceTests.Field
    typealias Shell = FrontContextAcceptanceTests.Shell
    typealias Request = AskRowsRig.Request

    /// "@总结下": doesn't point. "总结这个": points at once (a Chinese pointer at the end), after One @'s key or `@question`.
    static let summarizeXia = Request("", "总结下", pinyin: "zongjiexia")

    static func summarizeThis(_ command: String) -> Request { Request(command, "总结这个", pinyin: "zongjiezhege") }

    /// `request` written with the shell's read held: the test stops where there is no second row; else the read has
    /// started ("Reading…" in the second row's comment).
    static func reading(_ request: Request, answer: FrontContext? = Suite.window) async throws -> Field {
        let field = Field(Shell(answer, held: true), english: request.english)
        request.write(field)
        guard Rig.secondIndex(field) != nil else {
            field.shell.letGo(3)
            try #require(Bool(false), "no \"\(Rig.second)\" row: \(Rig.shown(field))")
            return field
        }
        #expect(await field.settle { field.shell.reads == 1 && Rig.comment(field).contains(Rig.reading) }, "not read: \(Rig.shown(field))")
        return field
    }

    // MARK: - R10.1 The window read on the device after a typing pause, once per pause; a good read stands

    /// Keys 0.15 s apart never read; the read comes once typing paused (0.5 s), once.
    @Test func r10_1_readAfterATypingPauseNotPerKey() async throws {
        let field = Field(Shell(Suite.window), english: true)
        field.type("@what")
        for character in " about it" {
            field.type(String(character))
            await field.wait(0.15)
            #expect(field.shell.asks == 0, "read while keys came 0.15 s apart: asked \(field.shell.asks)")
        }
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        let typed = Date()
        #expect(await field.settle { field.shell.reads == 1 }, "not read after the pause")
        #expect(Date().timeIntervalSince(typed) >= 0.3, "read \(Date().timeIntervalSince(typed)) s after the last key")
        await field.wait(Rig.quiet)
        #expect(field.shell.asks == 1 && field.shell.reads == 1, "asked \(field.shell.asks), read \(field.shell.reads)")
        #expect(field.model.requests.isEmpty, "sent: \(Rig.prompts(field))")
    }

    /// A good read stands while the text is edited (within its 10 s): "@总结下" read, then "这个" typed: the second row
    /// first now, still naming the window, not read again; ⏎ sends with it.
    @Test func r10_1_aGoodReadStandsWhileTheTextIsEdited() async throws {
        let field = Field(Shell(Suite.window))
        Self.summarizeXia.write(field)
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(await field.settle { field.shell.reads == 1 && Rig.comment(field).contains(Rig.windowChip) }, "\(Rig.shown(field))")
        field.write(pinyin: "zhege")
        #expect(field.host.composer.draft == "@总结下这个", "\(field.host.composer.draft)")
        await field.wait(Rig.quiet)
        #expect(Rig.secondIndex(field) == 0 && Rig.comment(field).contains(Rig.windowChip), "\(Rig.shown(field))")
        #expect(field.shell.asks == 1, "read again: asked \(field.shell.asks) times")
        let sent = await field.returnSends()?.prompt
        #expect(sent?.contains(Rig.windowLine) == true, "\(sent ?? "nothing sent")")
    }

    // MARK: - R10.2 The words choose only which row is first

    /// `@question`: its two rows, the plain one first for "总结下", the second first for "总结下这个"; the first highlighted.
    @Test(arguments: [false, true])
    func r10_2_questionsTwoRowsInTheOrderTheWordsChoose(points: Bool) async throws {
        let request = Request("question", points ? "总结下这个" : "总结下", pinyin: points ? "zongjiexiazhege" : "zongjiexia")
        let field = Field(Shell(Suite.window))
        request.write(field)
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(await field.settle { field.shell.reads == 1 && Rig.comment(field).contains(Rig.windowChip) }, "\(Rig.shown(field))")
        let first = points ? [Rig.second, Rig.plain] : [Rig.plain, Rig.second]
        #expect(Array(Rig.texts(field).prefix(2)) == first, "\(Rig.shown(field))")
        #expect(Rig.highlighted(field) == first[0], "\(Rig.shown(field))")
    }

    /// The order and the highlight while "Reading…" shows are the order and the highlight once the read answered, with
    /// the window or with nothing readable, for a text that points and one that doesn't.
    @Test(arguments: [false, true], [false, true])
    func r10_2_theOrderNeverChangesWithWhatTheReadAnswered(points: Bool, readable: Bool) async throws {
        let field = try await Self.reading(points ? Self.summarizeThis("") : Self.summarizeXia, answer: readable ? Suite.window : nil)
        defer { field.shell.letGo(2) }
        let rows = Rig.texts(field), chosen = Rig.highlighted(field)
        #expect((rows.first == Rig.second) == points, "\(Rig.shown(field))")
        field.shell.letGo()
        #expect(await field.settle { Rig.comment(field).contains(readable ? Rig.windowChip : Rig.cantRead) }, "\(Rig.shown(field))")
        #expect(Rig.texts(field) == rows, "once read: \(Rig.texts(field)); while reading: \(rows)")
        #expect(Rig.highlighted(field) == chosen, "once read: \(Rig.shown(field)); while reading: \(chosen ?? "none")")
    }

    // MARK: - R10.3 and 28': one key; during "Reading…" it is held

    /// The second row picked (⏎, Tab, a click, its number) while "Reading…" shows: nothing sent, the draft as it was;
    /// when the read answers with the window, exactly one request goes, with it, and no second key is asked for.
    @Test(arguments: Rig.Way.allCases, ["", "question"])
    func point28_aKeyOnTheSecondRowWhileReadingSendsOnceTheReadAnswers(way: Rig.Way, command: String) async throws {
        let field = try await Self.reading(Self.summarizeThis(command))
        defer { field.shell.letGo(2) }
        let draft = field.host.composer.draft
        Rig.pick(field, row: try #require(Rig.secondIndex(field)), by: way)
        await field.wait(0.5)
        #expect(field.model.requests.isEmpty, "\(way) while \"Reading…\" showed sent: \(Rig.prompts(field))")
        #expect(field.host.composer.draft == draft, "\(way): the draft: \(field.host.composer.draft)")
        field.shell.letGo()
        let sent = await Rig.sent(field)
        #expect(sent?.contains(Rig.windowLine) == true, "\(way): once read: \(sent ?? "nothing sent")")
        await field.wait(0.5)
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
        #expect(!field.noticesSaid.contains { $0.localizedCaseInsensitiveContains("again") }, "\(field.noticesSaid)")
    }

    // MARK: - 29': a text that points, the key before the pause ended

    /// "总结这个" points as typed, so the second row is shown first: ⏎ at once (no pause, no read yet) sends the request
    /// with the window once it is read, one request, one read.
    @Test(arguments: ["", "question"])
    func point29_theSecondRowShownFirstTheKeyBeforeThePauseSendsWithTheWindow(command: String) async throws {
        let field = Field(Shell(Suite.window))
        Self.summarizeThis(command).write(field)
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(Rig.secondIndex(field) == 0 && Rig.highlighted(field) == Rig.second, "\(Rig.shown(field))")
        field.press(FakeHost.enter)
        let sent = await Rig.sent(field)
        #expect(sent?.contains(Rig.windowLine) == true, "\(sent ?? "nothing sent")")
        await field.wait(0.5)
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
        #expect(field.shell.reads == 1, "read \(field.shell.reads) times")
    }

    // MARK: - 30': a held key is dropped

    static let drops = ["the text edited", "the highlight moved", "the draft ended", "another app"]

    /// ⏎ held on the second row, then the text edited, the highlight moved, the draft ended (Esc) or another app's field
    /// focused: the read answering with the window sends nothing.
    @Test(arguments: drops, ["", "question"])
    func point30_aHeldKeyIsDropped(how: String, command: String) async throws {
        let field = try await Self.reading(Self.summarizeThis(command))
        defer { field.shell.letGo(2) }
        field.press(FakeHost.enter)
        await field.wait(0.3)
        switch how {
        case "the text edited": field.write(pinyin: "zhege")
        case "the highlight moved": field.press(FakeHost.down)
        case "the draft ended": field.press(FakeHost.escape)
        default:
            field.host.send(.blur)
            field.host.app = "com.example.other"
            field.host.focus()
        }
        field.shell.letGo()
        await field.settle(2) { !field.model.requests.isEmpty }
        #expect(field.model.requests.isEmpty, "\(how): the held key sent: \(Rig.prompts(field))")
        if how == "the highlight moved" {
            #expect(Rig.highlighted(field) == Rig.plain, "the highlight left its row: \(Rig.shown(field))")
        }
    }

    // MARK: - 31': nothing readable

    /// "@总结下" (it doesn't point) with nothing readable: the second row stays right after Ask AI, dimmed; picked
    /// (⏎, Tab, a click, its number) it sends nothing, the draft stays, and the panel says to paste a screenshot; Ask AI
    /// sends the typed words.
    @Test(arguments: Rig.Way.allCases)
    func point31_nothingReadableTheDimmedRowsKeysSendNothing(way: Rig.Way) async throws {
        let today = await Rig.today(Self.summarizeXia, row: Rig.plain)
        let field = Field(Shell(nil))
        Self.summarizeXia.write(field)
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(await field.settle { Rig.comment(field).contains(Rig.cantRead) }, "\(Rig.shown(field))")
        let row = try #require(Rig.secondIndex(field))
        #expect(row == Rig.plainIndex(field).map { $0 + 1 }, "not in its place: \(Rig.shown(field))")
        let draft = field.host.composer.draft
        Rig.pick(field, row: row, by: way)
        #expect(await Rig.sendsNothing(field), "\(way): the dimmed row sent: \(Rig.prompts(field))")
        #expect(field.host.composer.draft == draft, "\(way): the draft: \(field.host.composer.draft)")
        #expect(Rig.secondIndex(field) == row && Rig.comment(field).contains(Rig.cantRead), "\(Rig.shown(field))")
        #expect(Rig.toldCantRead(field), "\(way): not told: \(field.noticesSaid); \(Rig.statusLine(field.host.panel))")
        Rig.move(field, to: try #require(Rig.plainIndex(field)))
        let sent = await field.returnSends()?.prompt
        #expect(sent == today.sent, "Ask AI: \(sent ?? "nil"); without the feature: \(today.sent ?? "nil")")
    }

    /// Reading R2: the second row is drawn dimmed (`PanelModel.Row.Kind.original`) once nothing is readable, not while
    /// the window could be read.
    @Test func point31_theDimmedRowIsDrawnDimmed() async throws {
        let readable = Field(Shell(Suite.window))
        Self.summarizeThis("").write(readable)
        try #require(Rig.secondIndex(readable) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(readable))")
        #expect(await readable.settle { Rig.comment(readable).contains(Rig.windowChip) }, "\(Rig.shown(readable))")
        #expect(Rig.secondRow(readable)?.kind != .original, "dimmed with the window read: \(Rig.shown(readable))")

        let field = Field(Shell(nil))
        Self.summarizeThis("").write(field)
        #expect(await field.settle { Rig.comment(field).contains(Rig.cantRead) }, "\(Rig.shown(field))")
        #expect(Rig.secondRow(field)?.kind == .original, "not drawn dimmed: \(String(describing: Rig.secondRow(field)))")
    }

    // MARK: - 32': a held key, then nothing readable

    /// The highlight moved to the second row (right after Ask AI: "@总结下" doesn't point) and Tab held on it while
    /// "Reading…" shows; nothing readable: nothing sent, the panel says why, the highlight stays on the dimmed row.
    @Test func point32_aHeldKeyThenNothingReadableSendsNothing() async throws {
        let field = try await Self.reading(Self.summarizeXia, answer: nil)
        defer { field.shell.letGo(2) }
        Rig.move(field, to: try #require(Rig.secondIndex(field)))
        #expect(Rig.highlighted(field) == Rig.second, "\(Rig.shown(field))")
        let draft = field.host.composer.draft
        field.press(FakeHost.tab)
        await field.wait(0.3)
        field.shell.letGo()
        #expect(await field.settle { Rig.comment(field).contains(Rig.cantRead) }, "\(Rig.shown(field))")
        #expect(await Rig.sendsNothing(field), "the held key sent: \(Rig.prompts(field))")
        #expect(Rig.toldCantRead(field), "not told: \(field.noticesSaid); \(Rig.statusLine(field.host.panel))")
        #expect(Rig.highlighted(field) == Rig.second, "the highlight moved: \(Rig.shown(field))")
        #expect(field.host.composer.draft == draft, "the draft: \(field.host.composer.draft)")
    }

    // MARK: - 33': nothing readable, then the text edited so it no longer points

    /// `@question 总结这个`, nothing readable, then "这个" deleted: the plain row first and highlighted, the second row
    /// still dimmed after it, the window not read again; ⏎ sends the typed words, as without the feature.
    @Test func point33_questionEditedSoItNoLongerPointsThePlainRowFirst() async throws {
        let today = Rig.switchedOff(english: false)
        Self.summarizeThis("question").write(today)
        today.press(backspaceKey)
        today.press(backspaceKey)
        let todaySent = await today.returnSends()?.prompt

        let field = Field(Shell(nil))
        Self.summarizeThis("question").write(field)
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(await field.settle { Rig.comment(field).contains(Rig.cantRead) }, "\(Rig.shown(field))")
        field.press(backspaceKey)
        field.press(backspaceKey)
        #expect(field.host.composer.draft == "@question 总结", "\(field.host.composer.draft)")
        await field.wait(Rig.quiet)
        #expect(Array(Rig.texts(field).prefix(2)) == [Rig.plain, Rig.second], "\(Rig.shown(field))")
        #expect(Rig.highlighted(field) == Rig.plain, "\(Rig.shown(field))")
        #expect(Rig.comment(field).contains(Rig.cantRead), "the second row enabled again: \(Rig.shown(field))")
        #expect(field.shell.asks == 1, "read again: asked \(field.shell.asks) times")
        let sent = await field.returnSends()?.prompt
        #expect(sent == todaySent, "now: \(sent ?? "nil"); without the feature: \(todaySent ?? "nil")")
    }

    /// One @: "@总结这个", nothing readable, then "这个" deleted: the usual order for "@总结" (R10.2: Ask AI where it
    /// usually is), the second row still dimmed right after it, the highlight as without the feature, ⏎ sending what it
    /// sends there; the window not read again.
    @Test func point33_oneAtEditedSoItNoLongerPointsKeepsTheUsualOrder() async throws {
        let today = Rig.switchedOff(english: false)
        Self.summarizeThis("").write(today)
        today.press(backspaceKey)
        today.press(backspaceKey)
        await today.wait(Rig.quiet)
        let todayRows = Rig.texts(today), todayChosen = Rig.highlighted(today)
        let todaySent = await today.returnSends()?.prompt

        let field = Field(Shell(nil))
        Self.summarizeThis("").write(field)
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(await field.settle { Rig.comment(field).contains(Rig.cantRead) }, "\(Rig.shown(field))")
        field.press(backspaceKey)
        field.press(backspaceKey)
        #expect(field.host.composer.draft == "@总结", "\(field.host.composer.draft)")
        await field.wait(Rig.quiet)
        #expect(Rig.withoutSecond(Rig.texts(field)) == todayRows, "now: \(Rig.texts(field)); usual: \(todayRows)")
        #expect(Rig.secondIndex(field) == Rig.plainIndex(field).map { $0 + 1 }, "\(Rig.shown(field))")
        #expect(Rig.comment(field).contains(Rig.cantRead), "the second row enabled again: \(Rig.shown(field))")
        #expect(Rig.highlighted(field) == todayChosen, "\(Rig.shown(field))")
        #expect(field.shell.asks == 1, "read again: asked \(field.shell.asks) times")
        let sent = await field.returnSends()?.prompt
        #expect(sent == todaySent, "now: \(sent ?? "nil"); without the feature: \(todaySent ?? "nil")")
    }

    // MARK: - 34': nothing readable, then a screenshot pasted

    /// No second row once the screenshot is attached; ⏎ (Ask AI) sends the screenshot's text, nothing of the window.
    @Test(arguments: ["", "question"])
    func point34_afterNothingReadableAPastedScreenshotGoesWithAskAI(command: String) async throws {
        let field = Field(Shell(nil), recognizer: Suite.Recognizer())
        field.host.clipboard = .image(Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]))
        Self.summarizeThis(command).write(field)
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(await field.settle { Rig.comment(field).contains(Rig.cantRead) }, "\(Rig.shown(field))")
        field.press(FakeHost.controlV)
        #expect(await field.settle { field.headersShown.contains { $0.contains("Screenshot") } && !field.host.composer.readingScreenshot },
                "the screenshot wasn't attached: \(field.header)")
        #expect(Rig.secondIndex(field) == nil, "the second row beside the screenshot: \(Rig.shown(field))")
        let sent = await field.returnSends()?.prompt
        #expect(sent?.contains("Invoice 2291") == true, "the screenshot didn't go: \(sent ?? "nothing sent")")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
    }

    // MARK: - R10.6 The key acts on the rows as shown

    /// "@summarize this" doesn't point yet (no pause): the second row right after Ask AI. ↓ to it and ⏎ at once: the key
    /// acts on the row highlighted as shown, the second row: the request goes with the window once read, one request.
    @Test func r10_6_theSecondRowHighlightedBeforeThePauseIsTheRowActedOn() async throws {
        let field = Field(Shell(Suite.window), english: true)
        field.type("@summarize this")
        let row = try #require(Rig.secondIndex(field), "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        Rig.move(field, to: row)
        #expect(Rig.highlighted(field) == Rig.second, "\(Rig.shown(field))")
        field.press(FakeHost.enter)
        let sent = await Rig.sent(field)
        #expect(sent?.contains(Rig.windowLine) == true, "\(sent ?? "nothing sent")")
        await field.wait(0.5)
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
    }

    // MARK: - R10.8 A pending pause or read is dropped

    /// The field loses the focus (its draft kept), or the Mac locks, before the pause ends: the window is never read.
    @Test(arguments: ["the field loses the focus", "the Mac locks"])
    func r10_8_aPendingPauseIsDropped(how: String) async throws {
        let field = Field(Shell(Suite.window), english: true)
        field.type("@summarize this")
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        if how == "the Mac locks" { field.host.userAway() } else { field.host.send(.blur) }
        await field.wait(1.0)
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "\(how): asked \(field.shell.asks), read \(field.shell.reads)")
        #expect(field.model.requests.isEmpty, "\(how): sent \(Rig.prompts(field))")
    }

    /// ⏎ held on the second row while "Reading…" shows, then the draft put away (the field loses the focus) and taken up
    /// again in the same field: the read that answered meanwhile sends nothing.
    @Test func r10_8_aPendingReadIsDroppedWhenTheDraftIsPutAway() async throws {
        let field = try await Self.reading(Self.summarizeThis(""))
        defer { field.shell.letGo(2) }
        field.press(FakeHost.enter)
        await field.wait(0.3)
        field.host.send(.blur)
        field.shell.letGo()
        await field.wait(0.5)
        field.host.focus()
        await field.settle(2) { !field.model.requests.isEmpty }
        #expect(field.model.requests.isEmpty, "sent after the draft was put away: \(Rig.prompts(field))")
    }

    // MARK: - R10.9 A moved highlight stays on its action

    /// "@总结下" being read; ↓ moves the highlight to the next row, or to the second row: when the read answers (with the
    /// window, or nothing readable) the highlight is on the same row.
    @Test(arguments: [false, true], [false, true])
    func r10_9_aMovedHighlightStaysWhenTheReadFinishes(toSecond: Bool, readable: Bool) async throws {
        let field = try await Self.reading(Self.summarizeXia, answer: readable ? Suite.window : nil)
        defer { field.shell.letGo(2) }
        if toSecond {
            Rig.move(field, to: try #require(Rig.secondIndex(field)))
        } else {
            field.press(FakeHost.down)
        }
        let moved = try #require(Rig.highlighted(field), "nothing highlighted: \(Rig.shown(field))")
        field.shell.letGo()
        #expect(await field.settle { Rig.comment(field).contains(readable ? Rig.windowChip : Rig.cantRead) }, "\(Rig.shown(field))")
        await field.wait(0.3)
        #expect(Rig.highlighted(field) == moved, "moved to \(moved), now: \(Rig.shown(field))")
    }
}

// MARK: - What waits in real time: a read that times out, the read's 10 s

/// A suite of its own, one test at a time: each waits 10 to 20 seconds, and the time-out holds a thread of the global
/// queue the shell's reads run on.
@Suite(.serialized, FrontContextOn())
struct FrontContextAskRowsSlowAcceptanceTests {
    typealias Rig = AskRowsRig
    typealias Suite = FrontContextAcceptanceTests
    typealias Field = FrontContextAcceptanceTests.Field
    typealias Shell = FrontContextAcceptanceTests.Shell
    typealias Request = AskRowsRig.Request

    /// R10.4: a read that doesn't answer within `FrontContext.timeout` is nothing readable. "@总结这个" (the second row
    /// first), ⏎ held on it: no sooner than the time-out, the row dimmed in its place, the highlight on it, nothing sent,
    /// the panel says why; Ask AI (↓) then sends the typed words.
    @Test func slow_aReadThatTimesOutIsNothingReadable() async throws {
        let request = Request("", "总结这个", pinyin: "zongjiezhege")
        let today = await Rig.today(request, row: Rig.plain)
        let field = Field(Shell(Suite.window, held: true))
        defer { field.shell.letGo(3) }
        request.write(field)
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        let rows = Rig.texts(field)
        #expect(await field.settle { field.shell.reads == 1 }, "not read")
        let started = Date()
        field.press(FakeHost.enter)
        let dimmed = await field.settle(FrontContext.timeout + Suite.patience) { Rig.comment(field).contains(Rig.cantRead) }
        #expect(dimmed, "not dimmed after the time-out: \(Rig.shown(field))")
        #expect(Date().timeIntervalSince(started) >= FrontContext.timeout - 1, "dimmed after \(Date().timeIntervalSince(started)) s")
        #expect(await Rig.sendsNothing(field), "the held key sent: \(Rig.prompts(field))")
        #expect(Rig.texts(field) == rows && Rig.highlighted(field) == Rig.second, "\(Rig.shown(field))")
        #expect(Rig.toldCantRead(field), "not told: \(field.noticesSaid); \(Rig.statusLine(field.host.panel))")
        Rig.move(field, to: try #require(Rig.plainIndex(field)))
        let sent = await field.returnSends()?.prompt
        #expect(sent == today.sent, "Ask AI: \(sent ?? "nil"); without the feature: \(today.sent ?? "nil")")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
    }

    /// R10.1: "a good read stands for 10 s in the same app". Within them a pause on an edited text reads nothing; past
    /// them, the next pause on an edited text reads again.
    @Test func slow_aReadStandsTenSecondsThenTheNextPauseReadsAgain() async throws {
        let field = Field(Shell(Suite.window))
        Request("", "总结下", pinyin: "zongjiexia").write(field)
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(await field.settle { field.shell.reads == 1 }, "not read")
        let read = Date()
        field.write(pinyin: "zhege")
        await field.wait(Rig.quiet)
        #expect(field.shell.reads == 1, "read again within 10 s: \(field.shell.reads)")
        await field.wait(max(0, 10.5 - Date().timeIntervalSince(read)))
        field.press(backspaceKey)
        #expect(await field.settle(5) { field.shell.reads == 2 }, "not read again after 10 s: read \(field.shell.reads)")
    }

    /// The same bound at the key: the second row picked on a read older than 10 s doesn't send that read; the window is
    /// read again and the request goes with the new read.
    @Test func slow_theSecondRowPickedOnAReadOlderThanTenSecondsReadsAgainFirst() async throws {
        let field = Field(Shell(Suite.window))
        Request("", "总结这个", pinyin: "zongjiezhege").write(field)
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(await field.settle { field.shell.reads == 1 && Rig.comment(field).contains(Rig.windowChip) }, "not read")
        await field.wait(10.5)
        field.press(FakeHost.enter)
        let sent = await Rig.sent(field)
        #expect(sent?.contains(Rig.windowLine) == true, "\(sent ?? "nothing sent")")
        #expect(field.shell.reads >= 2, "the read of more than 10 s ago went: read \(field.shell.reads) times")
    }
}
