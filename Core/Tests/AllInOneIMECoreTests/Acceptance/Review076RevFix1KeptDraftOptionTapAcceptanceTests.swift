import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Spec (0.7.6 review fix 1, item 5): a draft kept for a field, held by the shell until Accessibility tells the field
// (⌘-Tab away and back), stays held when ⌘ is let go, which does nothing. With `@reply` typed and a tap of Option the
// action key, the shell's read for that modifier change asks whether the field is a password field, and tells it
// "after the change" (passwordFieldFollows): nothing is known of the field yet, so that unknown is no reason to drop
// the draft. A field told to be a password field still drops it, and so does a key typed meanwhile.

@Suite(.serialized)
struct Review076RevFix1KeptDraftOptionTapAcceptanceTests {
    private func host() -> FakeHost {
        var config = Config.default
        config.uiLanguage = "en"
        config.actionKey = .optionTap
        config.setOrder([Language.english, .chinese])
        let fixed = config
        var services = SessionServices(loadSettings: { fixed })
        services.levelOne = { .engine(FakeEngine()) }
        let host = FakeHost(services: services)
        host.focus()
        host.composer.setInputMode(.english)
        return host
    }

    /// An `@reply ok` draft kept, held through the focus back (⌘-Tab).
    private func heldReplyDraft() throws -> FakeHost {
        let host = host()
        host.type("@reply")
        host.press(FakeHost.tab)
        host.type("ok")
        try #require(host.composer.draftCommand == .reply && host.composer.actionKey == .optionTap)
        host.send(.blur)
        try #require(host.session.keepsDraft)
        host.session.holdKeptDraft()
        host.focus()
        try #require(host.session.keepsDraft)
        return host
    }

    private let commandUp = ModifierChange(key: .modifier(.command, .left), modifiers: [], timestamp: 1)

    /// The reproduction: ⌘ let go, the shell's read for it asking about the password field (told after the change).
    @Test func letGoOfCommandWhileThePasswordFieldIsAskedLeavesTheReplyDraftHeld() throws {
        let host = try heldReplyDraft()
        var context = FieldContext(read: [.secure, .passwordField], field: FieldInfo(app: host.app))
        (context.passwordFieldUnknown, context.passwordFieldFollows) = (true, true)
        host.send(.modifiers(commandUp, context))
        #expect(host.session.keepsDraft, "the held draft went on a modifier that does nothing")
        host.releaseKeptDraft()
        #expect(host.composer.isComposing && !host.session.keepsDraft, "the draft doesn't come back")
    }

    /// Must stay: a field told to be a password field drops the draft on the same modifier change.
    @Test func aPasswordFieldToldStillDropsTheReplyDraft() throws {
        let host = try heldReplyDraft()
        var context = FieldContext(read: [.secure, .passwordField], field: FieldInfo(app: host.app, secure: true))
        context.passwordFieldFollows = false
        host.send(.modifiers(commandUp, context))
        #expect(!host.session.keepsDraft)
    }

    /// Must stay: a key typed before the field is told drops the held draft, whatever was asked.
    @Test func aKeyBeforeTheFieldIsToldStillDropsTheReplyDraft() throws {
        let host = try heldReplyDraft()
        var context = FieldContext(read: [.secure, .passwordField], field: FieldInfo(app: host.app))
        (context.passwordFieldUnknown, context.passwordFieldFollows) = (true, true)
        host.appTypesKeys = true
        host.press(KeyEvent(keyCode: 0, characters: "x"), with: context)
        #expect(!host.session.keepsDraft && !host.preedit.contains("ok"), "\(host.preedit)")
    }
}
