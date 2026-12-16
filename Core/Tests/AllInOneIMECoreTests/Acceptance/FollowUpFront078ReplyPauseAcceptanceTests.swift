import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Follow-up of the front context review, 0.7.8 (owner decisions, 2026-12-15), item F1, written from the finding's text
// by a separate agent (AGENTS.md rules 11 and 20). The bug: bare `@reply` then ⏎ needed two ⏎, the first only starting
// the read of the window. Wanted: once `@reply` is picked and nothing is typed, the window read starts on a typing pause
// (`SessionServices.frontPause`, the pause requests that point at the window wait for), so that ONE ⏎ sends the reply
// with the window's text: one request, the window's text in it. A ⌃V paste of text meanwhile (right after picking
// `@reply`, or while that read is in flight) still replaces the window: the pasted message goes, the window's text
// doesn't. Through FrontContextAcceptanceTests' stand-ins (the shell's reader counted and held at will, the on-device
// model keeping every request). Read narrowly:
//  P1. "The window read starts": the shell's reader ran (`Shell.reads`); "on a typing pause": not before the session's
//      pause (`SessionServices.frontPause`, set longer in one test to tell it apart) has gone by with no key.
//  P2. "One ⏎ sends the reply with the window's text": after that pause and the read, the first ⏎ makes a request reach
//      the model, the window's word (`Suite.marker`) in it, and no second request follows.
//  P3. "The pasted message goes, the window's text doesn't": the request carries the pasted text and not the window's.

@Suite(.serialized, FrontContextOn())
struct FollowUpFront078ReplyPauseAcceptanceTests {
    typealias Suite = FrontContextAcceptanceTests
    typealias Field = FrontContextAcceptanceTests.Field
    typealias Shell = FrontContextAcceptanceTests.Shell
    typealias Rig = AskRowsRig

    /// The chip that names `Suite.conversation` in the header once read.
    static let chip = "Slack: conversation, 3 messages"
    static let pasted = "Are we still on for lunch tomorrow?"
    /// The ceiling of a wait for what follows a pause: the pause, a read, room for a busy machine (5 s was too little on
    /// GitHub's Linux runner, the core's tests in parallel). Only a failure waits it out.
    static let soon: TimeInterval = Suite.patience

    /// Whether the window was read and is on the draft (its chip, not "Reading…").
    static func windowOnDraft(_ field: Field) -> Bool {
        if case .front(.ready)? = field.host.composer.attachment { return true }
        return false
    }

    // MARK: - One ⏎

    /// `@reply` picked in Slack, nothing typed, a pause: the window is read (asked once, its chip in the header), nothing
    /// is sent; then ONE ⏎ sends the reply with the window's text, one request.
    @Test func bareReplyReadsTheWindowOnAPauseAndOneReturnSendsIt() async throws {
        let field = Field(Shell(Suite.conversation), app: Suite.slackApp)
        field.pick("reply")
        try #require(field.host.composer.draft == "@reply ", "\(field.host.composer.draft)")
        let read = await field.settle(Self.soon) { field.shell.reads == 1 && !field.host.composer.readingFrontContext }
        #expect(read, "the window wasn't read on the pause: read \(field.shell.reads), header \(field.header)")
        await field.wait(0.3)
        #expect(Self.windowOnDraft(field) && field.header.contains(Self.chip), "no chip naming the window: \(field.header)")
        #expect(field.model.requests.isEmpty, "sent on the pause, before a key: \(Rig.prompts(field))")
        let sent = await field.returnSends(timeout: Self.soon)?.prompt
        #expect(sent?.contains(Suite.marker) == true,
                "one ⏎ didn't send the window's text: \(sent ?? "nothing sent"); notices \(field.noticesSaid)")
        await field.wait(0.5)
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests: \(Rig.prompts(field))")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
        #expect(!field.noticesSaid.contains { $0.localizedCaseInsensitiveContains("again") },
                "a second ⏎ asked for: \(field.noticesSaid)")
    }

    /// The pause is the session's (`SessionServices.frontPause`), here 1.2 s: nothing is asked of the shell 0.6 s after
    /// the pick, the window is read once the pause has gone by.
    @Test func theReadWaitsForTheSessionsTypingPause() async {
        let field = Field(Shell(Suite.conversation), app: Suite.slackApp) { $0.session.services.frontPause = 1.2 }
        field.pick("reply")
        #expect(field.host.composer.draft == "@reply ", "\(field.host.composer.draft)")
        await field.wait(0.6)
        #expect(field.shell.asks == 0 && field.shell.reads == 0,
                "read before the pause went by: asked \(field.shell.asks), read \(field.shell.reads)")
        let read = await field.settle(Self.soon) { field.shell.reads == 1 }
        #expect(read, "the window wasn't read after the pause: read \(field.shell.reads), header \(field.header)")
        #expect(field.model.requests.isEmpty, "sent without a key: \(Rig.prompts(field))")
    }

    // MARK: - A paste replaces the window

    enum When: String, CaseIterable, Sendable, CustomTestStringConvertible {
        case rightAfterPicking = "pasted right after picking @reply"
        case whileTheReadIsInFlight = "pasted while the window's read is in flight"
        var testDescription: String { rawValue }
    }

    /// Text on the clipboard pasted with ⌃V: the copied message is attached and stays (the window's read, held until
    /// after the paste where it was in flight, doesn't replace it), and ⏎ sends the pasted message, never the window's
    /// text. Right after the pick, past the pause too: the shell is never asked.
    @Test(arguments: When.allCases)
    func pastedTextStillReplacesTheWindow(when: When) async throws {
        let inFlight = when == .whileTheReadIsInFlight
        let field = Field(Shell(Suite.conversation, held: inFlight), app: Suite.slackApp)
        defer { field.shell.letGo(2) }
        field.host.clipboard = .text(Self.pasted)
        field.pick("reply")
        if inFlight {
            try #require(await field.settle(Self.soon) { field.shell.reads == 1 },
                         "the window's read never started on the pause: asked \(field.shell.asks)")
        }
        field.press(FakeHost.controlV)
        #expect(await field.settle(Self.soon) { field.header.contains { $0.contains("Copied message") } }, "not attached: \(field.header)")
        if inFlight { field.shell.letGo() }
        await field.wait(Rig.quiet)
        #expect(field.header.contains { $0.contains("Copied message") }, "the pasted message was replaced: \(field.header)")
        #expect(!field.header.contains(Self.chip), "the window's chip beside the pasted message: \(field.header)")
        let sent = await field.returnSends(timeout: Self.soon)?.prompt
        #expect(sent?.contains("lunch tomorrow") == true, "the pasted message didn't go: \(sent ?? "nothing sent")")
        #expect(sent?.contains(Suite.marker) == false, "the window went along with the pasted message: \(sent ?? "nothing sent")")
        #expect(field.shell.asks == (inFlight ? 1 : 0), "asked \(field.shell.asks) times")
    }
}
