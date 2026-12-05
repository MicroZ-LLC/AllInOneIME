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
//     chip that names what was read ("Slack: conversation, 3 messages"), not only "Reading…". Whether the held key then
//     sends by itself or the next key does, the spec leaves open; both are taken.

@Suite(.serialized)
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
    static func expectAsBeforeTheFeature(_ request: Request, sourceLocation: SourceLocation = #_sourceLocation) {
        let today = Follows.without(english: request.english)
        request.write(today)
        today.wait(0.8)
        let todaySent = today.returnSends(timeout: 3)?.prompt

        let field = Field(Shell(Suite.window), english: request.english)
        request.write(field)
        #expect(field.host.composer.draft == request.draft, "\(field.host.composer.draft)", sourceLocation: sourceLocation)
        field.wait(0.8)
        #expect(field.shell.asks == 0, "asked \(field.shell.asks) times", sourceLocation: sourceLocation)
        let sent = field.returnSends(timeout: 3)?.prompt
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
    func point19_aSentenceWithAPointerIsTranslatedAsTyped(request: Request) {
        Self.expectAsBeforeTheFeature(request)
    }

    /// Revision 5: One @'s Translate row points only by the same rule. "@这个怎么卖" may read the window for Ask AI (a
    /// frame); the Translate row, picked with ↓, translates the typed sentence, as before the feature.
    @Test func revision5_oneAtTranslateRowTranslatesTheSentenceAsTyped() {
        func translateRow(_ field: Field) -> String? {
            field.type("@")
            field.write(pinyin: "zhegezenmemai")
            field.wait(0.8)
            guard let panel = field.host.panel, let row = panel.rows.firstIndex(where: { $0.comment == "@translate" }) else {
                return nil
            }
            let from = panel.highlighted ?? 0
            for _ in 0..<abs(row - from) { field.press(row > from ? FakeHost.down : FakeHost.up) }
            return field.returnSends()?.prompt
        }
        let today = Follows.without()
        let todaySent = translateRow(today)
        #expect(todaySent != nil, "the premise: no Translate row in One @ before the feature: \(Follows.rows(today))")
        let field = Field(Shell(Suite.window))
        let sent = translateRow(field)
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
    func point20_thePointerAloneTranslatesTheWindow(worked: Worked) {
        let field = Field(Shell(worked.context), english: worked.request.english)
        worked.request.write(field)
        #expect(field.host.composer.draft == worked.request.draft, "\(field.host.composer.draft)")
        #expect(field.settle(3) { field.header.contains(worked.chip) }, "the chip: \(field.header)")
        let prompt = field.returnSends()?.prompt ?? ""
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
        Request("", "the temperature is above 30 degrees"),
        Request("translate", "需要三个月以上", pinyin: "xuyaosangeyueyishang"),
    ]

    @Test(arguments: places)
    func point21_aLocationWordAsAPlaceNeverAsks(request: Request) {
        Self.expectAsBeforeTheFeature(request)
    }

    static let above: [Request] = [
        Request("", "总结上面", pinyin: "zongjieshangmian"),
        Request("", "summarize the message above"),
    ]

    @Test(arguments: above)
    func point21_aLocationWordForWhatIsAboveAsks(request: Request) {
        let field = Field(Shell(Suite.window), english: request.english)
        request.write(field)
        #expect(field.host.composer.draft == request.draft, "\(field.host.composer.draft)")
        #expect(field.settle(3) { field.header.contains(Follows.windowChip) }, "the chip: \(field.header)")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
        let sent = field.returnSends()?.prompt
        #expect(Follows.sentTheWindow(field), "the window didn't go: \(sent ?? "nil")")
    }

    /// Revision 5 (from this agent's round 2): "他说的" as the whole request (@translate: the window is what is worked on)
    /// and after a request verb (One @: asked); the 的 that belongs to the pointer isn't stripped.
    @Test func revision5_heSaidAsTheWholeRequestAndAfterAVerb() {
        let translate = Field(Shell(Suite.window))
        translate.pick("translate")
        translate.write(pinyin: "tashuode")
        #expect(translate.host.composer.draft == "@translate 他说的", "\(translate.host.composer.draft)")
        #expect(translate.settle(3) { translate.header.contains(Follows.windowChip) }, "the chip: \(translate.header)")
        let prompt = translate.returnSends()?.prompt ?? ""
        #expect(prompt.contains("Bread \(Suite.marker)"), "the window's text isn't what is translated: \(prompt)")
        #expect(!prompt.contains("他说的"), "the pointer was sent as text: \(prompt)")

        let oneAt = Field(Shell(Suite.window))
        oneAt.type("@")
        oneAt.write(pinyin: "zongjietashuode")
        #expect(oneAt.host.composer.draft == "@总结他说的", "\(oneAt.host.composer.draft)")
        #expect(oneAt.settle(3) { oneAt.header.contains(Follows.windowChip) }, "the chip: \(oneAt.header)")
        #expect(oneAt.shell.asks == 1, "asked \(oneAt.shell.asks) times")
        _ = oneAt.returnSends()
        #expect(Follows.sentTheWindow(oneAt), "the window didn't go")
    }

    // MARK: - 23. ⌘R on a saved question with a pointer: never asked

    @Test(arguments: ["what does this page say", "总结这个"])
    func point23_askingASavedQuestionAgainNeverReadsTheWindow(question: String) {
        let answer = "It says hello."
        let history = QuestionHistory(entries: [QuestionHistory.Entry(question: question, answer: answer,
                                                                      date: Date(timeIntervalSince1970: 1))])
        let field = Field(Shell(Suite.window), english: true, history: history)
        field.pick("question")
        field.type("1")
        field.wait(0.8)
        let shown = field.host.panel.map(Suite.text(of:)) ?? ""
        #expect(field.host.composer.showsSavedAnswer && shown.contains(answer), "the premise: the saved answer: \(shown)")
        #expect(field.shell.asks == 0, "asked when the saved question was picked: \(field.shell.asks)")
        field.press(Self.commandR)
        #expect(field.settle { !field.model.requests.isEmpty }, "⌘R asked nothing")
        field.wait(0.8)
        let prompt = field.model.requests.first?.prompt ?? ""
        #expect(prompt.contains(question), "not the saved question: \(prompt)")
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "asked \(field.shell.asks), read \(field.shell.reads)")
        #expect(!field.headersShown.contains(Suite.reading) && !field.headersShown.contains(Follows.windowChip),
                "a chip: \(field.headersShown)")
        #expect(!Follows.sentTheWindow(field), "the window went: \(prompt)")
    }

    // MARK: - Revision 5: the held action key sends only after the named chip was shown

    /// Point 6's way: the window is being read when the action key comes, the key is held. Nothing reaches the model
    /// before the chip that names what was read has shown (reading M); then the request goes with the window, once.
    @Test(arguments: [Request("question", "这个是什么意思", pinyin: "zhegeshishenmeyisi"), Request("translate", "这个", pinyin: "zhege")])
    func revision5_heldActionKeySendsOnlyAfterTheNamedChipWasShown(request: Request) {
        let field = Field(Shell(Suite.conversation, held: true))
        defer { field.shell.letGo(2) }
        request.write(field)
        #expect(field.settle { field.shell.reads == 1 }, "not read")
        #expect(field.header.contains(Suite.reading), "\(field.header)")
        field.press(FakeHost.enter)
        field.wait(0.5)
        #expect(field.model.requests.isEmpty, "sent while \"Reading…\" showed: \(field.model.requests.map(\.prompt))")
        field.shell.letGo()
        var chipShownWhenSent: Bool?
        let sentByItself = field.settle(3) {
            guard !field.model.requests.isEmpty else { return false }
            chipShownWhenSent = field.headersShown.contains(Self.conversationChip)
            return true
        }
        if !sentByItself {
            #expect(field.header.contains(Self.conversationChip), "after the read: neither sent nor the chip: \(field.header)")
            field.press(FakeHost.enter)
            #expect(field.settle { !field.model.requests.isEmpty }, "the next action key sent nothing")
        }
        #expect(chipShownWhenSent != false,
                "sent with the window before its chip was shown; headers shown: \(field.headersShown)")
        let prompt = field.model.requests.first?.prompt ?? ""
        #expect(prompt.contains(Suite.marker), "sent without the window: \(prompt)")
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
    }

    /// The hold path of Revision 3: the action key that first made the text point only brings the window; another action
    /// key while "Reading…" shows sends nothing, neither then nor once the window is read; the key after the chip sends.
    @Test(arguments: ["", "question"])
    func revision5_actionKeyDuringReadingInTheHoldPathDoesNotSend(command: String) {
        let field = Field(Shell(Suite.window, held: true), english: true)
        defer { field.shell.letGo(2) }
        if command.isEmpty { field.type("@") } else { field.pick(command) }
        field.type("summarize this")
        field.press(FakeHost.enter)
        #expect(field.settle(3) { field.shell.reads == 1 && field.header.contains(Suite.reading) }, "not read: \(field.header)")
        field.press(FakeHost.enter)
        field.wait(0.5)
        #expect(field.model.requests.isEmpty, "the key during \"Reading…\" sent: \(field.model.requests.map(\.prompt))")
        field.shell.letGo()
        #expect(field.settle(3) { field.header.contains(Follows.windowChip) }, "the chip: \(field.header)")
        field.wait(0.5)
        #expect(field.model.requests.isEmpty, "the key during \"Reading…\" sent once read: \(field.model.requests.map(\.prompt))")
        field.press(FakeHost.enter)
        #expect(field.settle { !field.model.requests.isEmpty }, "the key after the chip sent nothing")
        #expect(Follows.sentTheWindow(field), "sent without the window: \(field.model.requests.map(\.prompt))")
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
    }
}
