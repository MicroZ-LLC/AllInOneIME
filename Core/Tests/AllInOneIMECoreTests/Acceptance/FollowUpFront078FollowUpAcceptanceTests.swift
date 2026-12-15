import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Follow-up of the front context review, 0.7.8 (owner decisions, 2026-12-15), item F2, written from the finding's text
// by a separate agent (AGENTS.md rule 11). When the window's latest message is the user's own, `@reply` writes a
// follow-up instead of another reply to the message before it, and the panel notes it: "The last message is yours: this
// is a follow-up" (Chinese interface: "最后一条是你发的：写的是跟进"). The request carries the instruction
// `Prompt.replyFollowUp` ONLY then, and the notice shows only then. How "the user's own" is told, between the shell and
// the core:
//  (a) signed: the last message of a conversation read (`FrontContext.Source.conversation`) begins with one of the names
//      in `Config.yourName` (comma separated, any case, a whole word: "Alex Chen 10:32 sounds good" is Alex Chen's,
//      "Alexander: hi" is not Alex's);
//  (b) on the right side of a bubble chat: the Mac labels messages "me: …" (the user's) and "them: …" (the other side's)
//      as a screenshot's transcript does, only where both sides are there; a latest message beginning "me: " is the
//      user's own (the Mac's part: FollowUpFront078ConversationSidesTests).
// Neither instruction nor notice: the latest message someone else's, the user's name only in an earlier message, no
// name and no labels. Through FrontContextAcceptanceTests' stand-ins, `@reply 这个怎么回` (an intent typed, so the window
// is read at once whatever F1 does), the window read (its chip in the header), then ⏎. Read narrowly:
//  U1. "In the request": in any of the request's texts (instructions, examples, prompt), as YourNameAcceptanceTests
//      reads one, verbatim.
//  U2. "The panel notes it": a notice said, or any panel shown (its header, rows, status, detail, note), or a notice on
//      its own, carries the text, by the time the request has gone.

@Suite(.serialized, FrontContextOn())
struct FollowUpFront078FollowUpAcceptanceTests {
    typealias Suite = FrontContextAcceptanceTests
    typealias Field = FrontContextAcceptanceTests.Field
    typealias Shell = FrontContextAcceptanceTests.Shell
    typealias Rig = AskRowsRig

    static let notice = "The last message is yours: this is a follow-up"
    static let noticeChinese = "最后一条是你发的：写的是跟进"

    /// A message of someone else's, with the word only the window has (`Suite.marker`): the window's text went by it.
    static let earlier = "Ann 10:30 Can we move the \(Suite.marker) review to Friday?"

    struct Case: Sendable, CustomTestStringConvertible {
        var name: String
        var yourName: String
        var messages: [String]
        var followUp: Bool
        var testDescription: String { name }
    }

    static let cases: [Case] = [
        // (a) Signed.
        Case(name: "signed with the user's name, then a time", yourName: "Alex Chen, alexc",
             messages: [earlier, "Alex Chen 10:32 sounds good"], followUp: true),
        Case(name: "signed with the second name, in capitals", yourName: "Alex Chen, alexc",
             messages: [earlier, "ALEXC: I'll send the invite"], followUp: true),
        Case(name: "the name set in lower case", yourName: "alex chen",
             messages: [earlier, "Alex Chen 10:32 sounds good"], followUp: true),
        // (b) Labelled by side.
        Case(name: "labelled, the latest on the user's side", yourName: "",
             messages: ["them: Can we move the \(Suite.marker) review to Friday?", "me: Friday works for me."], followUp: true),
        // Neither.
        Case(name: "the latest someone else's", yourName: "Alex Chen",
             messages: [earlier, "Bo 10:31 Friday works for me."], followUp: false),
        Case(name: "the user's name only in an earlier message", yourName: "Alex Chen",
             messages: ["Alex Chen 10:29 hi all", earlier, "Bo 10:31 Friday works for me."], followUp: false),
        Case(name: "a longer name that begins with the user's", yourName: "Alex",
             messages: [earlier, "Alexander: hi"], followUp: false),
        Case(name: "the user's name inside the latest message", yourName: "Alex Chen",
             messages: [earlier, "Bo 10:31 thanks Alex Chen"], followUp: false),
        Case(name: "labelled, the latest on the other side", yourName: "",
             messages: ["me: Can we move the \(Suite.marker) review to Friday?", "them: Friday works for me."], followUp: false),
        Case(name: "no name and no labels", yourName: "",
             messages: [earlier, "Alex Chen 10:32 sounds good"], followUp: false),
    ]

    /// The test settings with `yourName` and the interface language.
    static func config(_ yourName: String, uiLanguage: String = "en") -> Config {
        var config = Suite.config()
        config.uiLanguage = uiLanguage
        config.yourName = yourName
        return config
    }

    /// Whether the window was read and is on the draft.
    static func windowOnDraft(_ field: Field) -> Bool {
        if case .front(.ready)? = field.host.composer.attachment { return true }
        return false
    }

    /// `@reply 这个怎么回` in Slack with `messages` in front, the window read, ⏎: the field and the request the model got.
    static func reply(_ messages: [String], yourName: String, uiLanguage: String = "en") async throws -> (Field, AppleModelRequest?) {
        let context = FrontContext(app: "Slack", source: .conversation(name: "design-review", messages: messages))
        let field = Field(Shell(context), config: config(yourName, uiLanguage: uiLanguage), app: Suite.slackApp)
        field.pick("reply")
        field.write(pinyin: "zhegezenmehui")
        try #require(field.host.composer.draft == "@reply 这个怎么回", "\(field.host.composer.draft)")
        try #require(await field.settle { windowOnDraft(field) }, "the window wasn't read: \(field.header)")
        let sent = await field.returnSends()
        await field.wait(0.3)
        return (field, sent)
    }

    /// Whether the follow-up's instruction is in the request (U1).
    static func instructed(_ request: AppleModelRequest) -> Bool {
        YourNameAcceptanceTests.texts(request).contains { $0.contains(Prompt.replyFollowUp) }
    }

    /// Whether the panel noted `text` (U2).
    static func noted(_ field: Field, _ text: String) -> Bool {
        field.noticesSaid.contains { $0.contains(text) } || Rig.panels(field).contains { Suite.text(of: $0).contains(text) }
            || (field.host.noticeAlone ?? "").contains(text)
    }

    static func everythingShown(_ field: Field) -> String {
        (field.noticesSaid + Rig.panels(field).map(Suite.text(of:))).joined(separator: " | ")
    }

    // MARK: - The instruction and the notice only when the latest message is the user's

    @Test(arguments: cases)
    func followUpOnlyWhenTheLatestMessageIsTheUsersOwn(one: Case) async throws {
        let (field, sent) = try await Self.reply(one.messages, yourName: one.yourName)
        let request = try #require(sent, "nothing sent: \(field.noticesSaid)")
        #expect(request.prompt.contains(Suite.marker), "the window's text didn't go: \(request.prompt)")
        #expect(Self.instructed(request) == one.followUp,
                "\(one.followUp ? "no" : "a") follow-up instruction: \(YourNameAcceptanceTests.shown(request))")
        #expect(Self.noted(field, Self.notice) == one.followUp,
                "\(one.followUp ? "not noted" : "noted"): \(Self.everythingShown(field))")
    }

    /// The interface in Chinese: the panel notes it in Chinese; the instruction to the model is the same.
    @Test func theNoticeInTheChineseInterface() async throws {
        let (field, sent) = try await Self.reply([Self.earlier, "Alex Chen 10:32 sounds good"], yourName: "Alex Chen", uiLanguage: "zh")
        let request = try #require(sent, "nothing sent: \(field.noticesSaid)")
        #expect(Self.instructed(request), "no follow-up instruction: \(YourNameAcceptanceTests.shown(request))")
        #expect(Self.noted(field, Self.noticeChinese), "not noted in Chinese: \(Self.everythingShown(field))")
        #expect(!Self.noted(field, Self.notice), "noted in English in the Chinese interface: \(Self.everythingShown(field))")
    }
}
