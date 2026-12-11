import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for revision 10's R10.6 as clarified after the independent review (2026-12-11): "as last shown"
// holds for a late answer from the session too (the password-field check). Written from the spec by a separate agent
// (AGENTS.md rule 11), with FrontContextAcceptanceTests' stand-ins and FrontContextAskRowsRig.swift's readings R1-R9.
// How the spec's words are read:
//  L1. "The session's 'no password field' answer arrives late": the shell was asked whether the field is a password
//      field as it took the focus (`SessionOutput.readPasswordField`), and its answer, "no", is held back
//      (`FakeHost.fieldReadsWait`) until the test lets it in (`FakeHost.answerFieldReads`); until then each key says that
//      answer follows it (`FieldContext.passwordFieldFollows`), as the Mac's shell says it. Secure input stays off.
//  L2. "The panel has not shown the second row": no panel shown so far had it (R10.5: a field not yet told apart from a
//      password field gets no second row and nothing read).
//  L3. "A key neither reads nor sends the window; the plain question goes": the shell's reader is neither asked for nor
//      run, at the key or once the answer comes after it; exactly one request, the one the same keys send where the
//      switch is off (R6), nothing of the window in it.
//  L4. "Once the answer is in, the panel is redrawn with the second row without a further edit": a panel with the
//      second row is shown with no key pressed after the answer; the text points, so the second row is first and
//      highlighted (R10.2); the window is read then on the device and named in its comment, nothing sent. "Only keys
//      after that act on the new rows": ⏎ then sends the request with the window's text, once.

@Suite(.serialized, FrontContextOn())
struct FrontContextAskRowsLateAnswerAcceptanceTests {
    typealias Rig = AskRowsRig
    typealias Suite = FrontContextAcceptanceTests
    typealias Field = FrontContextAcceptanceTests.Field
    typealias Shell = FrontContextAcceptanceTests.Shell
    typealias Request = AskRowsRig.Request

    /// "总结这个" ("summarize this"), text that points (R10.2), after One @ and after `@question`.
    static let requests = [Request("", "总结这个", pinyin: "zongjiezhege"), Request("question", "总结这个", pinyin: "zongjiezhege")]

    // MARK: - The field whose answer comes late (L1)

    /// A field in an ordinary app whose window can be read; the shell's answer to whether it is a password field held
    /// back until `answerFieldReads()`.
    static func lateField() -> Field {
        Field(Shell(Suite.window)) { $0.fieldReadsWait = true }
    }

    /// What the field says with a key while that answer hasn't come: all of it, and that the answer follows the key.
    static func pending(_ host: FakeHost) -> FieldContext {
        var context = host.context
        (context.passwordFieldUnknown, context.passwordFieldFollows) = (true, true)
        return context
    }

    static func press(_ field: Field, _ key: KeyEvent) {
        field.host.press(key, with: pending(field.host))
    }

    static func type(_ field: Field, _ text: String) {
        for character in text {
            press(field, character == "@" ? FakeHost.at : character == " " ? FakeHost.space
                : KeyEvent(keyCode: 0, characters: String(character)))
        }
    }

    /// `request` typed with the keys `Request.write` presses, while the answer hasn't come.
    static func write(_ request: Request, _ field: Field) {
        type(field, "@" + request.command)
        if !request.command.isEmpty { press(field, FakeHost.tab) }
        if let pinyin = request.pinyin {
            type(field, pinyin)
            press(field, FakeHost.space)
        } else {
            type(field, request.text)
        }
    }

    // MARK: - L2, L3: a key before the answer

    /// The pointing request typed and a pause, the answer not in: no second row, nothing read. ⏎ then reads nothing and
    /// sends nothing of the window; the answer comes after the key: the plain question goes (as where the switch is off),
    /// once, and the window is still neither read nor sent.
    @Test(arguments: requests)
    func r10_6_aKeyBeforeTheAnswerSendsThePlainQuestionAndReadsNothing(request: Request) async {
        let today = await Rig.today(request)
        let field = Self.lateField()
        Self.write(request, field)
        #expect(field.host.composer.draft == request.draft, "\(field.host.composer.draft)")
        await field.wait(Rig.quiet)  // past the typing pause
        #expect(!Rig.everShownSecond(field), "the second row before the answer: \(Rig.shown(field))")
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "before the answer: asked \(field.shell.asks), read \(field.shell.reads)")
        Self.press(field, FakeHost.enter)
        await field.wait(Rig.quiet)
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "at the key: asked \(field.shell.asks), read \(field.shell.reads)")
        #expect(!Rig.sentTheWindow(field), "at the key, the window went: \(Rig.prompts(field))")
        field.host.answerFieldReads()  // "not a password field", after the key
        let sent = await Rig.sent(field)
        #expect(sent != nil && sent == today.sent, "now: \(sent ?? "nothing sent"); without the feature: \(today.sent ?? "nil")")
        await field.wait(Rig.quiet)
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests: \(Rig.prompts(field))")
        #expect(!Rig.sentTheWindow(field), "the window went: \(Rig.prompts(field))")
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "once the answer came: asked \(field.shell.asks), read \(field.shell.reads)")
    }

    // MARK: - L4: the answer redraws the panel

    /// The pointing request typed and a pause, the answer not in: no second row. The answer comes and no key after it:
    /// the panel is shown with the second row, first and highlighted, the window read on the device and named in it,
    /// nothing sent. ⏎ after that sends the request with the window's text, once.
    @Test(arguments: requests)
    func r10_6_theAnswerRedrawsThePanelWithTheSecondRowWithoutAnEdit(request: Request) async throws {
        let field = Self.lateField()
        Self.write(request, field)
        await field.wait(Rig.quiet)
        #expect(!Rig.everShownSecond(field), "the second row before the answer: \(Rig.shown(field))")
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "before the answer: asked \(field.shell.asks), read \(field.shell.reads)")
        let draft = field.host.composer.draft
        field.host.answerFieldReads()  // "not a password field"; no key after it
        try #require(await field.settle { Rig.secondIndex(field) != nil },
                     "the panel wasn't redrawn with the second row once the answer came: \(Rig.shown(field))")
        #expect(field.host.composer.draft == draft, "\(field.host.composer.draft)")
        #expect(Rig.secondIndex(field) == 0 && Rig.highlighted(field) == Rig.second, "\(Rig.shown(field))")
        #expect(await field.settle { field.shell.reads == 1 && Rig.comment(field).contains(Rig.windowChip) },
                "not read once the answer came: read \(field.shell.reads); \(Rig.shown(field))")
        #expect(field.model.requests.isEmpty, "sent without a key: \(Rig.prompts(field))")
        let sent = await field.returnSends()?.prompt
        #expect(sent?.contains(Rig.windowLine) == true, "⏎ didn't send the window's text: \(sent ?? "nothing sent")")
        await field.wait(Rig.quiet)
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
        #expect(field.shell.asks == 1 && field.shell.reads == 1, "asked \(field.shell.asks), read \(field.shell.reads)")
    }
}
