import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for "front context for @" (0.7.7): the spec's points 13-18 (Revisions 2, 3 and 5, 2026-12-04), written
// from the spec by a separate agent (AGENTS.md rule 11), through a field's session with FrontContextAcceptanceTests'
// stand-ins (the shell's reader counted, the on-device model keeping every request). Its readings A-F hold; besides:
//  G. "Behaves exactly as before the feature": the same keys in a field where the page-context switch is off give the
//     same rows (the first row, where Improve is) and the same request.
//  H. "Nothing of the window is sent": no line of the window's text is in any request the model got.
//  I. The pause is the spec's 0.5 s, real time (the session's own default): a key at once means no `settle` between.

@Suite(.serialized, FrontContextOn())
struct FrontContextFollowsTextAcceptanceTests {
    typealias Suite = FrontContextAcceptanceTests
    typealias Field = FrontContextAcceptanceTests.Field
    typealias Shell = FrontContextAcceptanceTests.Shell

    static let windowChip = "Notes: window text, 4 lines"
    static let windowLines = ["Eggs", "Bread \(Suite.marker)", "Coffee"]

    /// The panel's rows as they show: number, text, comment.
    static func rows(_ field: Field) -> [String] {
        field.host.panel?.rows.map { "\($0.label) \($0.text) | \($0.comment)" } ?? []
    }

    /// Whether any request the model got carries a line of the window's text.
    static func sentTheWindow(_ field: Field) -> Bool {
        field.model.requests.contains { request in windowLines.contains { request.prompt.contains($0) } }
    }

    /// A field where the page-context switch is off: the feature not there.
    static func without(english: Bool = false) -> Field {
        Field(Shell(nil), config: Suite.config(switchOn: false), english: english)
    }

    // MARK: - 13. Text that stops pointing sets the window aside

    /// "@ 这个", then deleted and "今天天气怎么样" typed: nothing of the window is sent; the request is the one the same
    /// draft gives without the feature.
    @Test func point13_deletedPointerThenOtherTextSendsNothingOfTheWindow() async {
        let field = Field(Shell(Suite.window))
        field.type("@")
        field.write(pinyin: "zhege")
        #expect(field.host.composer.draft == "@这个", "\(field.host.composer.draft)")
        #expect(await field.settle { field.header.contains(Self.windowChip) }, "the chip: \(field.header)")
        field.press(backspaceKey)
        field.press(backspaceKey)
        #expect(field.host.composer.draft == "@", "\(field.host.composer.draft)")
        field.write(pinyin: "jintiantianqizenmeyang")
        #expect(field.host.composer.draft == "@今天天气怎么样", "\(field.host.composer.draft)")
        await field.wait(0.8)
        let sent = await field.returnSends()?.prompt
        #expect(sent != nil, "the request wasn't sent")
        #expect(!Self.sentTheWindow(field), "the window went: \(sent ?? "")")

        let today = Self.without()
        today.type("@")
        today.write(pinyin: "jintiantianqizenmeyang")
        await today.wait(0.8)
        let todaySent = await today.returnSends()?.prompt
        #expect(sent == todaySent, "now: \(sent ?? "nil"); without the feature: \(todaySent ?? "nil")")
    }

    /// Set aside, not gone: "@这个" read, then more typed so that it doesn't point ("@这个今天天气怎么样": nothing of the
    /// window would be sent), then that taken back: it points again, and the window goes with it.
    @Test func point13_setAsideComesBackWhenTheTextPointsAgain() async {
        let field = Field(Shell(Suite.window))
        field.type("@")
        field.write(pinyin: "zhege")
        #expect(await field.settle { field.header.contains(Self.windowChip) }, "the chip: \(field.header)")
        field.write(pinyin: "jintiantianqizenmeyang")
        #expect(field.host.composer.draft == "@这个今天天气怎么样", "\(field.host.composer.draft)")
        await field.wait(0.8)
        for _ in 0..<7 { field.press(backspaceKey) }
        #expect(field.host.composer.draft == "@这个", "\(field.host.composer.draft)")
        #expect(await field.settle { field.header.contains(Self.windowChip) }, "not back: \(field.header)")
        let sent = await field.returnSends()?.prompt ?? ""
        #expect(Self.sentTheWindow(field), "the window didn't go once the text pointed again: \(sent)")
    }

    /// "esto" on the way to "estoy cansado", typed on without a pause: the shell is never asked (One @ and a command).
    @Test(arguments: [true, false])
    func point13_estoOnTheWayToEstoyNeverAsks(oneAt: Bool) async {
        let field = Field(Shell(Suite.window), english: true)
        if oneAt { field.type("@") } else { field.pick("question") }
        field.type("estoy cansado")
        await field.wait(1.0)
        #expect(field.shell.asks == 0, "asked \(field.shell.asks) times")
        _ = await field.returnSends()
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "asked \(field.shell.asks), read \(field.shell.reads)")
        #expect(!field.headersShown.contains(Suite.reading), "\(field.headersShown)")
        #expect(!Self.sentTheWindow(field), "the window went")
    }

    /// The same with a pause on "esto" (Revision 3: it counts then, and may be read): once "estoy cansado" is typed it
    /// doesn't point, and nothing of the window is sent.
    @Test func point13_pauseOnEstoThenEstoySendsNothingOfTheWindow() async {
        let field = Field(Shell(Suite.window), english: true)
        field.pick("question")
        field.type("esto")
        await field.wait(1.0)
        field.type("y cansado")
        #expect(field.host.composer.draft == "@question estoy cansado", "\(field.host.composer.draft)")
        await field.wait(1.0)
        let sent = await field.returnSends()?.prompt
        #expect(sent != nil, "the request wasn't sent")
        #expect(!Self.sentTheWindow(field), "the window went: \(sent ?? "")")
    }

    // MARK: - 14. One @: the first row doesn't change while "Reading…" shows

    /// Every panel shown while "Reading…" was in its header has the first row (and the chosen row) that the same keys give
    /// without the feature: Ask AI isn't put first before the window has been read.
    @Test(arguments: [false, true])
    func point14_firstRowDoesNotChangeWhileReading(english: Bool) async {
        let keys: (Field) -> Void = { field in
            field.type("@")
            if english { field.type("summarize this") } else { field.write(pinyin: "zongjiezhege") }
        }
        let today = Self.without(english: english)
        keys(today)
        await today.wait(1.0)
        let first = Self.rows(today).first
        let chosen = today.host.panel?.highlighted
        #expect(first != nil, "no rows without the feature")

        let field = Field(Shell(Suite.window, held: true), english: english)
        defer { field.shell.letGo(2) }
        keys(field)
        #expect(await field.settle { field.header.contains(Suite.reading) }, "never read: \(field.header)")
        await field.wait(0.6)
        #expect(field.header.contains(Suite.reading), "the read ended: \(field.header)")
        let reading = field.host.outputs.compactMap { output -> PanelModel? in
            if case let .panel(model?) = output, model.header.contains(Suite.reading) { return model }
            return nil
        }
        #expect(!reading.isEmpty)
        for panel in reading {
            let row = panel.rows.first.map { "\($0.label) \($0.text) | \($0.comment)" }
            #expect(row == first, "while reading: \(row ?? "none"); without the feature: \(first ?? "none")")
            #expect(panel.highlighted == chosen, "chosen while reading: \(String(describing: panel.highlighted))")
        }
    }

    // MARK: - 15. Improve requests behave exactly as before the feature

    @Test(arguments: ["@please improve this sentence", "@ improve this sentence: I has a apple"])
    func point15_improveThisSentenceBehavesAsBefore(keys: String) async {
        let today = Self.without(english: true)
        today.type(keys)
        await today.wait(1.0)
        let field = Field(Shell(Suite.window), english: true)
        field.type(keys)
        await field.wait(1.0)
        #expect(field.host.composer.draft == today.host.composer.draft, "\(field.host.composer.draft)")
        #expect(field.shell.asks == 0, "asked \(field.shell.asks) times")
        #expect(Self.rows(field) == Self.rows(today), "rows now: \(Self.rows(field)); before: \(Self.rows(today))")
        #expect(field.host.panel?.highlighted == today.host.panel?.highlighted, "the chosen row moved")
        #expect(field.header == today.header, "header now: \(field.header); before: \(today.header)")
        let todaySent = await today.returnSends()?.prompt
        let sent = await field.returnSends()?.prompt
        #expect(field.shell.asks == 0, "asked at the action key: \(field.shell.asks) times")
        #expect(sent == todaySent, "sent now: \(sent ?? "nil"); before: \(todaySent ?? "nil")")
        #expect(field.host.composer.draft == today.host.composer.draft, "\(field.host.composer.draft)")
    }

    // MARK: - 16. The action key that first makes the text point: the chip shows, nothing is sent; again sends

    /// Revision 3: the key that first makes the text point only brings the window (read, the chip shown, nothing sent,
    /// the draft as it was, a notice once); the next one sends the request a pause on the same text, then one action
    /// key, sends (point 17's way): the same request whichever way the chip came. Revised (Revision 5): in One @ that key
    /// picks no row (One @'s rows still there); once the window is read Ask AI is first, and the next key asks the AI the
    /// request, the window as context.
    @Test(arguments: ["", "question", "translate"])
    func point16_actionKeyAtOnceShowsTheChipAndTheNextSends(command: String) async {
        let keys: (Field) -> Void = { field in
            if command.isEmpty { field.type("@") } else { field.pick(command) }
            field.type(command == "translate" ? "this" : "summarize this")
        }
        let paused = Field(Shell(Suite.window), english: true)
        keys(paused)
        #expect(await paused.settle { paused.header.contains(Self.windowChip) }, "no chip after a pause: \(paused.header)")
        let pausedSent = await paused.returnSends()?.prompt

        let field = Field(Shell(Suite.window), english: true)
        keys(field)
        let draft = field.host.composer.draft
        #expect(field.shell.asks == 0, "asked before the pause or the key: \(field.shell.asks)")
        field.press(FakeHost.enter)
        #expect(await field.settle { field.header.contains(Self.windowChip) }, "the chip: \(field.header)")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
        await field.wait(0.5)
        #expect(field.model.requests.isEmpty, "sent with the key that brought the window: \(field.model.requests.map(\.prompt))")
        #expect(field.host.composer.draft == draft, "the draft: \(field.host.composer.draft)")
        let again = { field.noticesSaid.filter { $0.localizedCaseInsensitiveContains("again") } }
        #expect(again().count == 1, "the notice: \(field.noticesSaid)")
        if command.isEmpty {
            #expect(field.host.panel?.rows.isEmpty == false, "One @'s rows are gone: a row was picked")
            #expect(Self.rows(field).first?.contains("Ask AI") == true, "first once read: \(Self.rows(field))")
        }
        field.press(FakeHost.enter)
        #expect(await field.settle { !field.model.requests.isEmpty }, "the second action key sent nothing")
        #expect(Self.sentTheWindow(field), "sent without the window: \(field.model.requests.map(\.prompt))")
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
        #expect(again().count == 1, "the notice again: \(field.noticesSaid)")
        let sent = field.model.requests.first?.prompt
        #expect(sent == pausedSent, "⏎ at once, then ⏎: \(sent ?? "nil"); a pause, then ⏎: \(pausedSent ?? "nil")")
        if command.isEmpty {
            #expect(sent?.contains("summarize this") == true, "the AI wasn't asked the request: \(sent ?? "nil")")
        }
    }

    // MARK: - 17. A 0.5 s pause on "@ summarize this": asked, and the chip shows, without any key

    @Test func point17_pauseOnAPointerThatEndsTheTextShowsTheChip() async {
        let field = Field(Shell(Suite.window), english: true)
        field.type("@summarize this")
        let typed = Date()
        #expect(field.shell.asks == 0, "asked before the pause: \(field.shell.asks)")
        let askedEarly = await field.settle(0.3) { field.shell.asks > 0 }
        #expect(!askedEarly, "asked before 0.5 s")
        #expect(await field.settle { field.header.contains(Self.windowChip) }, "no chip after the pause: \(field.header)")
        let elapsed = Date().timeIntervalSince(typed)
        #expect(elapsed >= 0.45, "the chip after \(elapsed) s")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
        #expect(field.model.requests.isEmpty, "sent without the action key")
        #expect(field.host.composer.draft == "@summarize this", "\(field.host.composer.draft)")
    }

    // MARK: - 18. "@ I know that": never asked

    @Test(arguments: ["", "improve"])
    func point18_iKnowThatNeverAsks(command: String) async {
        let keys: (Field) -> Void = { field in
            if command.isEmpty { field.type("@") } else { field.pick(command) }
            field.type("I know that")
        }
        let today = Self.without(english: true)
        keys(today)
        await today.wait(1.0)
        let todaySent = await today.returnSends()?.prompt

        let field = Field(Shell(Suite.window), english: true)
        keys(field)
        await field.wait(1.0)
        #expect(field.shell.asks == 0, "asked \(field.shell.asks) times")
        let sent = await field.returnSends()?.prompt
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "asked at the action key: \(field.shell.asks)")
        #expect(!field.headersShown.contains(Suite.reading), "\(field.headersShown)")
        #expect(sent == todaySent, "sent now: \(sent ?? "nil"); before: \(todaySent ?? "nil")")
    }
}
