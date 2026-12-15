import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for "@reply always takes the window in front" (owner, 2026-12-14), written from the decision's text by
// a separate agent (AGENTS.md rule 11), without reading the implementation's own tests. `@reply` takes the window in
// front as the message being answered, whatever is typed after it; what is typed is only the instruction ("@reply 婉拒",
// "@reply say no politely"). Before, it took the window only when nothing was typed or the text pointed at it
// (`FrontPointer`). What stops a read stops it for `@reply` too (a selection or a ⌃V attachment, sent instead; secure
// input; a password field; the switch off), and the other commands keep the pointing rule. Through a field's session,
// with FrontContextAcceptanceTests' stand-ins: the shell's reader of the window (`Shell`), and the on-device model that
// keeps every request, so what was sent is read back from it. The field is Slack's, its window the conversation.
//
// What the decision leaves open, read as narrowly as it allows:
//  A. "The panel names what will go" is what it is for `@reply`'s pointing requests today: the chip in the panel's
//     header ("Slack: conversation, 3 messages"), "Reading…" there while the window is read, both before the action
//     key; the key pressed once the chip shows sends, and the key pressed while "Reading…" shows does what it does today
//     (revision 6: nothing sent, the chip and "again" once read, the next key sends).
//  B. "Nothing of the window goes": no request the model got carries a word only the window has (`Suite.marker`). Where
//     the read is stopped before anything could ask for it (a selection, secure input, a password field, the switch
//     off), the shell is never asked and no chip or "Reading…" shows either. A pasted message wins over the window
//     whenever it comes ("the first that exists wins; never two"), so there what is sent and the header are checked.
//  C. "The switch off" is either switch: the privacy setting (`Config.agentPageContext`), or the feature itself
//     (`Features.frontContext`, scoped to the test the way `FrontContextOn` scopes it on).
//  D. "The other commands" are `@translate` (the decision's own example), `@improve` and a prompt command, typed in the
//     same Slack field: not pointing ("你好"), nothing of the window; pointing ("这个"), the window, as today.

@Suite(.serialized, FrontContextOn())
struct ReplyAlwaysFrontAcceptanceTests {
    typealias Suite = FrontContextAcceptanceTests
    typealias Field = FrontContextAcceptanceTests.Field
    typealias Shell = FrontContextAcceptanceTests.Shell

    /// How the panel names Slack's conversation (`Suite.conversation`).
    static let chip = "Slack: conversation, 3 messages"
    /// "Decline politely", typed as pinyin `wanju` and chosen: an instruction that points at nothing.
    static let declining = "婉拒"
    static let englishInstruction = "say no politely"
    static let selected = "The board meets on Thursday."
    static let pasted = "Are we still on for lunch tomorrow?"

    /// A prompt command (`CustomCommand` of type `.prompt`).
    static let explain = CustomCommand(name: "explain", type: .prompt, prompt: "Explain it.")
    /// The commands other than `@reply` that take the window by the pointing rule.
    static let others = ["translate", "improve", explain.name]

    /// The suite's settings, with the prompt command.
    static func config(switchOn: Bool = true) -> Config {
        var config = Suite.config(switchOn: switchOn)
        config.customCommands.append(explain)
        return config
    }

    /// A field in Slack whose window the shell reads as `shell` says; its engine knows "wanju" (婉拒).
    static func slack(_ shell: Shell = Shell(Suite.conversation), config: Config = ReplyAlwaysFrontAcceptanceTests.config(),
                      english: Bool = false, selected: String? = nil, field: (FakeHost) -> Void = { _ in }) -> Field {
        let made = Field(shell, config: config, app: Suite.slackApp, english: english, selected: selected, field: field)
        if case let .engine(engine) = made.host.session.services.levelOne(), let fake = engine as? FakeEngine {
            fake.dictionary["wanju"] = [declining]
        }
        return made
    }

    /// "@reply 婉拒": the command picked, then `wanju` and Space (its first candidate).
    static func writeReplyDeclining(_ field: Field) {
        field.pick("reply")
        field.write(pinyin: "wanju")
    }

    /// Whether the panel ever named the window, or said it was being read.
    static func windowShown(_ field: Field) -> Bool {
        field.headersShown.contains { $0 == chip || $0 == Suite.reading }
    }

    /// Whether any request the model got carries the window's text.
    static func windowSent(_ field: Field) -> Bool {
        field.model.requests.contains { $0.prompt.contains(Suite.marker) }
    }

    static func prompts(_ field: Field) -> [String] { field.model.requests.map(\.prompt) }

    // MARK: - (a) What is typed after @reply is the instruction; the window is what is answered

    /// "@reply 婉拒" (pinyin, 婉拒 chosen), which points at nothing: the window is read while the draft is written, the
    /// header says "Reading…" and then names the conversation, nothing is sent before the action key; the key sends the
    /// conversation's text, with 婉拒 as the instruction. Asked once.
    @Test func a_chineseInstructionStillTakesTheWindow() async throws {
        let field = Self.slack(Shell(Suite.conversation, held: true))
        defer { field.shell.letGo(2) }
        Self.writeReplyDeclining(field)
        try #require(field.host.composer.draft == "@reply 婉拒", "the premise: \(field.host.composer.draft)")
        #expect(await field.settle { field.shell.reads == 1 && field.header.contains(Suite.reading) },
                "the window isn't read, or \"Reading…\" not shown: read \(field.shell.reads) times; header \(field.header)")
        #expect(field.model.requests.isEmpty, "sent before the action key: \(Self.prompts(field))")
        field.shell.letGo()
        #expect(await field.settle { field.header.contains(Self.chip) }, "the panel doesn't name the window: \(field.header)")
        #expect(!field.header.contains(Suite.reading), "\(field.header)")
        #expect(field.model.requests.isEmpty, "sent before the action key: \(Self.prompts(field))")
        let prompt = await field.returnSends()?.prompt ?? ""
        #expect(prompt.contains(Suite.marker), "the window's text wasn't sent: \(prompt)")
        #expect(prompt.contains(Self.declining), "the instruction isn't in the prompt: \(prompt)")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
    }

    /// "@reply say no politely", typed in English: the panel names the conversation before the action key; the key
    /// sends its text, with what was typed as the instruction. Asked once.
    @Test func a_englishInstructionStillTakesTheWindow() async throws {
        let field = Self.slack(english: true)
        field.pick("reply")
        field.type(Self.englishInstruction)
        try #require(field.host.composer.draft == "@reply \(Self.englishInstruction)", "the premise: \(field.host.composer.draft)")
        #expect(await field.settle { field.header.contains(Self.chip) }, "the panel doesn't name the window: \(field.header)")
        #expect(field.model.requests.isEmpty, "sent before the action key: \(Self.prompts(field))")
        let prompt = await field.returnSends()?.prompt ?? ""
        #expect(prompt.contains(Suite.marker), "the window's text wasn't sent: \(prompt)")
        #expect(prompt.contains(Self.englishInstruction), "the instruction isn't in the prompt: \(prompt)")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
    }

    /// The action key while "Reading…" shows, on "@reply 婉拒", does what it does today (revision 6): nothing is sent then
    /// nor when the read ends; the chip names the conversation with "again" said once; the next key sends it, once, with
    /// the instruction.
    @Test func a_actionKeyWhileReadingIsAsToday() async throws {
        let field = Self.slack(Shell(Suite.conversation, held: true))
        defer { field.shell.letGo(2) }
        Self.writeReplyDeclining(field)
        let draft = field.host.composer.draft
        try #require(draft == "@reply 婉拒", "the premise: \(draft)")
        #expect(await field.settle { field.shell.reads == 1 && field.header.contains(Suite.reading) },
                "the window isn't read, or \"Reading…\" not shown: read \(field.shell.reads) times; header \(field.header)")
        field.press(FakeHost.enter)
        await field.wait(0.5)
        #expect(field.model.requests.isEmpty, "sent while \"Reading…\" showed: \(Self.prompts(field))")
        field.shell.letGo()
        #expect(await field.settle { field.header.contains(Self.chip) }, "the named chip: \(field.header)")
        await field.wait(0.5)
        #expect(field.model.requests.isEmpty, "sent when the read ended, before another key: \(Self.prompts(field))")
        #expect(field.host.composer.draft == draft, "the draft: \(field.host.composer.draft)")
        let again = field.noticesSaid.filter { $0.localizedCaseInsensitiveContains("again") }
        #expect(again.count == 1, "the notice: \(field.noticesSaid)")
        field.press(FakeHost.enter)
        #expect(await field.settle { !field.model.requests.isEmpty }, "the next action key sent nothing")
        let prompt = field.model.requests.first?.prompt ?? ""
        #expect(prompt.contains(Suite.marker), "sent without the window's text: \(prompt)")
        #expect(prompt.contains(Self.declining), "the instruction isn't in the prompt: \(prompt)")
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
    }

    // MARK: - (b) What stops a read stops it for @reply with an instruction too

    /// A selection in the field: it is what is answered, with 婉拒; the window is never asked for, named or sent.
    @Test func b_aSelectionIsSentInsteadOfTheWindow() async throws {
        let field = Self.slack(selected: Self.selected)
        Self.writeReplyDeclining(field)
        try #require(field.host.composer.draft == "@reply 婉拒", "the premise: \(field.host.composer.draft)")
        await field.wait(0.8)  // longer than a typing pause
        let prompt = await field.returnSends()?.prompt ?? ""
        #expect(prompt.contains(Self.selected), "the selection isn't what is answered: \(prompt)")
        #expect(prompt.contains(Self.declining), "the instruction isn't in the prompt: \(prompt)")
        #expect(!Self.windowSent(field), "the window went: \(Self.prompts(field))")
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "asked \(field.shell.asks), read \(field.shell.reads)")
        #expect(!Self.windowShown(field), "the panel named the window: \(field.headersShown)")
    }

    /// A message pasted with ⌃V after the command: it is what is answered, with 婉拒; nothing of the window goes, and the
    /// header names the pasted message, not the window.
    @Test func b_aPastedMessageIsSentInsteadOfTheWindow() async throws {
        let field = Self.slack()
        field.host.clipboard = .text(Self.pasted)
        field.pick("reply")
        field.press(FakeHost.controlV)
        #expect(await field.settle { field.header.contains { $0.contains("Copied message") } }, "not attached: \(field.header)")
        field.write(pinyin: "wanju")
        try #require(field.host.composer.draft == "@reply 婉拒", "the premise: \(field.host.composer.draft)")
        await field.wait(0.8)
        #expect(!field.header.contains(Self.chip) && !field.header.contains(Suite.reading), "two attachments: \(field.header)")
        let prompt = await field.returnSends()?.prompt ?? ""
        #expect(prompt.contains("lunch tomorrow"), "the pasted message isn't what is answered: \(prompt)")
        #expect(prompt.contains(Self.declining), "the instruction isn't in the prompt: \(prompt)")
        #expect(!Self.windowSent(field), "the window went: \(Self.prompts(field))")
    }

    /// Secure input on (another app's password field), or a field the shell tells is a password field, from before
    /// "@reply 婉拒" is written: the window is never asked for, named or sent (whether anything is sent at all is today's
    /// rule for an AI command there, not this one's).
    @Test(arguments: ["secure input", "password field"])
    func b_secureInputOrAPasswordFieldReadsNothing(kind: String) async throws {
        let field = Self.slack(field: { host in host.passwordField = kind == "password field" })
        field.secureInput.withLock { $0 = kind == "secure input" }
        await field.wait(0.2)  // what the shell tells of the field, taken
        Self.writeReplyDeclining(field)
        try #require(field.host.composer.draft == "@reply 婉拒", "\(kind), the premise: \(field.host.composer.draft)")
        await field.wait(0.8)
        _ = await field.returnSends(timeout: 1)
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "\(kind): asked \(field.shell.asks), read \(field.shell.reads)")
        #expect(!Self.windowShown(field), "\(kind): the panel named the window: \(field.headersShown)")
        #expect(!Self.windowSent(field), "\(kind): the window went: \(Self.prompts(field))")
    }

    /// The switch off, either of them: "@reply 婉拒" goes, with the instruction and nothing of the window, which is never
    /// asked for or named.
    @Test(arguments: ["agentPageContext", "Features.frontContext"])
    func b_theSwitchOffReadsNothing(switchedOff: String) async throws {
        if switchedOff == "Features.frontContext" {
            try await Features.$frontContextInTests.withValue(false) {
                try await Self.expectSentWithoutTheWindow(Self.slack(), switchedOff)
            }
        } else {
            try await Self.expectSentWithoutTheWindow(Self.slack(config: Self.config(switchOn: false)), switchedOff)
        }
    }

    static func expectSentWithoutTheWindow(_ field: Field, _ switchedOff: String) async throws {
        writeReplyDeclining(field)
        try #require(field.host.composer.draft == "@reply 婉拒", "\(switchedOff) off, the premise: \(field.host.composer.draft)")
        await field.wait(0.8)
        let sent = await field.returnSends()?.prompt
        #expect(field.shell.asks == 0 && field.shell.reads == 0,
                "\(switchedOff) off: asked \(field.shell.asks), read \(field.shell.reads)")
        #expect(!windowShown(field), "\(switchedOff) off: the panel named the window: \(field.headersShown)")
        let prompt = try #require(sent, "\(switchedOff) off: the request wasn't sent")
        #expect(!prompt.contains(Suite.marker), "\(switchedOff) off: the window went: \(prompt)")
        #expect(prompt.contains(declining), "\(switchedOff) off: the instruction isn't in the prompt: \(prompt)")
    }

    // MARK: - (c) The other commands keep the pointing rule

    /// "@translate 你好" (and `@improve`, a prompt command): the text points at nothing, so the window is never asked for,
    /// named or sent; what was typed is.
    @Test(arguments: others)
    func c_otherCommandsNotPointingSendNoWindow(command: String) async throws {
        let field = Self.slack()
        field.pick(command)
        field.write(pinyin: "nihao")
        try #require(field.host.composer.draft == "@\(command) 你好", "the premise: \(field.host.composer.draft)")
        await field.wait(0.8)  // longer than a typing pause
        let prompt = await field.returnSends()?.prompt ?? ""
        #expect(prompt.contains("你好"), "@\(command): what was typed isn't in the prompt: \(prompt)")
        #expect(!Self.windowSent(field), "@\(command): the window went: \(Self.prompts(field))")
        #expect(field.shell.asks == 0, "@\(command): asked \(field.shell.asks) times")
        #expect(!Self.windowShown(field), "@\(command): the panel named the window: \(field.headersShown)")
    }

    /// "@translate 这个" (and `@improve`, a prompt command): the text points at the window, so it is read, named before
    /// the action key and sent, as today.
    @Test(arguments: others)
    func c_otherCommandsPointingTakeTheWindow(command: String) async throws {
        let field = Self.slack()
        field.pick(command)
        field.write(pinyin: "zhege")
        try #require(field.host.composer.draft == "@\(command) 这个", "the premise: \(field.host.composer.draft)")
        #expect(await field.settle { field.header.contains(Self.chip) }, "@\(command): the window isn't named: \(field.header)")
        #expect(field.model.requests.isEmpty, "@\(command): sent before the action key: \(Self.prompts(field))")
        let prompt = await field.returnSends()?.prompt ?? ""
        #expect(prompt.contains(Suite.marker), "@\(command): the window's text wasn't sent: \(prompt)")
        #expect(field.shell.asks == 1, "@\(command): asked \(field.shell.asks) times")
    }
}
