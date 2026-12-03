import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// WeChat 4.2 (`com.tencent.xinWeChat`): Accessibility tells no focused element, so the shell can't tell whether the field
/// is a password field (`InputSession.PasswordField.unknown`), while the text input protocol (IMK) reads the selection fine.
/// A field not known to be none was never read for the selection, so with "hello" selected the command trigger (`@`, or
/// the owner's `~`) listed nothing acting on it and replaced the selected text. In an app whose Accessibility tells no
/// field, with secure input off, the unknown answer counts as "no password field" for reading the selection (and the
/// field's text for the command), as `no` does in TextEdit. Any other app stays as the owner decided (2026-11-26): unknown
/// is not read. A told password field, or secure input, is never read, WeChat too.
@Suite(.serialized)
struct WeChatSelectionAcceptanceTests {
    static let weChat = "com.tencent.xinWeChat"
    static let other = "com.example.Other"
    static let selected = "hello"

    enum Told { case unknown, yes, no }

    /// A field of `app` with "hello" all selected, English input, `trigger` the command trigger; the shell's answer to
    /// "is this a password field" is `told`; secure input is `secure`.
    func field(app: String, told: Told, trigger: String = "@", secure: Bool = false) -> FakeHost {
        var config = Config.default
        config.uiLanguage = "en"
        config.commandTrigger = trigger
        let fixed = config
        var services = SessionServices(loadSettings: { fixed })
        services.levelOne = { .engine(FakeEngine()) }
        services.programInstalled = { _ in true }
        let host = FakeHost(services: services)
        host.app = app
        host.cannotTellPasswordField = told == .unknown
        host.passwordField = told == .yes
        host.secure = secure
        host.focus()
        host.composer.setInputMode(.english)
        host.document = Self.selected
        host.selection = 0..<(Self.selected as NSString).length
        host.send(.passwordField(told == .unknown ? nil : told == .yes, focus: host.session.fieldSession))
        return host
    }

    func trigger(_ host: FakeHost, _ character: String) {
        host.press(character == "@" ? FakeHost.at : KeyEvent(keyCode: 0, characters: character))
    }

    func shown(_ host: FakeHost) -> String {
        "header \((host.panel?.header ?? []).joined(separator: " / ")) rows \((host.panel?.rows ?? []).map(\.text))"
    }

    // MARK: 1. WeChat, unknown, secure input off

    @Test(arguments: ["@", "~"])
    func weChatsSelectionIsReadAndTheDraftStartsOnIt(_ character: String) async {
        await withInterfaceLanguage("en") {
            let host = field(app: Self.weChat, told: .unknown, trigger: character)
            #expect(host.session.passwordField == .unknown && !host.session.secureInputActive())
            let key = character == "@" ? FakeHost.at : KeyEvent(keyCode: 0, characters: character)
            // Where the key asks for the character before the caret first, told it as the field has it (owner, 2026-12-03:
            // the magic key right after a word reads no selection, `AtWordMagicKeyAcceptanceTests`), then asked again.
            var told = FieldContext(read: .secure)
            var wants = host.session.fieldWants(for: key, given: told)
            if wants.contains(.beforeCaret) {
                told.read.insert(.beforeCaret)
                told.beforeCaret = host.context.beforeCaret
                wants.formUnion(host.session.fieldWants(for: key, given: told))
            }
            #expect(wants.contains(.selection), "the key asks for the selection: \(wants)")
            trigger(host, character)
            #expect(host.composer.selection?.text == Self.selected,
                    "\(String(reflecting: host.composer.selection?.text)) \(shown(host))")
            #expect(host.composer.draftInPanel, "the draft starts on the selection: \(shown(host))")
            #expect(host.panel?.rows.isEmpty == false, "\(shown(host))")
        }
    }

    // MARK: 2. Any other app: unknown stays unread

    @Test(arguments: ["@", "~"])
    func anotherAppsUnknownFieldIsStillNotRead(_ character: String) async {
        await withInterfaceLanguage("en") {
            let host = field(app: Self.other, told: .unknown, trigger: character)
            let wants = host.session.fieldWants(for: character == "@" ? FakeHost.at : KeyEvent(keyCode: 0, characters: character),
                                                given: FieldContext(read: .secure))
            #expect(wants.isDisjoint(with: [.selection, .selectedRange]), "not asked: \(wants)")
            trigger(host, character)
            #expect(host.composer.selection == nil, "\(String(reflecting: host.composer.selection?.text))")
            #expect(!host.composer.draftInPanel)
        }
    }

    // MARK: 3. WeChat, a told password field or secure input: not read

    @Test(arguments: ["@", "~"])
    func weChatWithAToldPasswordFieldIsNotRead(_ character: String) async {
        await withInterfaceLanguage("en") {
            let host = field(app: Self.weChat, told: .yes, trigger: character)
            trigger(host, character)
            #expect(host.composer.selection == nil, "\(String(reflecting: host.composer.selection?.text))")
            #expect(!shown(host).contains(Self.selected), "\(shown(host))")
        }
    }

    @Test(arguments: ["@", "~"])
    func weChatDuringSecureInputIsNotRead(_ character: String) async {
        await withInterfaceLanguage("en") {
            let host = field(app: Self.weChat, told: .unknown, trigger: character, secure: true)
            trigger(host, character)
            #expect(host.composer.selection == nil, "\(String(reflecting: host.composer.selection?.text))")
            #expect(!shown(host).contains(Self.selected), "\(shown(host))")
        }
    }

    // MARK: 4. Esc leaves the selected text as it is (as in TextEdit, where the answer is `no`)

    @Test(arguments: [Told.unknown, Told.no])
    func escLeavesTheSelectedTextAsItIs(_ told: Told) async {
        await withInterfaceLanguage("en") {
            let host = field(app: told == .no ? "com.apple.TextEdit" : Self.weChat, told: told)
            trigger(host, "@")
            #expect(host.composer.selection?.text == Self.selected, "\(shown(host))")
            host.press(FakeHost.escape)
            #expect(host.document == Self.selected, "nothing lost: \(String(reflecting: host.document))")
            #expect(host.panel?.rows.isEmpty ?? true, "\(shown(host))")
        }
    }
}
