import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for the two ask rows (spec revision 10, 0.7.8): the owner's own cases ("@ 总结下", "@ 总结下这个", a
// window with nothing readable) and where the second row is never offered (R10.5, R10.7), written from the spec by a
// separate agent (AGENTS.md rule 11). Through a field's session with FrontContextAcceptanceTests' stand-ins; the panel
// read as FrontContextAskRowsRig.swift says (R1-R9). "@ 总结下" is typed as the magic key, then the pinyin and Space
// ("@总结下"), as the other tests of One @ type it.

@Suite(.serialized, FrontContextOn())
struct FrontContextAskRowsOwnerAcceptanceTests {
    typealias Rig = AskRowsRig
    typealias Suite = FrontContextAcceptanceTests
    typealias Field = FrontContextAcceptanceTests.Field
    typealias Shell = FrontContextAcceptanceTests.Shell
    typealias Request = AskRowsRig.Request

    static let summarizeXia = Request("", "总结下", pinyin: "zongjiexia")
    static let summarizeXiaThis = Request("", "总结下这个", pinyin: "zongjiexiazhege")

    /// A field with `request` written and its window read (the second row naming it); the test stops where there is no
    /// second row.
    static func readField(_ request: Request, _ answer: FrontContext? = Suite.window, chip: String = Rig.windowChip) async throws -> Field {
        let field = Field(Shell(answer), english: request.english)
        request.write(field)
        #expect(field.host.composer.draft == request.draft, "\(field.host.composer.draft)")
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(await field.settle { field.shell.reads == 1 && Rig.comment(field).contains(chip) }, "\(Rig.shown(field))")
        return field
    }

    // MARK: - "@ 总结下" in a readable window: no pointer

    /// The list in its usual order, the second row right after "Ask AI" (问 AI), the highlight where it is without the
    /// feature, the window read once on the device and named in the second row's comment; nothing sent.
    @Test func owner_summarizeXiaKeepsTheUsualOrderWithTheSecondRowRightAfterAskAI() async throws {
        let today = await Rig.today(Self.summarizeXia)
        let field = try await Self.readField(Self.summarizeXia)
        #expect(Rig.withoutSecond(Rig.texts(field)) == today.rows, "now: \(Rig.texts(field)); usual: \(today.rows)")
        let plain = try #require(Rig.plainIndex(field), "no Ask AI row: \(Rig.shown(field))")
        #expect(Rig.secondIndex(field) == plain + 1, "\(Rig.shown(field))")
        #expect(Rig.secondIndex(field) != 0, "the second row first without a pointer: \(Rig.shown(field))")
        #expect(Rig.highlighted(field) == today.highlighted, "highlighted: \(Rig.shown(field)); usual: \(today.highlighted ?? "none")")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
        #expect(field.model.requests.isEmpty, "sent before a key: \(Rig.prompts(field))")
        #expect(!Rig.headerShown(field, Rig.windowChip), "a chip in the header: \(field.headersShown)")
    }

    /// Picking the second row (⏎ on it, Tab, a click, its number) sends at once the request with the window's text.
    @Test(arguments: Rig.Way.allCases)
    func owner_summarizeXiaPickingTheSecondRowSendsTheWindow(way: Rig.Way) async throws {
        let field = try await Self.readField(Self.summarizeXia)
        let row = try #require(Rig.secondIndex(field))
        Rig.pick(field, row: row, by: way)
        let sent = await Rig.sent(field)
        #expect(sent?.contains(Rig.windowLine) == true, "\(way): the window's text didn't go: \(sent ?? "nothing sent")")
        #expect(sent?.contains("总结下") == true, "\(way): the request didn't go: \(sent ?? "nothing sent")")
        await field.wait(0.3)
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
    }

    /// Picking "Ask AI" sends only the typed words: what that row sends without the feature.
    @Test func owner_summarizeXiaPickingAskAISendsOnlyTheTypedWords() async throws {
        let today = await Rig.today(Self.summarizeXia, row: Rig.plain)
        let field = try await Self.readField(Self.summarizeXia)
        Rig.move(field, to: try #require(Rig.plainIndex(field)))
        let sent = await field.returnSends()?.prompt
        #expect(sent != nil, "Ask AI sent nothing")
        #expect(sent == today.sent, "now: \(sent ?? "nil"); without the feature: \(today.sent ?? "nil")")
        #expect(!Rig.sentTheWindow(field), "the window went: \(Rig.prompts(field))")
    }

    /// The rows that never use the window (the usual first rows: Improve, Translate) work on the typed words only, as
    /// without the feature, the window read or not (R10.1: nothing read leaves the Mac unless the second row is picked).
    @Test func owner_summarizeXiaTheOtherRowsNeverTakeTheWindow() async throws {
        let usual = await Rig.today(Self.summarizeXia).rows.filter { $0 != Rig.plain }.prefix(2)
        try #require(!usual.isEmpty, "the premise: no other rows")
        for text in usual {
            let today = await Rig.today(Self.summarizeXia, row: text)
            let field = try await Self.readField(Self.summarizeXia)
            Rig.move(field, to: try #require(Rig.index(of: text, in: field), "no \(text): \(Rig.shown(field))"))
            let sent = await field.returnSends()?.prompt
            #expect(sent == today.sent, "\(text): \(sent ?? "nil"); without the feature: \(today.sent ?? "nil")")
            #expect(!Rig.sentTheWindow(field), "\(text): the window went: \(Rig.prompts(field))")
        }
    }

    // MARK: - "@ 总结下这个": it points

    /// The second row first and highlighted as soon as it is typed (a Chinese pointer at the end counts at once), "Ask
    /// AI" second; one action key sends the request with the window, once.
    @Test func owner_summarizeXiaThisPutsTheSecondRowFirstAndOneKeySends() async throws {
        let field = Field(Shell(Suite.window))
        Self.summarizeXiaThis.write(field)
        #expect(field.host.composer.draft == "@总结下这个", "\(field.host.composer.draft)")
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(Rig.secondIndex(field) == 0 && Rig.plainIndex(field) == 1, "as typed: \(Rig.shown(field))")
        #expect(Rig.highlighted(field) == Rig.second, "as typed: \(Rig.shown(field))")
        #expect(await field.settle { field.shell.reads == 1 && Rig.comment(field).contains(Rig.windowChip) }, "\(Rig.shown(field))")
        #expect(Rig.secondIndex(field) == 0 && Rig.highlighted(field) == Rig.second, "once read: \(Rig.shown(field))")
        let sent = await field.returnSends()?.prompt
        #expect(sent?.contains(Rig.windowLine) == true, "the window's text didn't go: \(sent ?? "nothing sent")")
        #expect(sent?.contains("总结下这个") == true, "the request didn't go: \(sent ?? "nothing sent")")
        await field.wait(0.3)
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
    }

    // MARK: - Nothing readable

    /// The second row stays first (the text points), dimmed with "Can't read this app", the highlight on it; the panel
    /// says to paste a screenshot; its key sends nothing and the draft stays; "Ask AI" (↓) sends the typed words only.
    /// The window isn't read again in the draft. Every kind of nothing readable: no answer, an empty window (WeChat 4), a
    /// title alone, a blank page.
    @Test(arguments: Suite.nothingReadable)
    func owner_nothingReadableDimsTheSecondRowAndAskAIStillWorks(answer: FrontContext?) async throws {
        let today = await Rig.today(Self.summarizeXiaThis, row: Rig.plain)
        let field = try await Self.readField(Self.summarizeXiaThis, answer, chip: Rig.cantRead)
        #expect(Rig.secondIndex(field) == 0 && Rig.plainIndex(field) == 1, "\(Rig.shown(field))")
        #expect(Rig.highlighted(field) == Rig.second, "the highlight moved: \(Rig.shown(field))")
        #expect(Rig.toldCantRead(field), "not told: \(field.noticesSaid); \(Rig.statusLine(field.host.panel))")
        let draft = field.host.composer.draft
        field.press(FakeHost.enter)
        #expect(await Rig.sendsNothing(field), "the dimmed row sent: \(Rig.prompts(field))")
        #expect(field.host.composer.draft == draft, "the draft: \(field.host.composer.draft)")
        #expect(Rig.secondIndex(field) == 0 && Rig.comment(field).contains(Rig.cantRead), "\(Rig.shown(field))")
        Rig.move(field, to: try #require(Rig.plainIndex(field)))
        let sent = await field.returnSends()?.prompt
        #expect(sent == today.sent, "Ask AI: \(sent ?? "nil"); without the feature: \(today.sent ?? "nil")")
        #expect(!Rig.sentTheWindow(field), "the window went: \(Rig.prompts(field))")
        #expect(field.shell.asks == 1 && field.shell.reads == 1, "asked \(field.shell.asks), read \(field.shell.reads)")
    }

    // MARK: - R10.5: never offered, never read

    static let barred = ["the switch off", "secure input", "a password field", "a field that can't be told from a password field",
                         "a password manager", "a terminal", "an app with No AI", "no reader"]

    static func barredField(_ barred: String) -> Field {
        switch barred {
        case "the switch off": return Field(Shell(Suite.window), config: Suite.config(switchOn: false))
        case "a password field": return Field(Shell(Suite.window)) { $0.passwordField = true }
        case "a field that can't be told from a password field": return Field(Shell(Suite.window)) { $0.cannotTellPasswordField = true }
        case "a password manager": return Field(Shell(Suite.window), app: "com.1password.1password")
        case "a terminal": return Field(Shell(Suite.window), app: "com.apple.Terminal") { $0.terminal = true }
        case "an app with No AI": return Field(Shell(Suite.window), app: Suite.bankApp)
        case "no reader": return Field(Shell(Suite.window), reader: false)
        default:
            let field = Field(Shell(Suite.window))
            field.secureInput.withLock { $0 = true }
            return field
        }
    }

    /// No second row, not even dimmed, and the shell's reader never asked for, past the pause and at the action key;
    /// nothing of the window sent. One @ and `@question`, on a text that points ("总结这个").
    @Test(arguments: barred, ["", "question"])
    func privacy_noSecondRowAndTheReaderNeverAsked(barred: String, command: String) async {
        let field = Self.barredField(barred)
        await field.wait(0.2)  // what the shell tells of the field after the focus
        Request(command, "总结这个", pinyin: "zongjiezhege").write(field)
        await field.wait(Rig.quiet)
        #expect(!Rig.everShownSecond(field), "\(barred): \(Rig.shown(field))")
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "\(barred): asked \(field.shell.asks), read \(field.shell.reads)")
        field.press(FakeHost.enter)
        await field.wait(Rig.quiet)
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "\(barred), the key: asked \(field.shell.asks), read \(field.shell.reads)")
        #expect(!Rig.sentTheWindow(field), "\(barred): the window went: \(Rig.prompts(field))")
        #expect(!Rig.everShownSecond(field), "\(barred): \(Rig.shown(field))")
    }

    /// A selection: no second row, nothing read; the selection is what goes.
    @Test(arguments: ["", "question"])
    func privacy_aSelectionNoSecondRowNothingRead(command: String) async {
        let selected = "The board meets on Thursday."
        let field = Field(Shell(Suite.window), selected: selected)
        Request(command, "总结这个", pinyin: "zongjiezhege").write(field)
        await field.wait(Rig.quiet)
        #expect(!Rig.everShownSecond(field), "\(Rig.shown(field))")
        let sent = await field.returnSends()?.prompt
        #expect(sent?.contains(selected) == true, "the selection didn't go: \(sent ?? "nothing sent")")
        #expect(!Rig.sentTheWindow(field), "the window went: \(Rig.prompts(field))")
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "asked \(field.shell.asks), read \(field.shell.reads)")
    }

    /// A screenshot pasted (⌃V) right after the request is typed, before the pause: the second row goes and the window is
    /// never read; "Ask AI" sends the screenshot's text.
    @Test(arguments: ["", "question"])
    func privacy_aPastedScreenshotNoSecondRowNothingRead(command: String) async {
        let field = Field(Shell(Suite.window), recognizer: Suite.Recognizer())
        field.host.clipboard = .image(Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]))
        Request(command, "总结这个", pinyin: "zongjiezhege").write(field)
        field.press(FakeHost.controlV)
        #expect(await field.settle { field.headersShown.contains { $0.contains("Screenshot") } && !field.host.composer.readingScreenshot },
                "the screenshot wasn't attached: \(field.header)")
        await field.wait(Rig.quiet)
        #expect(Rig.secondIndex(field) == nil, "the second row beside a screenshot: \(Rig.shown(field))")
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "asked \(field.shell.asks), read \(field.shell.reads)")
        let sent = await field.returnSends()?.prompt
        #expect(sent?.contains("Invoice 2291") == true, "the screenshot didn't go: \(sent ?? "nothing sent")")
        #expect(!Rig.sentTheWindow(field), "the window went: \(Rig.prompts(field))")
    }

    // MARK: - R10.7: one token of Latin letters, digits and punctuation

    /// A mention ("@john"), a command's name being typed ("@tr"), a sum ("@3*7"), an address-like token ("@john.doe"):
    /// no second row and no read, however long typing pauses.
    @Test(arguments: ["john", "tr", "3*7", "john.doe"])
    func r10_7_oneTokenNoSecondRowNoRead(token: String) async {
        let field = Field(Shell(Suite.window), english: true)
        field.type("@" + token)
        await field.wait(1.0)
        #expect(!Rig.everShownSecond(field), "\"@\(token)\": \(Rig.shown(field))")
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "\"@\(token)\": asked \(field.shell.asks), read \(field.shell.reads)")
    }

    /// The same mention with a request after a space: the second row, and the window read after the pause.
    @Test func r10_7_aSpaceAfterTheTokenBringsTheSecondRowAndTheRead() async throws {
        let field = Field(Shell(Suite.window), english: true)
        field.type("@john what does this mean")
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(await field.settle { field.shell.reads == 1 && Rig.comment(field).contains(Rig.windowChip) }, "\(Rig.shown(field))")
    }

    // MARK: - In Chinese

    /// The interface in Chinese: "问 AI · 带上眼前的内容" first (the text points), "问 AI" second; nothing readable:
    /// "读不到当前应用" in its comment, and the line "读不到当前应用：截图后按 ⌃V 粘贴" (the paste key as the platform names it).
    @Test func chinese_theRowsAndTheLineInChinese() async throws {
        var config = Suite.config()
        config.uiLanguage = "zh"
        let field = Field(Shell(nil), config: config)
        Self.summarizeXiaThis.write(field)
        let rows = Rig.texts(field)
        try #require(rows.contains("问 AI · 带上眼前的内容"), "no second row: \(rows)")
        #expect(Array(rows.prefix(2)) == ["问 AI · 带上眼前的内容", "问 AI"], "\(rows)")
        #expect(await field.settle { field.host.panel?.rows.first?.comment.contains("读不到当前应用") == true },
                "\(field.host.panel?.rows.first.map { "\($0.text) | \($0.comment)" } ?? "no rows")")
        let lines = Rig.panels(field).map(Rig.statusLine) + field.noticesSaid
        #expect(lines.contains { $0.contains("读不到当前应用：截图后按") && $0.contains("粘贴") }, "\(lines)")
    }
}
