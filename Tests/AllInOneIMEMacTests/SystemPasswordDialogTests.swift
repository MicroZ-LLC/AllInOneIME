import Foundation
import Testing

@Suite(.serialized)
struct SystemPasswordDialogTests {
    static func run(_ way: String) throws -> [String: String] { try ControllerOffMainChild.run("system-password-" + way) }

    @Test(arguments: ["settings", "settings-before-secure-input", "settings-unknown-holder", "administrator", "login-window", "service-in-front",
                      "terminal", "terminal-held-elsewhere"])
    func aPasswordGoesInAsTypedAndNeverShows(_ way: String) throws {
        let report = try Self.run(way)
        #expect(report["composed"] == "false", "the password was composed: \(report)")
        #expect(report["shown"] == "", "the candidate panel showed the password: \(report)")
        #expect(report["typed"] == "nihao", "the keys did not go in as typed: \(report)")
    }

    @Test(arguments: ["app-behind", "spotlight-over-terminal", "administrator-name"])
    func whatIsNoPasswordIsStillComposed(_ way: String) throws {
        let report = try Self.run(way)
        #expect(report["composed"] == "true" && report["shown"] == "nihao" && report["typed"] == "", "\(report)")
    }

    static let harness = #"""

    protocol SecureInputAppsBefore {}
    extension SecureInputAppsBefore {
        static var frontmost: () -> pid_t? {
            get { { nil } }
            set {}
        }
        static var bundleID: (pid_t) -> String? {
            get { { _ in nil } }
            set {}
        }
    }
    extension SecureInput: SecureInputAppsBefore {}

    @MainActor
    enum SystemPasswordDialog {
        static let settings = "com.apple.systempreferences"
        static let dialog = "com.apple.LocalAuthenticationRemoteService"
        static let terminal = "com.apple.Terminal"

        static func run(_ way: String) -> Bool {
            switch way {
            case "system-password-settings": type(into: dialog, holder: settings, inFront: false)
            case "system-password-settings-before-secure-input": type(into: dialog, holder: nil, inFront: false)
            case "system-password-settings-unknown-holder": type(into: dialog, holder: "", inFront: false)
            case "system-password-administrator": type(into: "com.apple.SecurityAgent", holder: settings, inFront: false)
            case "system-password-login-window": type(into: "com.apple.loginwindow", holder: settings, inFront: false)
            case "system-password-service-in-front": type(into: "com.example.service", holder: settings, inFront: true)
            case "system-password-terminal": type(into: terminal, holder: terminal, inFront: true)
            case "system-password-terminal-held-elsewhere": type(into: terminal, holder: settings, inFront: false)
            case "system-password-app-behind": type(into: "com.example.notes", holder: settings, inFront: false)
            case "system-password-spotlight-over-terminal": type(into: "com.apple.Spotlight", holder: terminal, inFront: true)
            case "system-password-administrator-name": type(into: "com.apple.SecurityAgent", holder: nil, inFront: false)
            default: return false
            }
            return true
        }

        static func type(into app: String, holder: String?, inFront: Bool) {
            KeptDrafts.make()
            DraftClickAway.usePinyin()
            let behind = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier ?? 1
            SecureInput.probe = { holder.map { name in { name.isEmpty ? -1 : behind } } }
            SecureInput.bundleID = { _ in holder }
            SecureInput.frontmost = { inFront ? behind : 1 }
            OffMain.controller.services.secureInputActive = { SecureInput.isOn }
            let field = OffMainField()
            field.app = app
            OffMain.controller.activateServer(field)
            var composed = false
            let keys: [(String, UInt16)] = [("n", 45), ("i", 34), ("h", 4), ("a", 0), ("o", 31)]
            for (letter, code) in keys {
                KeptDrafts.press(letter, code: code, on: OffMain.controller, into: field)
                composed = composed || OffMain.controller.composer.isComposing
            }
            OffMain.pump(0.1)
            OffMain.say("composed", composed)
            OffMain.say("shown", DraftClickAway.input)
            OffMain.say("typed", field.document)
        }
    }

    """#
}
