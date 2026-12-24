import Foundation
import Testing

@Suite(.serialized)
struct Stable079KeptDraftTests {
    static func run(_ way: String) throws -> [String: String] { try ControllerOffMainChild.run("kept-stable079-" + way) }

    @Test func inWeChatsEmptyFieldThatTellsNoCaretTheDraftShowsAgain() throws {
        let report = try Self.run("wechat-untold")
        #expect(report["inputBefore"] == "q" && report["keptOnLeave"] == "true" && report["panelOnLeave"] == "false",
                "premise, a draft kept while another app is in front: \(report)")
        #expect(report["restored"] == "true" && report["input"] == "q", "the draft did not show again: \(report)")
        #expect(report["typed"] == "", "something of the draft went into the field: \(report)")
    }

    @Test(arguments: ["slack-untold", "obsidian-untold"]) func inAnElectronAppThatTellsNoFieldAndNoCaretTheDraftShowsAgain(_ way: String) throws {
        let report = try Self.run(way)
        #expect(report["inputBefore"] == "q" && report["keptOnLeave"] == "true" && report["panelOnLeave"] == "false",
                "premise, a draft kept while another app is in front: \(report)")
        #expect(report["restored"] == "true" && report["input"] == "q", "the draft did not show again: \(report)")
        #expect(report["typed"] == "", "something of the draft went into the field: \(report)")
    }

    @Test(arguments: ["lark-untold", "wechat-elsewhere", "slack-told", "obsidian-told"]) func theDraftStillGoes(_ way: String) throws {
        let report = try Self.run(way)
        #expect(report["inputBefore"] == "q" && report["keptOnLeave"] == "true", "premise, a draft kept: \(report)")
        #expect(report["restored"] == "false" && report["composing"] == "false" && report["kept"] == "false" && report["panel"] == "false",
                "the draft came back: \(report)")
        #expect(report["typed"] == "", "something of the draft went into the field: \(report)")
    }

    static let harness = #"""

    @MainActor
    enum Stable079KeptDrafts {
        static let untold = NSRange(location: NSNotFound, length: NSNotFound)
        static let lark = "com.electron.lark", slack = "com.tinyspeck.slackmacgap", obsidian = "md.obsidian"
        static var controller: AllInOneIMEInputController { OffMain.controller }

        static func run(_ way: String) -> Bool {
            switch way {
            case "kept-stable079-wechat-untold": leaveAndComeBack(caret: untold, back: untold)
            case "kept-stable079-wechat-elsewhere": leaveAndComeBack(caret: NSRange(location: 0, length: 0), back: NSRange(location: 2, length: 0))
            case "kept-stable079-lark-untold": leaveAndComeBack(app: lark, caret: untold, back: untold)
            case "kept-stable079-slack-untold": leaveAndComeBack(app: slack, electron: true, caret: untold, back: untold)
            case "kept-stable079-obsidian-untold": leaveAndComeBack(app: obsidian, electron: true, caret: untold, back: untold)
            case "kept-stable079-slack-told": leaveAndComeBack(app: slack, electron: true, caret: untold, back: untold, told: "B")
            case "kept-stable079-obsidian-told": leaveAndComeBack(app: obsidian, electron: true, caret: untold, back: untold, told: "B")
            default: return false
            }
            return true
        }

        static func leaveAndComeBack(app: String? = nil, electron: Bool = false, caret: NSRange, back: NSRange, told: String? = nil) {
            KeptDrafts.make()
            KeptDrafts.element.set(nil)
            let field = KeptDrafts.weChatField()
            if let app {
                field.app = app
                controller.chromiumApp = { $0 == app }
                controller.electronApp = { electron && $0 == app }
            }
            field.caret = caret
            KeptDrafts.draft(in: field)
            OffMain.pump(10) { DraftKeeper.shared.elementTypedIn(by: controller) != nil }
            OffMain.say("inputBefore", controller.session.panelModel().input?.text ?? "")
            controller.deactivateServer(field)
            OffMain.say("keptOnLeave", controller.session.keepsDraft)
            OffMain.say("panelOnLeave", KeptDrafts.panel)
            field.caret = back
            KeptDrafts.element.set(told)
            controller.activateServer(field)
            OffMain.pump(10) { !controller.session.keepsDraft }
            OffMain.say("restored", KeptDrafts.restored)
            OffMain.say("input", controller.session.panelModel().input?.text ?? "")
            OffMain.say("composing", controller.composer.isComposing)
            OffMain.say("kept", controller.session.keepsDraft)
            OffMain.say("panel", KeptDrafts.panel)
            OffMain.say("typed", field.document)
        }
    }
    """#
}
