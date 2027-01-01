import Foundation
import Testing

@Suite(.serialized)
struct StartKeysTests {
    @Test(arguments: [("sum", "200*15%"), ("chinese", "明天下午三点开会")])
    func anExampleOpensTheListInsteadOfGoingInAsText(_ way: String, _ example: String) throws {
        let report = try ControllerOffMainChild.run("start-keys-" + way)
        #expect(report["field"] == "true", "premise, the input method is in the guide's field: \(report)")
        #expect(report["elsewhere"] == "false", "another app's field is taken for the guide's: \(report)")
        #expect(report["draft"] == "true" && report["panel"] == "true", "no list opened: \(report)")
        #expect(report["input"] == "＠" + example, "the list isn't about the example: \(report)")
        #expect(report["typed"] == "", "the example went into the field as text: \(report)")
    }

    private static let source = ControllerOffMainChild.repository.appendingPathComponent("Sources/AllInOneIME/StartKeys.swift").path

    static let harness = #"""

    @MainActor
    enum StartKeysRound {
        static func type(_ text: String) {
            KeptDrafts.make()
            let field = OffMainField()
            OffMain.controller.clientOverride = field
            OffMain.controller.activateServer(field)
            give(text, field)
            OffMain.pump(0.3)
            OffMain.say("draft", OffMain.controller.composer.isComposing)
            OffMain.say("panel", KeptDrafts.panel)
            OffMain.say("input", OffMain.controller.session.panelModel().input?.text ?? "")
            OffMain.say("typed", field.document)
        }

        static func give(_ text: String, _ field: OffMainField) {
    \#(FileManager.default.fileExists(atPath: source) ? giving : "")
        }
    }

    """#

    private static let giving = #"""
            OffMain.say("field", StartKeys.field(of: field.app) === OffMain.controller)
            OffMain.say("elsewhere", StartKeys.field(of: "com.example.other") != nil)
            for stroke in StartModel.strokes(for: text, cancelFirst: false) {
                let units = Array(stroke.characters.utf16)
                guard let event = CGEvent(keyboardEventSource: nil, virtualKey: stroke.keyCode, keyDown: true) else { continue }
                event.flags = stroke.shift ? .maskShift : []
                event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
                StartKeys.give(event, to: StartKeys.field(of: field.app)) { field.document += $0 }
            }
    """#
}
