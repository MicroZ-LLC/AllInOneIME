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
// Revision 10 (0.7.8) replaced points 24, 25 and 27 for One @ and `@question` (two ask rows, one key, the window read on
// the device after a typing pause whatever the words): their tests were rewritten to it, with FrontContextAskRowsRig.swift's
// readings R1-R9. Point 26 (`@translate`) keeps revision 6.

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

    /// One @ on "@summarize this" with the window held being read after the pause: the second row first, "Reading…" in
    /// its comment, nothing else typed. Nil: no second row (the test stops there).
    static func oneAtReading() async -> Field? {
        typealias Rig = AskRowsRig
        let field = Field(Shell(Suite.window, held: true), english: true)
        field.type(summarizeThis)
        guard Rig.secondIndex(field) != nil else {
            Issue.record("no \"\(Rig.second)\" row: \(Rig.shown(field))")
            field.shell.letGo(2)
            return nil
        }
        #expect(await field.settle { field.shell.reads == 1 && Rig.secondIndex(field) == 0 && Rig.comment(field).contains(Suite.reading) },
                "not read: \(Rig.shown(field))")
        return field
    }

    // MARK: - 24. One @: Return or Tab while "Reading…" shows

    /// Rewritten (revision 10, point 28'; was: the key picks no row, Ask AI first once read, the next key sends). Return
    /// or Tab on the second row (first: the text points after the pause) while "Reading…" shows is held: nothing starts
    /// meanwhile (reading N: the same draft, rows and highlight); once read, exactly one request goes, with the window
    /// and the typed request, without another key: the request a read that stood before the key sends (reading P).
    @Test(arguments: ["Return", "Tab"])
    func point24_oneAtKeyWhileReadingIsHeldAndSendsWithTheWindowOnceRead(name: String) async throws {
        typealias Rig = AskRowsRig
        let paused = Field(Shell(Suite.window), english: true)
        paused.type(Self.summarizeThis)
        try #require(Rig.secondIndex(paused) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(paused))")
        #expect(await paused.settle { Rig.secondIndex(paused) == 0 && Rig.comment(paused).contains(Follows.windowChip) },
                "after a pause: \(Rig.shown(paused))")
        let pausedSent = await paused.returnSends()?.prompt

        let field = try #require(await Self.oneAtReading())
        defer { field.shell.letGo(2) }
        let rows = Rig.texts(field)
        let chosen = Rig.highlighted(field)
        #expect(chosen == Rig.second, "\(Rig.shown(field))")
        field.press(Self.key(name))
        await field.wait(0.5)
        // Held: nothing starts (reading N).
        #expect(field.model.requests.isEmpty, "\(name) while \"Reading…\" showed sent: \(Rig.prompts(field))")
        #expect(field.host.composer.draft == Self.summarizeThis, "\(name) picked a row: \(field.host.composer.draft)")
        #expect(Rig.texts(field) == rows, "rows now: \(Rig.texts(field)); before \(name): \(rows)")
        #expect(Rig.highlighted(field) == chosen, "the chosen row moved: \(Rig.shown(field))")
        #expect(field.outside.withLock { $0 }.isEmpty && field.host.typedOut.isEmpty && field.host.document.isEmpty,
                "something started: \(field.outside.withLock { $0 }), \(field.host.typedOut), \(field.host.document)")
        // Read: sent with the window, no other key (reading P).
        field.shell.letGo()
        #expect(await field.settle { !field.model.requests.isEmpty }, "the held \(name) asked nothing once read")
        await field.wait(0.5)
        let sent = field.model.requests.first?.prompt
        #expect(Follows.sentTheWindow(field), "sent without the window: \(sent ?? "nil")")
        #expect(sent?.contains("summarize this") == true, "the AI wasn't asked the request: \(sent ?? "nil")")
        #expect(sent == pausedSent, "\(name) during \"Reading…\": \(sent ?? "nil"); a read before Return: \(pausedSent ?? "nil")")
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
        #expect(!field.noticesSaid.contains { $0.localizedCaseInsensitiveContains("again") }, "\(field.noticesSaid)")
    }

    /// Rewritten (revision 10, R10.3 and R10.9; was: ↓ to the row after the first). While "Reading…" shows, ↓ moves the
    /// highlight from the second row to the plain one ("Ask AI"): Return runs it at once on the typed words (reading O:
    /// what Ask AI sends without the feature), and the read ending later sends nothing more.
    @Test func point24_oneAtArrowMovedWhileReadingReturnRunsThatRowOnTheTypedWords() async throws {
        typealias Rig = AskRowsRig
        let today = await Rig.today(Request("", "summarize this"), row: Rig.plain)
        #expect(today.sent != nil, "the premise: no Ask AI row without the feature: \(today.rows)")

        let field = try #require(await Self.oneAtReading())
        defer { field.shell.letGo(2) }
        field.press(FakeHost.down)
        #expect(Rig.highlighted(field) == Rig.plain, "↓ didn't move the highlight to Ask AI: \(Rig.shown(field))")
        let sent = await field.returnSends()?.prompt
        #expect(sent != nil, "Return on Ask AI, while \"Reading…\" showed, ran nothing")
        #expect(sent == today.sent, "now: \(sent ?? "nil"); without the feature: \(today.sent ?? "nil")")
        #expect(!Follows.sentTheWindow(field), "the window went: \(sent ?? "")")
        field.shell.letGo()
        await field.wait(0.8)
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
        #expect(!Follows.sentTheWindow(field), "the window went once read: \(Rig.prompts(field))")
    }

    // MARK: - 25. A bare "this" as the last word points only alone, after a request verb, or in a frame

    static let notARequest: [Request] = [
        Request("", "I love this"),
        Request("", "我很喜欢这个", pinyin: "wohenxihuanzhege"),
        Request("", "I need this"),
    ]

    /// Rewritten (revision 10; was: never asked): it doesn't point, so One @'s rows keep their usual order (the window
    /// read on the device after the pause, never sent) and ⏎ sends what it sends without the feature.
    @Test(arguments: notARequest)
    func point25_aBareThisAfterNoRequestVerbKeepsTheUsualOrder(request: Request) async {
        await AskRowsRig.expectUsualOrder(request)
    }

    static let aRequest: [Request] = [
        Request("", "总结一下这个", pinyin: "zongjieyixiazhege"),
        Request("", "explain this to me"),
        Request("", "what is this"),
    ]

    /// Rewritten (revision 10; was: the chip in the header, then ⏎): it points: the second row first and highlighted,
    /// naming the window; one ⏎ sends it, once.
    @Test(arguments: aRequest)
    func point25_aBareThisAfterARequestVerbOrInAFramePutsTheSecondRowFirst(request: Request) async {
        await AskRowsRig.expectSecondFirstAndSent(request)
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

    // MARK: - 27. @question, Return while "Reading…" shows

    /// Rewritten (revision 10, point 28'; was: the named chip, nothing sent, the next Return sends). `@question
    /// 这个是什么意思` points: the second row first; Return while "Reading…" shows is held, nothing sent meanwhile; once
    /// read, exactly one request goes, with the conversation and the question, no second Return, no "again" notice.
    /// (Also FrontContextRevision5AcceptanceTests' held-key case for `@question`, reading M: nothing reaches the model
    /// before the read answered.)
    @Test func point27_questionReturnWhileReadingSendsOnceRead() async throws {
        typealias Rig = AskRowsRig
        let field = Field(Shell(Suite.conversation, held: true))
        defer { field.shell.letGo(2) }
        field.pick("question")
        field.write(pinyin: "zhegeshishenmeyisi")
        let draft = "@question 这个是什么意思"
        #expect(field.host.composer.draft == draft, "\(field.host.composer.draft)")
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(await field.settle { field.shell.reads == 1 && Rig.comment(field).contains(Suite.reading) }, "not read: \(Rig.shown(field))")
        #expect(Rig.highlighted(field) == Rig.second, "\(Rig.shown(field))")
        field.press(FakeHost.enter)
        await field.wait(0.5)
        #expect(field.model.requests.isEmpty, "sent while \"Reading…\" showed: \(Rig.prompts(field))")
        #expect(field.host.composer.draft == draft, "the draft: \(field.host.composer.draft)")
        field.shell.letGo()
        #expect(await field.settle { !field.model.requests.isEmpty }, "the held Return sent nothing once read")
        await field.wait(0.5)
        let prompt = field.model.requests.first?.prompt ?? ""
        #expect(prompt.contains(Suite.marker), "sent without the window: \(prompt)")
        #expect(prompt.contains("这个是什么意思"), "the question isn't in the request: \(prompt)")
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
        #expect(!field.noticesSaid.contains { $0.localizedCaseInsensitiveContains("again") }, "\(field.noticesSaid)")
    }
}
