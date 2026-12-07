import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for "front context for @" (0.7.7): the spec's points 24-27 (Revision 6, 2026-12-04, after the third
// review), written from the spec by a separate agent (AGENTS.md rule 11), through a field's session with
// FrontContextAcceptanceTests' stand-ins. Its readings A-F, FrontContextFollowsTextAcceptanceTests' G-I and
// FrontContextRevision5AcceptanceTests' J-M hold; besides:
//  N. "Nothing starts, no row is picked": no request reaches the model, nothing is typed into the field, nothing reaches
//     outside it, and One @ stays as it was: the same draft ("@summarize this", not a row's "@improve …"), the same rows,
//     the same row chosen, "Reading…" still shown.
//  O. "Return runs that row on the typed words": the request is the one the same keys (↓, then Return) give where the
//     switch is off, sent at once while the window is still being read, nothing of the window in it.
//  P. "Asks the AI with the window": the request is the one a pause on the same text and one Return give (point 17's
//     way, where the chip showed before the key), and the window's text is in it.

@Suite(.serialized, FrontContextOn())
struct FrontContextRevision6AcceptanceTests {
    typealias Suite = FrontContextAcceptanceTests
    typealias Field = FrontContextAcceptanceTests.Field
    typealias Shell = FrontContextAcceptanceTests.Shell
    typealias Follows = FrontContextFollowsTextAcceptanceTests
    typealias Revision5 = FrontContextRevision5AcceptanceTests
    typealias Request = FrontContextRevision5AcceptanceTests.Request

    static let summarizeThis = "@summarize this"

    static func key(_ name: String) -> KeyEvent { name == "Tab" ? FakeHost.tab : FakeHost.enter }

    /// One @ on "@summarize this" with the window held being read: "Reading…" shown, nothing else typed.
    static func oneAtReading() async -> Field {
        let field = Field(Shell(Suite.window, held: true), english: true)
        field.type(summarizeThis)
        #expect(await field.settle { field.shell.reads == 1 && field.header.contains(Suite.reading) }, "not read: \(field.header)")
        return field
    }

    // MARK: - 24. One @: Return or Tab while "Reading…" shows picks no row; once read, Ask AI first runs with the window

    @Test(arguments: ["Return", "Tab"])
    func point24_oneAtKeyWhileReadingPicksNoRowThenAskAIRunsWithTheWindow(name: String) async {
        let paused = Field(Shell(Suite.window), english: true)
        paused.type(Self.summarizeThis)
        #expect(await paused.settle { paused.header.contains(Follows.windowChip) }, "no chip after a pause: \(paused.header)")
        #expect(Follows.rows(paused).first?.contains("Ask AI") == true, "the premise: Ask AI first: \(Follows.rows(paused))")
        let pausedSent = await paused.returnSends()?.prompt

        let field = await Self.oneAtReading()
        defer { field.shell.letGo(2) }
        let rows = Follows.rows(field)
        let chosen = field.host.panel?.highlighted
        field.press(Self.key(name))
        await field.wait(0.5)
        // Nothing starts, no row is picked (reading N).
        #expect(field.model.requests.isEmpty, "\(name) while \"Reading…\" showed sent: \(field.model.requests.map(\.prompt))")
        #expect(field.host.composer.draft == Self.summarizeThis, "\(name) picked a row: \(field.host.composer.draft)")
        #expect(Follows.rows(field) == rows, "rows now: \(Follows.rows(field)); before \(name): \(rows)")
        #expect(field.host.panel?.highlighted == chosen, "the chosen row moved: \(String(describing: field.host.panel?.highlighted))")
        #expect(field.header.contains(Suite.reading), "\(field.header)")
        #expect(field.outside.withLock { $0 }.isEmpty && field.host.typedOut.isEmpty && field.host.document.isEmpty,
                "something started: \(field.outside.withLock { $0 }), \(field.host.typedOut), \(field.host.document)")
        // Read: Ask AI first and chosen, nothing sent by the key that came during "Reading…".
        field.shell.letGo()
        #expect(await field.settle { field.header.contains(Follows.windowChip) }, "the chip: \(field.header)")
        #expect(Follows.rows(field).first?.contains("Ask AI") == true, "first once read: \(Follows.rows(field))")
        #expect(field.host.panel?.highlighted == 0, "chosen once read: \(String(describing: field.host.panel?.highlighted))")
        await field.wait(0.5)
        #expect(field.model.requests.isEmpty, "the key during \"Reading…\" sent once read: \(field.model.requests.map(\.prompt))")
        // The next key asks the AI with the window (reading P).
        field.press(Self.key(name))
        #expect(await field.settle { !field.model.requests.isEmpty }, "the next \(name) asked nothing")
        let sent = field.model.requests.first?.prompt
        #expect(Follows.sentTheWindow(field), "sent without the window: \(sent ?? "nil")")
        #expect(sent?.contains("summarize this") == true, "the AI wasn't asked the request: \(sent ?? "nil")")
        #expect(sent == pausedSent, "\(name) during \"Reading…\", then \(name): \(sent ?? "nil"); a pause, then Return: \(pausedSent ?? "nil")")
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
    }

    /// The highlight moved with ↓ while "Reading…" shows: Return runs that row on the typed words at once (reading O),
    /// and the window's read ending later sends nothing more.
    @Test func point24_oneAtArrowMovedWhileReadingReturnRunsThatRowOnTheTypedWords() async {
        let today = Follows.without(english: true)
        today.type(Self.summarizeThis)
        await today.wait(0.8)
        let todayRows = Follows.rows(today)
        today.press(FakeHost.down)
        let todaySent = await today.returnSends()?.prompt
        #expect(todaySent != nil, "the premise: ↓ and Return sent nothing without the feature: \(todayRows)")

        let field = await Self.oneAtReading()
        defer { field.shell.letGo(2) }
        #expect(Follows.rows(field) == todayRows, "rows while reading: \(Follows.rows(field)); without the feature: \(todayRows)")
        field.press(FakeHost.down)
        #expect(field.host.panel?.highlighted == 1, "↓ didn't move the highlight: \(String(describing: field.host.panel?.highlighted))")
        let sent = await field.returnSends()?.prompt
        #expect(sent != nil, "Return on the row ↓ chose, while \"Reading…\" showed, ran nothing")
        #expect(sent == todaySent, "now: \(sent ?? "nil"); without the feature: \(todaySent ?? "nil")")
        #expect(field.host.composer.draft == today.host.composer.draft, "\(field.host.composer.draft) vs \(today.host.composer.draft)")
        #expect(!Follows.sentTheWindow(field), "the window went: \(sent ?? "")")
        field.shell.letGo()
        await field.wait(0.8)
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
        #expect(!Follows.sentTheWindow(field), "the window went once read: \(field.model.requests.map(\.prompt))")
    }

    // MARK: - 25. A bare "this" as the last word asks only alone, after a request verb, or in a frame

    static let notARequest: [Request] = [
        Request("", "I love this"),
        Request("", "我很喜欢这个", pinyin: "wohenxihuanzhege"),
        Request("", "I need this"),
    ]

    @Test(arguments: notARequest)
    func point25_aBareThisAfterNoRequestVerbNeverAsks(request: Request) async {
        await Revision5.expectAsBeforeTheFeature(request)
    }

    static let aRequest: [Request] = [
        Request("", "总结一下这个", pinyin: "zongjieyixiazhege"),
        Request("", "explain this to me"),
        Request("", "what is this"),
    ]

    @Test(arguments: aRequest)
    func point25_aBareThisAfterARequestVerbOrInAFrameAsks(request: Request) async {
        let field = Field(Shell(Suite.window), english: request.english)
        request.write(field)
        #expect(field.host.composer.draft == request.draft, "\(field.host.composer.draft)")
        #expect(await field.settle { field.header.contains(Follows.windowChip) }, "the chip: \(field.header)")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
        let sent = await field.returnSends()?.prompt
        #expect(Follows.sentTheWindow(field), "the window didn't go: \(sent ?? "nil")")
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
    }

    // MARK: - 26. @translate 这个 and a separator: an opinion is translated, an instruction works on the window

    @Test func point26_translateThisCommaAnOpinionTranslatesTheTypedSentence() async {
        await Revision5.expectAsBeforeTheFeature(Request("translate", "这个，我觉得不行", pinyin: "zhegewojuedebuxing"))
    }

    @Test func point26_translateThisCommaAnInstructionWorksOnTheWindow() async {
        let field = Field(Shell(Suite.window))
        field.pick("translate")
        field.write(pinyin: "zhegezhengshiyidian")
        #expect(field.host.composer.draft == "@translate 这个，正式一点", "\(field.host.composer.draft)")
        #expect(await field.settle { field.header.contains(Follows.windowChip) }, "the chip: \(field.header)")
        let prompt = await field.returnSends()?.prompt ?? ""
        #expect(prompt.contains("Bread \(Suite.marker)"), "the window's text isn't what is translated: \(prompt)")
        #expect(!prompt.contains("这个"), "the pointer was sent as text: \(prompt)")
        #expect(["正式", "formal"].contains { prompt.localizedCaseInsensitiveContains($0) }, "the instruction is lost: \(prompt)")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
    }

    // MARK: - 27. @question, Return while "Reading…" shows: the named chip, nothing sent; the next Return sends

    @Test func point27_questionReturnWhileReadingShowsTheNamedChipAndTheNextReturnSends() async {
        let field = Field(Shell(Suite.conversation, held: true))
        defer { field.shell.letGo(2) }
        field.pick("question")
        field.write(pinyin: "zhegeshishenmeyisi")
        let draft = "@question 这个是什么意思"
        #expect(field.host.composer.draft == draft, "\(field.host.composer.draft)")
        #expect(await field.settle { field.shell.reads == 1 && field.header.contains(Suite.reading) }, "not read: \(field.header)")
        field.press(FakeHost.enter)
        await field.wait(0.5)
        #expect(field.model.requests.isEmpty, "sent while \"Reading…\" showed: \(field.model.requests.map(\.prompt))")
        field.shell.letGo()
        #expect(await field.settle { field.header.contains(Revision5.conversationChip) }, "the named chip: \(field.header)")
        await field.wait(0.5)
        #expect(field.model.requests.isEmpty, "sent when the read ended: \(field.model.requests.map(\.prompt))")
        #expect(field.host.composer.draft == draft, "the draft: \(field.host.composer.draft)")
        let again = field.noticesSaid.filter { $0.localizedCaseInsensitiveContains("again") }
        #expect(again.count == 1, "the notice: \(field.noticesSaid)")
        field.press(FakeHost.enter)
        #expect(await field.settle { !field.model.requests.isEmpty }, "the next Return sent nothing")
        let prompt = field.model.requests.first?.prompt ?? ""
        #expect(prompt.contains(Suite.marker), "sent without the window: \(prompt)")
        #expect(prompt.contains("这个是什么意思"), "the question isn't in the request: \(prompt)")
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
    }
}
