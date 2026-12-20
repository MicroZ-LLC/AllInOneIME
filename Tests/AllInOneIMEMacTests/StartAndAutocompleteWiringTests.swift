import AllInOneIMEMac
import Foundation
import Testing

struct StartAndAutocompleteWiringTests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    func code(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.range(of: "//").map { line[..<$0.lowerBound] } ?? line }
            .joined(separator: "\n")
    }

    func block(_ code: String, _ start: String) throws -> String {
        let begin = try #require(code.range(of: start), "no \(start)")
        let lineStart = code[..<begin.lowerBound].lastIndex(of: "\n").map { code.index(after: $0) } ?? code.startIndex
        let indent = String(code[lineStart..<begin.lowerBound].prefix { $0 == " " })
        let rest = code[begin.lowerBound...]
        let end = rest.range(of: "\n" + indent + "}")?.upperBound ?? rest.endIndex
        return String(rest[..<end])
    }

    @Test func stepOneLooksAtTheInputSourceReadOnly() throws {
        let window = try code("Sources/AllInOneIME/StartWindow.swift")
        #expect(!window.contains("check.isEnabled()") && !window.contains("InputSourceCheck.system("), "a registering check on the main thread")
        #expect(!window.contains("InputSourceCheck.state(of:"), "the user's input sources' preferences read on the main thread")
        #expect(window.contains("InputSourceCheck.isEnabledNow("), "step 1 doesn't look read only")
    }

    @Test func theStartSharesSettingsModel() throws {
        let window = try code("Sources/AllInOneIME/StartWindow.swift")
        #expect(!window.contains("SettingsModel()"), "the start builds settings of its own")
        #expect(window.contains("SettingsWindow.shared.settings"), "the start doesn't take Settings' model")
        let settings = try code("Sources/AllInOneIME/SettingsWindow.swift")
        let show = try block(settings, "private func show(opening page: SettingsPage?")
        #expect(show.components(separatedBy: "SettingsModel()").count == 1, "Settings builds a model beside the start's: \(show)")
    }

    @Test func backOnStepThreeTheCLIChosenIsLookedAtAgain() throws {
        let window = try code("Sources/AllInOneIME/StartWindow.swift")
        let refresh = try block(window, "private static func refreshAI(")
        #expect(refresh.contains("pickedCLIShownAgain()"), "the CLI chosen isn't looked at again: \(refresh)")
        let settings = try code("Sources/AllInOneIME/ClaudeSessionSettings.swift")
        let again = try block(settings, "func pickedCLIShownAgain(")
        #expect(again.contains("config.ai.agent") && again.contains("refreshSessions([agent], force: true)"), "\(again)")
    }

    @Test func useMyOwnAIPointsAtACardNotInUse() throws {
        let view = try code("Sources/AllInOneIME/StartView.swift")
        let own = try block(view, "private func ownAI(")
        #expect(!own.contains("card: AIChoice.all.first)"), "the first card, which may be the one in use (collapsed then): \(own)")
        #expect(own.contains("!= settings.config.ai"), "\(own)")
    }

    @Test func theInputMenuAndThePanelGoByTheFastConfig() throws {
        let menu = try code("Sources/AllInOneIME/InputMenu.swift")
        let item = try block(menu, "func addingAutocomplete(to menu: NSMenu)")
        #expect(item.contains("AutocompleteSwitch.shown("), "the input menu's switch doesn't go by the fast config: \(item)")
        #expect(item.contains("shown.available"), "the input menu's switch can be turned on where it can't run: \(item)")
        #expect(!item.contains("AutocompleteSwitch.modelName(current)"), "the menu names the provider, not the fast fallback")
        let panel = try code("Sources/AllInOneIME/FloatingPanel.swift")
        #expect(!panel.contains("AutocompleteSwitch.modelName(LiveConfig.current)"), "the panel names the provider, not the fast fallback")
        #expect(!panel.contains("AutocompleteSwitch.destination(LiveConfig.current)"), "the panel's destination isn't the fast fallback's")
        #expect(panel.contains("AutocompleteSwitch.shown(LiveConfig.current)"), "the panel doesn't go by the fast config")
        let toggle = try block(try code("Sources/AllInOneIME/PanelWidgetExtras.swift"), "struct AutocompleteWidget: View")
        #expect(toggle.contains(".disabled(!panel.autocompleteAvailable)"), "the panel's switch can be turned on where it can't run: \(toggle)")
        let settings = try code("Sources/AllInOneIME/ClaudeSessionSettings.swift")
        #expect(settings.contains("config.fastConfig(aiFacts)"), "Settings goes by another rule than the menu")
    }

    @Test func theProviderNoteIsTrueWithACLIInBothLanguages() throws {
        let note = try block(try code("Sources/AllInOneIME/SettingsSearch.swift"), "var note: String? {")
        let from = try #require(note.range(of: "case .provider:"), "no provider note")
        let line = note[from.lowerBound...].prefix { $0 != "}" }.components(separatedBy: "\n        case ").first ?? ""
        #expect(!line.contains("所有 AI 功能都用它") && !line.localizedCaseInsensitiveContains("every AI feature")
                    && !line.localizedCaseInsensitiveContains("all the AI features"), "\(line)")
    }
}

struct InputSourceReadOnlyTests {
    static let id = "com.allinoneime.inputmethod.AllInOneIME"

    @Test func enabledAsItselfOnly() {
        func state(_ registered: Bool, _ enabled: Bool, _ bundle: String?) -> InputSourceState {
            InputSourceState(registered: registered, enabled: enabled, listed: false, bundleID: bundle)
        }
        #expect(InputSourceCheck.isEnabledNow(Self.id, as: state(true, true, Self.id)))
        #expect(InputSourceCheck.isEnabledNow(Self.id, as: state(true, true, nil)))
        #expect(!InputSourceCheck.isEnabledNow(Self.id, as: state(true, false, Self.id)))
        #expect(!InputSourceCheck.isEnabledNow(Self.id, as: state(false, false, nil)), "not registered yet: not added")
        #expect(!InputSourceCheck.isEnabledNow(Self.id, as: state(true, true, "com.example.inputmethod.Old")))
    }

    @Test @MainActor func aSourceThatIsntThereIsNotEnabledAtOnce() {
        let start = Date()
        #expect(!InputSourceCheck.isEnabledNow("com.example.inputmethod.NotInstalled"))
        #expect(Date().timeIntervalSince(start) < 0.5)
    }
}
