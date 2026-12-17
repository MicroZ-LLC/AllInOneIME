import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for "front context for @" (0.7.7): the spec's points 19-23 and Revision 5's held action key
// (2026-12-04, after the second review), written from the spec by a separate agent (AGENTS.md rule 11), through a field's
// session with FrontContextAcceptanceTests' stand-ins. Its readings A-F and FrontContextFollowsTextAcceptanceTests' G-I
// hold; besides:
//  J. "Never asked; the typed sentence is translated": after a pause (0.8 s, past the spec's 0.5 s) that would have
//     shown a chip had the text pointed, the shell was never asked and the request is the one the same keys give where
//     the switch is off.
//  K. "The window is the text worked on": its text is in the request, the pointer's words aren't, and the language an
//     instruction names is.
//  L. "A saved question": one round kept in the recent questions (`SessionServices.loadQuestionHistory`), picked by its
//     number in @question's list (its answer shown); ⌘R asks it again.
//  M. "Sends only after the named chip was shown": when a request first reaches the model, a panel has already shown the
//     chip that names what was read ("Slack: conversation, 3 messages"), not only "Reading…". Revision 6 settles what
//     Revision 5 left open: the held key never sends by itself; the next key does.
// Revision 10 (0.7.8): One @ and `@question` read the window on the device after a typing pause whatever the words, show
// no chip, and let the words choose only which of the two ask rows is first; one key sends. Their cases here were
// rewritten to it (FrontContextAskRowsRig.swift's readings R1-R9); `@translate` and `@improve` keep revisions 1-7.

@Suite(.serialized, FrontContextOn())
struct FrontContextRevision5AcceptanceTests {
    typealias Suite = FrontContextAcceptanceTests
    typealias Field = FrontContextAcceptanceTests.Field
    typealias Shell = FrontContextAcceptanceTests.Shell
    typealias Follows = FrontContextFollowsTextAcceptanceTests

    static let commandR = KeyEvent(keyCode: 0x0F, characters: "r", charactersIgnoringModifiers: "r", modifiers: .command)
    static let conversationChip = "Slack: conversation, 3 messages"
    static let japanese = ["Japanese", "日本語", "日语"]

    /// A request as the keys write it: a command picked ("" for One @'s "@"), then the text, as pinyin (then Space) or
    /// English letters with the input on English.
    struct Request: Sendable, CustomTestStringConvertible {
        var command: String
        var text: String
        var pinyin: String?

        init(_ command: String, _ text: String, pinyin: String? = nil) {
            (self.command, self.text, self.pinyin) = (command, text, pinyin)
        }

        var english: Bool { pinyin == nil }
        var draft: String { (command.isEmpty ? "@" : "@\(command) ") + text }
        var testDescription: String { draft }

        func write(_ field: Field) {
            if command.isEmpty { field.type("@") } else { field.pick(command) }
            if let pinyin { field.write(pinyin: pinyin) } else { field.type(text) }
        }
    }

    /// The same keys, then a pause and ⏎, here and where the switch is off: the shell never asked, no chip, the same
    /// request, nothing of the window in it.
    static func expectAsBeforeTheFeature(_ request: Request, sourceLocation: SourceLocation = #_sourceLocation) async {
        let today = Follows.without(english: request.english)
        request.write(today)
        await today.wait(0.8)
        let todaySent = await today.returnSends()?.prompt

        let field = Field(Shell(Suite.window), english: request.english)
        request.write(field)
        #expect(field.host.composer.draft == request.draft, "\(field.host.composer.draft)", sourceLocation: sourceLocation)
        await field.wait(0.8)
        #expect(field.shell.asks == 0, "asked \(field.shell.asks) times", sourceLocation: sourceLocation)
        let sent = await field.returnSends()?.prompt
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "asked \(field.shell.asks), read \(field.shell.reads)",
                sourceLocation: sourceLocation)
        #expect(!field.headersShown.contains(Suite.reading) && !field.headersShown.contains(Follows.windowChip),
                "a chip: \(field.headersShown)", sourceLocation: sourceLocation)
        #expect(sent != nil, "the request wasn't sent", sourceLocation: sourceLocation)
        #expect(sent == todaySent, "now: \(sent ?? "nil"); without the feature: \(todaySent ?? "nil")", sourceLocation: sourceLocation)
        #expect(!Follows.sentTheWindow(field), "the window went: \(sent ?? "")", sourceLocation: sourceLocation)
        if !request.command.isEmpty {
            #expect(sent?.contains(request.text) == true, "the typed sentence isn't what is worked on: \(sent ?? "nil")",
                    sourceLocation: sourceLocation)
        }
    }

    // MARK: - 19. @translate on a sentence with a pointer in it: never asked, the sentence translated

    static let sentences: [Request] = [
        Request("translate", "这个怎么卖", pinyin: "zhegezenmemai"),
        Request("translate", "我很喜欢这个", pinyin: "wohenxihuanzhege"),
        Request("translate", "I love this"),
        Request("translate", "This page is under construction"),
        Request("translate", "what does this mean"),
        // @improve, the other command that works on the text (Revision 5).
        Request("improve", "I love this"),
        Request("improve", "这个怎么卖", pinyin: "zhegezenmemai"),
    ]

    @Test(arguments: sentences)
    func point19_aSentenceWithAPointerIsTranslatedAsTyped(request: Request) async {
        await Self.expectAsBeforeTheFeature(request)
    }

    /// Revision 5: One @'s Translate row points only by the same rule. "@这个怎么卖" may read the window for Ask AI (a
    /// frame); the Translate row, picked with ↓, translates the typed sentence, as before the feature.
    @Test func revision5_oneAtTranslateRowTranslatesTheSentenceAsTyped() async {
        func translateRow(_ field: Field) async -> String? {
            field.type("@")
            field.write(pinyin: "zhegezenmemai")
            await field.wait(0.8)
            guard let panel = field.host.panel, let row = panel.rows.firstIndex(where: { $0.comment == "@translate" }) else {
                return nil
            }
            let from = panel.highlighted ?? 0
            for _ in 0..<abs(row - from) { field.press(row > from ? FakeHost.down : FakeHost.up) }
            return await field.returnSends()?.prompt
        }
        let today = Follows.without()
        let todaySent = await translateRow(today)
        #expect(todaySent != nil, "the premise: no Translate row in One @ before the feature: \(Follows.rows(today))")
        let field = Field(Shell(Suite.window))
        let sent = await translateRow(field)
        #expect(sent != nil, "no Translate row: \(Follows.rows(field))")
        #expect(sent == todaySent, "now: \(sent ?? "nil"); without the feature: \(todaySent ?? "nil")")
        #expect(!Follows.sentTheWindow(field), "the window was translated: \(sent ?? "")")
    }

    // MARK: - 20. @translate with only the pointer (or "into <language>", or an instruction): the window worked on

    struct Worked: Sendable, CustomTestStringConvertible {
        var request: Request
        var context: FrontContext
        var chip: String
        /// A line of the window's text.
        var line: String
        var pointer: String
        var language: [String]
        var testDescription: String { request.draft }
    }

    static let worked: [Worked] = [
        Worked(request: Request("translate", "这个", pinyin: "zhege"), context: Suite.window, chip: Follows.windowChip,
               line: "Bread \(Suite.marker)", pointer: "这个", language: []),
        Worked(request: Request("translate", "this page into Japanese"), context: Suite.page, chip: "Page: Quarterly results",
               line: "Revenue rose 4% (\(Suite.marker))", pointer: "this page", language: japanese),
        Worked(request: Request("translate", "上面的，翻成日语", pinyin: "shangmiandefanchengriyu"), context: Suite.window,
               chip: Follows.windowChip, line: "Bread \(Suite.marker)", pointer: "上面", language: japanese),
        Worked(request: Request("translate", "把这个翻成日语", pinyin: "bazhegefanchengriyu"), context: Suite.window,
               chip: Follows.windowChip, line: "Bread \(Suite.marker)", pointer: "这个", language: japanese),
    ]

    @Test(arguments: worked)
    func point20_thePointerAloneTranslatesTheWindow(worked: Worked) async {
        let field = Field(Shell(worked.context), english: worked.request.english)
        worked.request.write(field)
        #expect(field.host.composer.draft == worked.request.draft, "\(field.host.composer.draft)")
        #expect(await field.settle { field.header.contains(worked.chip) }, "the chip: \(field.header)")
        let prompt = await field.returnSends()?.prompt ?? ""
        #expect(prompt.contains(worked.line), "the window's text isn't what is translated: \(prompt)")
        #expect(!prompt.contains(worked.pointer), "the pointer was sent as text: \(prompt)")
        if !worked.language.isEmpty {
            #expect(worked.language.contains { prompt.contains($0) }, "the instruction (Japanese) is lost: \(prompt)")
        }
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
    }

    // MARK: - 21. Location words: a place in a sentence never asks; what is above does

    static let places: [Request] = [
        Request("translate", "书在桌子上面", pinyin: "shuzaizhuozishangmian"),
        Request("translate", "需要三个月以上", pinyin: "xuyaosangeyueyishang"),
    ]

    /// `@translate` (revisions 1-7); One @'s case is `point21_aLocationWordAsAPlaceKeepsOneAtsUsualOrder`.
    @Test(arguments: places)
    func point21_aLocationWordAsAPlaceNeverAsks(request: Request) async {
        await Self.expectAsBeforeTheFeature(request)
    }

    /// Rewritten (revision 10) from One @'s case of the test above (was: never asked): "the temperature is above 30
    /// degrees" doesn't point: the usual order, the window read on the device but never sent, ⏎ as without the feature.
    @Test func point21_aLocationWordAsAPlaceKeepsOneAtsUsualOrder() async {
        await AskRowsRig.expectUsualOrder(Request("", "the temperature is above 30 degrees"))
    }

    static let above: [Request] = [
        Request("", "总结上面", pinyin: "zongjieshangmian"),
        Request("", "summarize the message above"),
    ]

    /// Rewritten (revision 10; was: the chip in the header, then ⏎): what is above points: the second row first and
    /// highlighted, naming the window; one ⏎ sends it.
    @Test(arguments: above)
    func point21_aLocationWordForWhatIsAbovePutsTheSecondRowFirst(request: Request) async {
        await AskRowsRig.expectSecondFirstAndSent(request)
    }

    /// Revision 5 (from this agent's round 2): "他说的" as the whole request (@translate: the window is what is worked on,
    /// revisions 1-7) and after a request verb (One @, rewritten to revision 10: the second row first, one ⏎ sends the
    /// window); the 的 that belongs to the pointer isn't stripped.
    @Test func revision5_heSaidAsTheWholeRequestAndAfterAVerb() async {
        let translate = Field(Shell(Suite.window))
        translate.pick("translate")
        translate.write(pinyin: "tashuode")
        #expect(translate.host.composer.draft == "@translate 他说的", "\(translate.host.composer.draft)")
        #expect(await translate.settle { translate.header.contains(Follows.windowChip) }, "the chip: \(translate.header)")
        let prompt = await translate.returnSends()?.prompt ?? ""
        #expect(prompt.contains("Bread \(Suite.marker)"), "the window's text isn't what is translated: \(prompt)")
        #expect(!prompt.contains("他说的"), "the pointer was sent as text: \(prompt)")

        await AskRowsRig.expectSecondFirstAndSent(Request("", "总结他说的", pinyin: "zongjietashuode"))
    }

    // MARK: - 23. ⌘R on a saved question with a pointer: never asked

    @Test(arguments: ["what does this page say", "总结这个"])
    func point23_askingASavedQuestionAgainNeverReadsTheWindow(question: String) async {
        let answer = "It says hello."
        let history = QuestionHistory(entries: [QuestionHistory.Entry(question: question, answer: answer,
                                                                      date: Date(timeIntervalSince1970: 1))])
        let field = Field(Shell(Suite.window), english: true, history: history)
        field.pick("question")
        field.type("1")
        await field.wait(0.8)
        await field.settle { field.host.composer.showsSavedAnswer }
        let shown = field.host.panel.map(Suite.text(of:)) ?? ""
        #expect(field.host.composer.showsSavedAnswer && shown.contains(answer), "the premise: the saved answer: \(shown)")
        #expect(field.shell.asks == 0, "asked when the saved question was picked: \(field.shell.asks)")
        field.press(Self.commandR)
        #expect(await field.settle { !field.model.requests.isEmpty }, "⌘R asked nothing")
        await field.wait(0.8)
        let prompt = field.model.requests.first?.prompt ?? ""
        #expect(prompt.contains(question), "not the saved question: \(prompt)")
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "asked \(field.shell.asks), read \(field.shell.reads)")
        #expect(!field.headersShown.contains(Suite.reading) && !field.headersShown.contains(Follows.windowChip),
                "a chip: \(field.headersShown)")
        #expect(!Follows.sentTheWindow(field), "the window went: \(prompt)")
    }

    // MARK: - Revision 5: the held action key sends only after the named chip was shown

    /// Point 6's way: the window is being read when the action key comes, the key is held. Nothing reaches the model
    /// before the chip that names what was read has shown (reading M), nor by the held key at all (Revision 6); the next
    /// key sends the request with the window, once. `@translate` (revisions 1-7); `@question`'s case, rewritten to
    /// revision 10 (the held key sends once read, no second key), is FrontContextRevision6AcceptanceTests'
    /// `point27_questionReturnWhileReadingSendsOnceRead`.
    @Test(arguments: [Request("translate", "这个", pinyin: "zhege")])
    func revision5_heldActionKeySendsOnlyAfterTheNamedChipWasShown(request: Request) async {
        let field = Field(Shell(Suite.conversation, held: true))
        defer { field.shell.letGo(2) }
        request.write(field)
        #expect(await field.settle { field.shell.reads == 1 }, "not read")
        #expect(field.header.contains(Suite.reading), "\(field.header)")
        field.press(FakeHost.enter)
        await field.wait(0.5)
        #expect(field.model.requests.isEmpty, "sent while \"Reading…\" showed: \(field.model.requests.map(\.prompt))")
        field.shell.letGo()
        #expect(await field.settle { field.header.contains(Self.conversationChip) }, "after the read, no chip: \(field.header)")
        await field.wait(0.5)
        #expect(field.model.requests.isEmpty, "the held key sent by itself once read: \(field.model.requests.map(\.prompt))")
        field.press(FakeHost.enter)
        #expect(await field.settle { !field.model.requests.isEmpty }, "the next action key sent nothing")
        let prompt = field.model.requests.first?.prompt ?? ""
        #expect(prompt.contains(Suite.marker), "sent without the window: \(prompt)")
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
    }

    /// Rewritten (revision 10; was revision 3's hold path: the key that made the text point brought the window, another
    /// key while "Reading…" showed sent nothing, the key after the chip sent). Now one key: "summarize this", a pause (the
    /// second row first), ⏎ while "Reading…" shows is held, and a second ⏎ meanwhile sends nothing more: once read,
    /// exactly one request goes, with the window. One @ and `@question`.
    @Test(arguments: ["", "question"])
    func revision5_actionKeyDuringReadingInTheHoldPathDoesNotSend(command: String) async throws {
        typealias Rig = AskRowsRig
        let field = Field(Shell(Suite.window, held: true), english: true)
        defer { field.shell.letGo(2) }
        Request(command, "summarize this").write(field)
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(await field.settle { field.shell.reads == 1 && Rig.secondIndex(field) == 0 && Rig.comment(field).contains(Suite.reading) },
                "not read: \(Rig.shown(field))")
        field.press(FakeHost.enter)
        await field.wait(0.3)
        field.press(FakeHost.enter)
        await field.wait(0.5)
        #expect(field.model.requests.isEmpty, "a key during \"Reading…\" sent: \(Rig.prompts(field))")
        field.shell.letGo()
        #expect(await field.settle { !field.model.requests.isEmpty }, "the held key sent nothing once read")
        await field.wait(0.5)
        #expect(Follows.sentTheWindow(field), "sent without the window: \(Rig.prompts(field))")
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
    }
}
