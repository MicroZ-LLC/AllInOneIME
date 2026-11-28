import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// A selection of nothing but spaces, tabs and line breaks is no selection, wherever a command reads one: told by the
/// field with the magic key (the text input protocol), or read after it (Accessibility: `Composer.selectionRead`). Slack's
/// empty message field tells its text as "\n", all of it selected (`AXSelectedText` "\n", `AXSelectedTextRange` {0, 1},
/// seen on a real Mac): the magic key there took that line break for a selection, so `~3*7` listed the command on it
/// ("On the selection: … (1 characters)") instead of its value, and Esc after `~tr` put nothing in the field. A selection
/// with anything else in it is kept exactly as read, its spaces too.
@Suite(.serialized)
struct BlankSelectionAcceptanceTests {
    static let slack = "com.tinyspeck.slackmacgap"
    /// Selections with nothing in them but blanks.
    static let blanks = ["\n", " ", " \n\t"]
    /// Selections with something in them: kept as read.
    static let kept = ["a", " a "]

    // MARK: - The composer

    /// A composer that starts a draft with "@" on `text` selected: told with the key, or (`afterKey`) not told then and
    /// read after it, as Accessibility reads it (no range).
    func composer(startedOn text: String, afterKey: Bool) -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.setInputMode(.english)
        let told = Composer.Selection(text: text, range: 0..<(text as NSString).length)
        c.readSelection = { afterKey ? nil : told }
        c.selectionFollows = { afterKey }
        _ = c.handleKeyDown(FakeHost.at)
        if afterKey { _ = c.selectionRead(Composer.Selection(text: text)) }
        return c
    }

    @Test(arguments: blanks, [false, true])
    func aBlankSelectionIsNone(_ blank: String, afterKey: Bool) {
        let c = composer(startedOn: blank, afterKey: afterKey)
        #expect(c.draft == "@" && !c.selectionPending, "\(c.draft)")
        #expect(c.selection == nil, "\(String(reflecting: blank)) read as \(String(reflecting: c.selection?.text))")
        #expect(!c.draftInPanel, "no selection: the draft is in the field, as without one")
    }

    @Test(arguments: kept, [false, true])
    func aSelectionWithTextIsKeptAsRead(_ text: String, afterKey: Bool) {
        let c = composer(startedOn: text, afterKey: afterKey)
        #expect(c.selection?.text == text, "\(String(reflecting: c.selection?.text))")
        #expect(c.draftInPanel)
    }

    // MARK: - Slack's empty message field, through its session

    /// Slack's message field with `selected` its text, all of it selected, the input on English, `trigger` the magic key,
    /// typed: the field tells the selection with the key, or (`afterKey`) tells none then and Accessibility reads it after.
    func slack(selected: String = "\n", trigger: String, afterKey: Bool) -> FakeHost {
        var config = Config.default
        config.uiLanguage = "en"
        config.commandTrigger = trigger
        let fixed = config
        var services = SessionServices(loadSettings: { fixed })
        services.levelOne = { .engine(FakeEngine()) }
        services.programInstalled = { _ in true }
        let host = FakeHost(services: services)
        host.app = Self.slack
        host.focus()
        host.composer.setInputMode(.english)
        host.document = selected
        host.selection = 0..<(selected as NSString).length
        var told = host.context
        if afterKey {
            told.selection = nil
            told.selectionFollows = true
        }
        host.press(trigger == "@" ? FakeHost.at : KeyEvent(keyCode: 0, characters: trigger), with: told)
        return host
    }

    /// What the panel shows: its header lines and rows.
    func shown(_ host: FakeHost) -> String {
        let panel = host.panel
        return "header \((panel?.header ?? []).joined(separator: " / ")) rows \((panel?.rows ?? []).map(\.text))"
    }

    @Test(arguments: ["~", "@"], [false, true])
    func aSumInSlacksEmptyFieldShowsItsValueAndReturnInsertsIt(trigger: String, afterKey: Bool) async {
        await withInterfaceLanguage("en") {
            let host = slack(trigger: trigger, afterKey: afterKey)
            host.type("3*7")
            #expect(host.composer.selection == nil, "\(String(reflecting: host.composer.selection?.text))")
            let header = host.panel?.header ?? []
            #expect(!header.contains { $0.contains("selection") }, "no selection header: \(shown(host))")
            let first = host.panel?.rows.first?.text.trimmingCharacters(in: .whitespaces) ?? ""
            #expect(first.hasPrefix("=") && first.contains("21"), "the value first: \(shown(host))")
            host.press(FakeHost.enter)
            #expect(host.document.trimmingCharacters(in: .whitespacesAndNewlines) == "21", "\(String(reflecting: host.document))")
        }
    }

    @Test(arguments: ["~", "@"], [false, true])
    func escInSlacksEmptyFieldPutsTheTextInAsTyped(trigger: String, afterKey: Bool) async {
        await withInterfaceLanguage("en") {
            let host = slack(trigger: trigger, afterKey: afterKey)
            host.type("tr")
            let listed = host.panel?.rows ?? []
            #expect(!listed.isEmpty, "\(shown(host))")
            host.press(FakeHost.escape)
            #expect(host.document.trimmingCharacters(in: .whitespacesAndNewlines) == trigger + "tr",
                    "as typed: \(String(reflecting: host.document))")
            let left = host.panel?.rows ?? []
            #expect(left.isEmpty, "the rows go: \(shown(host))")
        }
    }

    @Test(arguments: kept, [false, true])
    func aSelectionWithTextInSlackIsStillWorkedOn(_ text: String, afterKey: Bool) async {
        await withInterfaceLanguage("en") {
            let host = slack(selected: text, trigger: "~", afterKey: afterKey)
            #expect(host.composer.selection?.text == text, "\(String(reflecting: host.composer.selection?.text))")
            let header = host.panel?.header ?? []
            #expect(header.contains { $0.contains("selection") }, "the selection's header: \(shown(host))")
            host.press(FakeHost.escape)
            #expect(host.document == text, "Esc leaves the selection as it is: \(String(reflecting: host.document))")
        }
    }
}
