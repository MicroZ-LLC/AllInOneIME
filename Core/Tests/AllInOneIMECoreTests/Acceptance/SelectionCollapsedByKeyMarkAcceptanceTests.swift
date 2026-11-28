import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// In an app whose field would act on the command trigger (WeChat: the key leaks into the field), the Mac shell marks the
/// selected text in place during the trigger key and commits it as it was. The text stays, but the field's selection
/// collapses to a caret right after it (`selectedRange` = (upperBound, 0)). That is not a change the user made: at the
/// next key a field reporting the caret at the end of the range the command was started on counts as unchanged. Any other
/// range (a click elsewhere, a caret at the start, another selection) still gives the command up.
@Suite(.serialized)
struct SelectionCollapsedByKeyMarkAcceptanceTests {
    static let weChat = "com.tencent.xinWeChat"
    static let selected = "hello"
    static let range = 0..<5

    /// A WeChat field with "hello" selected and read by IMK, the command started on it with `trigger`.
    func started(trigger: String) -> FakeHost {
        var config = Config.default
        config.uiLanguage = "en"
        config.commandTrigger = trigger
        let fixed = config
        var services = SessionServices(loadSettings: { fixed })
        services.levelOne = { .engine(FakeEngine()) }
        services.programInstalled = { _ in true }
        let host = FakeHost(services: services)
        host.app = Self.weChat
        host.cannotTellPasswordField = true
        host.focus()
        host.composer.setInputMode(.english)
        host.document = Self.selected
        host.selection = Self.range
        host.send(.passwordField(nil, focus: host.session.fieldSession))
        host.press(trigger == "@" ? FakeHost.at : KeyEvent(keyCode: 0, characters: trigger))
        return host
    }

    func shown(_ host: FakeHost) -> String {
        "draftInPanel \(host.composer.draftInPanel) selection \(String(reflecting: host.composer.selection?.text)) "
            + "rows \((host.panel?.rows ?? []).map(\.text))"
    }

    // MARK: 1. The collapsed caret after the selected text: not given up

    @Test(arguments: ["@", "~"])
    func aCaretAtTheEndOfTheSelectedTextDoesNotGiveTheCommandUp(_ character: String) async {
        await withInterfaceLanguage("en") {
            let host = started(trigger: character)
            #expect(host.composer.draftInPanel && host.composer.selection?.text == Self.selected, "starts: \(shown(host))")
            host.selection = 5..<5  // the key mark committed "hello" as it was; the caret sits after it
            host.press(FakeHost.down)
            #expect(host.composer.draftInPanel, "still written in the panel: \(shown(host))")
            #expect(host.composer.selection?.text == Self.selected, "\(shown(host))")
        }
    }

    // MARK: 2. Any other range: given up as today

    @Test(arguments: ["@", "~"], [2..<2, 0..<0, 1..<4])
    func anyOtherRangeGivesTheCommandUp(_ character: String, _ range: Range<Int>) async {
        await withInterfaceLanguage("en") {
            let host = started(trigger: character)
            host.selection = range
            host.press(FakeHost.down)
            #expect(!host.composer.draftInPanel, "given up for \(range): \(shown(host))")
        }
    }

    // MARK: 3. Unchanged: not given up

    @Test(arguments: ["@", "~"])
    func anUnchangedSelectionDoesNotGiveTheCommandUp(_ character: String) async {
        await withInterfaceLanguage("en") {
            let host = started(trigger: character)
            host.selection = Self.range
            host.press(FakeHost.down)
            #expect(host.composer.draftInPanel, "\(shown(host))")
            #expect(host.composer.selection?.text == Self.selected, "\(shown(host))")
        }
    }

    // MARK: 4. Esc with the collapsed caret: the draft ends, the text is untouched

    @Test(arguments: ["@", "~"])
    func escWithTheCollapsedCaretEndsTheDraftAndLeavesTheText(_ character: String) async {
        await withInterfaceLanguage("en") {
            let host = started(trigger: character)
            host.selection = 5..<5
            // The draft is still there, so Esc is its own: the session takes the key (not given up, then Esc to the app).
            let took = host.press(FakeHost.escape)
            #expect(took, "Esc ends the draft, the session takes it")
            #expect(host.document == Self.selected, "nothing typed or lost: \(String(reflecting: host.document))")
            #expect(!host.composer.draftInPanel, "the draft ends: \(shown(host))")
            #expect(host.panel?.rows.isEmpty ?? true, "\(shown(host))")
        }
    }
}
