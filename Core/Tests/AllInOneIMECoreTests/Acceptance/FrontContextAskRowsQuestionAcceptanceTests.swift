import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for the two ask rows (spec revision 10) together with release-0.7.8's `@question` conversation
// (spec-question-drafts.md, #290: Ask AI first for free text; what is typed after an answer is the next question),
// written from both specs by a separate agent (AGENTS.md rule 11), with FrontContextAcceptanceTests' stand-ins (the
// on-device model answers "OK", no versions) and FrontContextAskRowsRig.swift's readings R1-R9. How the two are read
// together:
//  Q1. Free text that doesn't point (a sentence in another language too): "Ask AI" first and highlighted (#290, point
//      0), the second row right after it (R10.2: the plain row in its usual place, the second row right after it),
//      then the rows the same keys give where the feature can't act, "Ask AI" taken out (Translate, Improve, …).
//  Q2. Text that points: the second row first and highlighted, "Ask AI" second, then the same rest.
//  Q3. "A conversation that already has an answer": `@question`'s rounds with the latest answer in (`chatRounds`), what
//      is typed then going to the next question (`refineText`). It gets no second row, not even dimmed, and the window
//      is not read for it (the reader neither asked nor run, past the pause and at the key), whatever the words; ⏎ asks
//      the next question and nothing of the window goes with it unless the conversation was opened with the second row.
//  Q4. "Nothing leaves the Mac unless the second row is shown and acted on" (R10.1, R10.6): once the window was read on
//      the device, every other way out of the draft (Esc, →, ⇧⏎, Ask AI and the conversation it opens) sends nothing of
//      it.

@Suite(.serialized, FrontContextOn())
struct FrontContextAskRowsQuestionAcceptanceTests {
    typealias Rig = AskRowsRig
    typealias Suite = FrontContextAcceptanceTests
    typealias Field = FrontContextAcceptanceTests.Field
    typealias Shell = FrontContextAcceptanceTests.Shell
    typealias Request = AskRowsRig.Request

    /// The answer the stand-in model gives.
    static let answer = "OK"

    /// `request` written in a field whose window can be read, and the window read (the second row naming it); the test
    /// stops where there is no second row.
    static func readField(_ request: Request, _ answer: FrontContext? = Suite.window) async throws -> Field {
        let field = Field(Shell(answer), english: request.english)
        request.write(field)
        #expect(field.host.composer.draft == request.draft, "\(field.host.composer.draft)")
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(await field.settle { field.shell.reads == 1 && Rig.comment(field).contains(Rig.windowChip) }, "\(Rig.shown(field))")
        return field
    }

    /// Whether any request the AI got carries the window's text anywhere: its instructions, the earlier rounds it
    /// carries (`examples`) or its prompt.
    static func sentTheWindowAnywhere(_ field: Field) -> Bool {
        field.model.requests.contains { request in
            ([request.instructions, request.prompt] + request.examples.flatMap { [$0.prompt, $0.response] })
                .contains { $0.contains(Suite.marker) }
        }
    }

    /// Whether the conversation is up with an answer in for each of `rounds` rounds.
    static func answered(_ field: Field, rounds: Int) -> Bool {
        let composer = field.host.composer
        return composer.isQuestionChat && composer.chatRounds.count == rounds
            && composer.chatRounds.allSatisfy { $0.answer.contains(answer) }
    }

    // MARK: - Q1. Free text: Ask AI first, the second row second

    /// "@总结下", a sentence in another language ("@thank you for the gift": English with Chinese the first input
    /// language, which had Translate first before #290) and a question: "Ask AI" first and highlighted, the second row
    /// right after it, as typed and once the window is read; then the usual rows. ⏎ asks the AI the typed words only, and
    /// that opens the conversation.
    @Test(arguments: [Request("", "总结下", pinyin: "zongjiexia"), Request("", "thank you for the gift"),
                      Request("", "how do I return a parcel")])
    func q1_freeTextHasAskAIFirstAndTheSecondRowRightAfterIt(request: Request) async throws {
        let today = await Rig.today(request)
        #expect(today.rows.first == Rig.plain && today.highlighted == Rig.plain, "the premise (#290): \(today.rows)")
        let field = Field(Shell(Suite.window), english: request.english)
        request.write(field)
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(Array(Rig.texts(field).prefix(2)) == [Rig.plain, Rig.second], "as typed: \(Rig.shown(field))")
        #expect(Rig.highlighted(field) == Rig.plain, "as typed: \(Rig.shown(field))")
        #expect(await field.settle { field.shell.reads == 1 && Rig.comment(field).contains(Rig.windowChip) }, "\(Rig.shown(field))")
        #expect(Array(Rig.texts(field).prefix(2)) == [Rig.plain, Rig.second], "once read: \(Rig.shown(field))")
        #expect(Rig.highlighted(field) == Rig.plain, "once read: \(Rig.shown(field))")
        #expect(Array(Rig.texts(field).dropFirst(2)) == Array(today.rows.dropFirst()), "the rest: \(Rig.texts(field)); usual: \(today.rows)")
        let sent = await field.returnSends()?.prompt
        #expect(sent != nil && sent == today.sent, "now: \(sent ?? "nil"); usual: \(today.sent ?? "nil")")
        #expect(!Self.sentTheWindowAnywhere(field), "the window went: \(field.model.requests)")
        #expect(await field.settle { Self.answered(field, rounds: 1) }, "Ask AI opened no conversation")
    }

    // MARK: - Q2. Text that points: the second row first, Ask AI second

    /// "@总结这个" and "@what does this page say about revenue" (revision 4's case: it points as typed, no pause
    /// needed): the second row first and highlighted, "Ask AI" second, then the usual rows without Ask AI. ↓ then ⏎:
    /// Ask AI asks the typed words only, as without the feature.
    @Test(arguments: [Request("", "总结这个", pinyin: "zongjiezhege"), Request("", "what does this page say about revenue")])
    func q2_pointingTextHasTheSecondRowFirstAndAskAISecond(request: Request) async throws {
        let today = await Rig.today(request, row: Rig.plain)
        let field = try await Self.readField(request)
        #expect(Array(Rig.texts(field).prefix(2)) == [Rig.second, Rig.plain], "\(Rig.shown(field))")
        #expect(Rig.highlighted(field) == Rig.second, "\(Rig.shown(field))")
        let usual = today.rows.filter { $0 != Rig.plain }
        #expect(Array(Rig.texts(field).dropFirst(2)) == usual, "the rest: \(Rig.texts(field)); usual: \(today.rows)")
        field.press(FakeHost.down)
        #expect(Rig.highlighted(field) == Rig.plain, "↓: \(Rig.shown(field))")
        let sent = await field.returnSends()?.prompt
        #expect(sent != nil && sent == today.sent, "Ask AI: \(sent ?? "nil"); without the feature: \(today.sent ?? "nil")")
        #expect(!Rig.sentTheWindow(field), "the window went: \(Rig.prompts(field))")
    }

    // MARK: - Q3. A conversation with an answer in: no second row, nothing read

    struct Turn: Sendable, CustomTestStringConvertible {
        var opener: Request
        var next: String
        var pinyin: String?
        var testDescription: String { "\(opener.draft) → \(next)" }
    }

    /// Next questions that point ("总结这个", "这个", "what does this page say about revenue") and one that doesn't,
    /// after One @'s Ask AI and after `@question`.
    static let turns = [
        Turn(opener: Request("", "总结下", pinyin: "zongjiexia"), next: "总结这个", pinyin: "zongjiezhege"),
        Turn(opener: Request("question", "总结下", pinyin: "zongjiexia"), next: "这个", pinyin: "zhege"),
        Turn(opener: Request("", "how do I return a parcel"), next: "what does this page say about revenue"),
        Turn(opener: Request("question", "how do I return a parcel"), next: "make it shorter"),
    ]

    /// The draft read (its second row naming the window), Ask AI picked, the answer in; then the next question typed and
    /// a pause: no panel since the answer shows the second row, "Reading…" or "Can't read this app", the reader neither
    /// asked nor run again; ⏎ asks the next question, nothing of the window in either request.
    @Test(arguments: turns)
    func q3_anAnsweredConversationOffersNoSecondRowAndReadsNothing(turn: Turn) async throws {
        let field = try await Self.readField(turn.opener)
        try #require(Rig.highlighted(field) == Rig.plain, "Ask AI not first: \(Rig.shown(field))")
        field.press(FakeHost.enter)
        try #require(await field.settle { Self.answered(field, rounds: 1) }, "no answer in: \(Rig.shown(field))")
        let (asks, reads, shown) = (field.shell.asks, field.shell.reads, Rig.panels(field).count)
        if let pinyin = turn.pinyin { field.write(pinyin: pinyin) } else { field.type(turn.next) }
        #expect(field.host.composer.refineText == turn.next, "the next question: \(field.host.composer.refineText)")
        await field.wait(1.0)  // past the typing pause and a read
        let since = Rig.panels(field).dropFirst(shown)
        #expect(!since.contains { Rig.texts($0).contains(Rig.second) }, "a second row in the conversation: \(Rig.shown(field))")
        #expect(!since.contains { panel in [Rig.reading, Rig.cantRead].contains { Suite.text(of: panel).contains($0) } },
                "the window spoken of in the conversation: \(since.map(Suite.text(of:)))")
        #expect(field.shell.asks == asks && field.shell.reads == reads, "asked \(field.shell.asks), read \(field.shell.reads)")
        field.press(FakeHost.enter)
        #expect(await field.settle { Self.answered(field, rounds: 2) }, "⏎ didn't ask the next question: \(Rig.prompts(field))")
        await field.wait(Rig.quiet)
        #expect(field.model.requests.count == 2, "\(field.model.requests.count) requests")
        #expect(field.model.requests.last?.prompt.contains(turn.next) == true, "\(Rig.prompts(field))")
        #expect(!Self.sentTheWindowAnywhere(field), "the window went: \(field.model.requests)")
        #expect(field.shell.asks == asks && field.shell.reads == reads, "at the key: asked \(field.shell.asks), read \(field.shell.reads)")
    }

    /// Nothing readable for the draft (its second row dimmed), Ask AI picked: the conversation that follows offers no
    /// second row, says nothing of the window, and doesn't read it again for a next question that points.
    @Test func q3_afterNothingReadableTheConversationReadsNothingAndSaysNothingOfIt() async throws {
        let field = Field(Shell(nil))
        Request("", "总结下", pinyin: "zongjiexia").write(field)
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(await field.settle { Rig.comment(field).contains(Rig.cantRead) }, "\(Rig.shown(field))")
        Rig.move(field, to: try #require(Rig.plainIndex(field)))
        field.press(FakeHost.enter)
        try #require(await field.settle { Self.answered(field, rounds: 1) }, "no answer in: \(Rig.shown(field))")
        let (asks, shown) = (field.shell.asks, Rig.panels(field).count)
        field.write(pinyin: "zongjiezhege")
        await field.wait(1.0)
        let since = Rig.panels(field).dropFirst(shown)
        #expect(!since.contains { Rig.texts($0).contains(Rig.second) }, "a second row in the conversation: \(Rig.shown(field))")
        #expect(!since.contains { Suite.text(of: $0).contains(Rig.cantRead) }, "\(since.map(Suite.text(of:)))")
        #expect(field.shell.asks == asks, "asked \(field.shell.asks) times")
        field.press(FakeHost.enter)
        #expect(await field.settle { Self.answered(field, rounds: 2) }, "⏎ didn't ask the next question: \(Rig.prompts(field))")
        #expect(field.shell.asks == asks, "at the key: asked \(field.shell.asks) times")
        #expect(!Self.sentTheWindowAnywhere(field), "the window went: \(field.model.requests)")
    }

    /// The conversation opened with the second row ("@总结这个", ⏎): its first request carries the window, read once.
    /// The next question, pointing or not, gets no second row, and the window is not read again for it.
    @Test(arguments: [("总结下", "zongjiexia"), ("这个", "zhege")])
    func q3_aConversationOpenedWithTheWindowDoesNotReadItAgain(next: String, pinyin: String) async throws {
        let field = try await Self.readField(Request("", "总结这个", pinyin: "zongjiezhege"))
        try #require(Rig.highlighted(field) == Rig.second, "\(Rig.shown(field))")
        field.press(FakeHost.enter)
        try #require(await field.settle { Self.answered(field, rounds: 1) }, "no answer in: \(Rig.shown(field))")
        #expect(Rig.sentTheWindow(field), "the second row sent without the window: \(Rig.prompts(field))")
        let shown = Rig.panels(field).count
        field.write(pinyin: pinyin)
        await field.wait(1.0)
        #expect(!Rig.panels(field).dropFirst(shown).contains { Rig.texts($0).contains(Rig.second) },
                "a second row in the conversation: \(Rig.shown(field))")
        #expect(field.shell.asks == 1 && field.shell.reads == 1, "asked \(field.shell.asks), read \(field.shell.reads)")
        field.press(FakeHost.enter)
        #expect(await field.settle { Self.answered(field, rounds: 2) }, "⏎ didn't ask the next question: \(Rig.prompts(field))")
        #expect(field.model.requests.last?.prompt.contains(next) == true, "\(Rig.prompts(field))")
        #expect(field.shell.asks == 1 && field.shell.reads == 1, "at the key: asked \(field.shell.asks), read \(field.shell.reads)")
    }

    // MARK: - Q4. The window read, the draft left another way: nothing sent

    static let exits = ["Esc", "→", "⇧⏎"]

    /// "@总结下" and "@总结这个" read (the second row naming the window, first for the second), then the draft left as
    /// typed: no request at all, and nothing of the window put in the field.
    @Test(arguments: exits, [false, true])
    func q4_theWindowReadThenTheDraftLeftAsTypedSendsNothing(exit: String, points: Bool) async throws {
        let request = points ? Request("", "总结这个", pinyin: "zongjiezhege") : Request("", "总结下", pinyin: "zongjiexia")
        let field = try await Self.readField(request)
        switch exit {
        case "Esc": field.press(FakeHost.escape)
        case "→": field.press(FakeHost.right)
        default: field.press(KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .shift))
        }
        #expect(await Rig.sendsNothing(field), "\(exit): sent \(Rig.prompts(field))")
        #expect(!field.host.document.contains(Suite.marker), "\(exit): the window put in the field: \(field.host.document)")
        #expect(field.shell.reads == 1, "\(exit): read \(field.shell.reads) times")
    }
}
