import Foundation
import Testing

@Suite(.serialized)
struct DraftClickAwayTests {
    static func run(_ way: String) throws -> [String: String] { try ControllerOffMainChild.run("kept-click-" + way) }

    @Test(arguments: ["another-app", "another-app-pinyin"]) func aClickInAnotherAppKeepsTheDraftForItsField(_ way: String) throws {
        let report = try Self.run(way)
        #expect(report["inputBefore"]?.isEmpty == false && report["told"] == "true", "premise, a draft in a field that is told: \(report)")
        #expect(report["composingAfterClick"] == "true", "the click itself ended the draft: \(report)")
        #expect(report["keptOnLeave"] == "true" && report["panelOnLeave"] == "false",
                "the draft was not kept as its field lost the focus: \(report)")
        #expect(report["restored"] == "true" && report["input"] == report["inputBefore"], "the draft did not show again: \(report)")
        #expect(report["typed"] == "", "something of the draft went into the field: \(report)")
    }

    @Test(arguments: ["back-click-first", "back-focus-first"]) func theClickThatComesBackLeavesTheDraft(_ way: String) throws {
        let report = try Self.run(way)
        #expect(report["inputBefore"] == "q" && report["keptOnLeave"] == "true", "premise, a draft kept: \(report)")
        #expect(report["keptAfterClickBack"] == "true", "the click back into the field dropped it: \(report)")
        #expect(report["restored"] == "true" && report["input"] == "q" && report["typed"] == "", "the draft did not show again: \(report)")
    }

    @Test func aClickInAnotherAppThatLeavesTheFocusLeavesTheDraftLive() throws {
        let report = try Self.run("focus-stays")
        let unclicked = try Self.run("no-click")
        #expect(report["inputBefore"] == "q" && report["told"] == "true", "premise, a draft in a field that is told: \(report)")
        #expect(report["composingAfterClick"] == "true" && report["kept"] == "false" && report["panel"] == "true",
                "the draft is no longer live: \(report)")
        #expect(unclicked["inputAfterKey"]?.hasSuffix("qw") == true, "premise, a key that goes on with the draft: \(unclicked)")
        #expect(report["inputAfterKey"] == unclicked["inputAfterKey"], "the next key did not go on with the draft: \(report)")
        #expect(report["typed"] == "", "something of the draft went into the field: \(report)")
    }

    @Test(arguments: ["same-app", "same-app-behind", "unknown"]) func aClickInTheSameAppOrAnUnknownOneDropsTheDraft(_ way: String) throws {
        let report = try Self.run(way)
        #expect(report["inputBefore"] == "q" && report["told"] == "true", "premise, a draft in a field that is told: \(report)")
        #expect(report["composingAfterClick"] == "false" && report["keptOnLeave"] == "false", "the draft outlived the click: \(report)")
        #expect(report["restored"] == "false" && report["composing"] == "false" && report["panel"] == "false", "the draft came back: \(report)")
    }

    @Test func aClickInAnotherAppStillDropsARecording() throws {
        let report = try Self.run("recording")
        #expect(report["told"] == "true" && report["composingBefore"] == "false" && report["listening"] == "true",
                "premise, a recording in a field that is told: \(report)")
        #expect(report["listeningAfterClick"] == "false", "the recording went on: \(report)")
    }

    static let harness = #"""

    protocol ClickedProcessBefore {}
    extension ClickedProcessBefore {
        var clickedProcess: @MainActor (CGPoint) -> pid_t? {
            get { { _ in nil } }
            set {}
        }
    }
    extension DraftKeeperReaders: ClickedProcessBefore {}

    protocol PointerDownBefore {}
    extension PointerDownBefore where Self: AllInOneIMEInputController {
        @MainActor func pointerDown(at location: CGPoint?) { pointerDown() }
    }
    extension AllInOneIMEInputController: PointerDownBefore {}

    final class ClickAwayPinyin: PinyinEngine {
        var rawInput = ""
        private var ascii = false

        func processKey(_ keycode: Int32, mask: Int32) -> Bool {
            guard !ascii, mask == 0, (0x61...0x7A).contains(keycode) else { return false }
            rawInput.append(Character(Unicode.Scalar(UInt8(keycode))))
            return true
        }

        func snapshot() -> EngineSnapshot {
            EngineSnapshot(isComposing: !rawInput.isEmpty, preedit: rawInput, cursor: rawInput.count,
                           candidates: rawInput.isEmpty ? [] : [EngineCandidate(label: "1", text: "你好")], isAsciiMode: ascii)
        }

        func takeCommit() -> String? { nil }
        func selectCandidate(onPage index: Int) -> Bool { false }
        func commitComposition() -> String? { nil }
        func clearComposition() { rawInput = "" }
        func setAsciiMode(_ on: Bool) { ascii = on }
    }

    @MainActor
    enum DraftClickAway {
        static let app: pid_t = 101
        static let anotherApp: pid_t = 202
        static var controller: AllInOneIMEInputController { OffMain.controller }
        static var input: String { controller.session.panelModel().input?.text ?? "" }

        static func run(_ way: String) -> Bool {
            switch way {
            case "kept-click-another-app": leaveByClick(in: anotherApp, front: app)
            case "kept-click-another-app-pinyin": leaveByClick(in: anotherApp, front: app, pinyin: true)
            case "kept-click-back-click-first": comeBackByClick(clickFirst: true)
            case "kept-click-back-focus-first": comeBackByClick(clickFirst: false)
            case "kept-click-focus-stays": focusStays(clicked: true)
            case "kept-click-no-click": focusStays(clicked: false)
            case "kept-click-same-app": leaveByClick(in: app, front: app)
            case "kept-click-same-app-behind": leaveByClick(in: app, front: 303)
            case "kept-click-unknown": leaveByClick(in: nil, front: app)
            case "kept-click-recording": recording()
            default: return false
            }
            return true
        }

        static func inFront(_ process: pid_t) {
            DraftKeeper.shared.readers.frontmostProcess = { process }
        }

        static func click(in process: pid_t?) {
            DraftKeeper.shared.readers.clickedProcess = { _ in process }
            controller.pointerDown(at: CGPoint(x: 40, y: 40))
        }

        static func usePinyin() {
            var config = Config.default
            config.setOrder([Language.chinese, .english])
            config.autocomplete = false
            config.findRaycastScripts = false
            let (settings, engine) = (config, ClickAwayPinyin())
            controller.services.loadSettings = { settings }
            controller.services.levelOne = { .engine(engine) }
            controller.services.engineIsValid = { _ in true }
            controller.services.usableLanguages = { $0 }
            controller.services.englishDictionary = { nil }
            controller.applySettings()
            controller.ensureEngine()
        }

        static func draft(front: pid_t, pinyin: Bool = false) -> OffMainField {
            KeptDrafts.make()
            if pinyin { usePinyin() }
            inFront(front)
            KeptDrafts.element.set("A", process: app)
            let field = OffMainField()
            if pinyin {
                controller.activateServer(field)
                let keys: [(String, UInt16)] = [("n", 45), ("i", 34), ("h", 4), ("a", 0), ("o", 31)]
                for (letter, code) in keys { KeptDrafts.press(letter, code: code, on: controller, into: field) }
            } else {
                KeptDrafts.draft(in: field)
            }
            OffMain.say("told", OffMain.pump(10) { DraftKeeper.shared.elementTypedIn(by: controller) != nil })
            OffMain.say("inputBefore", input)
            return field
        }

        static func leave(_ field: OffMainField, byClickIn process: pid_t?) {
            click(in: process)
            OffMain.say("composingAfterClick", controller.composer.isComposing)
            inFront(anotherApp)
            controller.deactivateServer(field)
            OffMain.say("keptOnLeave", controller.session.keepsDraft)
            OffMain.say("panelOnLeave", KeptDrafts.panel)
        }

        static func settle(_ field: OffMainField) {
            OffMain.pump(10) { !controller.session.keepsDraft }
            OffMain.say("restored", KeptDrafts.restored)
            OffMain.say("input", input)
            OffMain.say("composing", controller.composer.isComposing)
            OffMain.say("panel", KeptDrafts.panel)
            OffMain.say("typed", field.document)
        }

        static func leaveByClick(in process: pid_t?, front: pid_t, pinyin: Bool = false) {
            let field = draft(front: front, pinyin: pinyin)
            leave(field, byClickIn: process)
            inFront(front)
            controller.activateServer(field)
            settle(field)
        }

        static func comeBackByClick(clickFirst: Bool) {
            let field = draft(front: app)
            leave(field, byClickIn: anotherApp)
            if clickFirst { click(in: app) }
            inFront(app)
            controller.activateServer(field)
            if !clickFirst { click(in: app) }
            OffMain.say("keptAfterClickBack", controller.session.keepsDraft)
            settle(field)
        }

        static func focusStays(clicked: Bool) {
            let field = draft(front: app)
            if clicked { click(in: anotherApp) }
            OffMain.say("composingAfterClick", controller.composer.isComposing)
            OffMain.say("kept", controller.session.keepsDraft)
            OffMain.say("panel", KeptDrafts.panel)
            KeptDrafts.press("w", code: 13, on: controller, into: field)
            OffMain.say("inputAfterKey", input)
            OffMain.say("typed", field.document)
        }

        static func recording() {
            let field = draft(front: app)
            KeptDrafts.press("\u{1B}", code: 53, on: controller, into: field)
            OffMain.say("composingBefore", controller.composer.isComposing)
            let composer = controller.composer, control: Modifiers = [.control, .leftControl]
            composer.voiceEnabled = true
            _ = composer.handleFlagsChanged(key: .function, modifiers: .function, timestamp: 1000)
            _ = composer.handleFlagsChanged(key: .modifier(.control, .left), modifiers: control.union(.function), timestamp: 1000.05)
            _ = composer.handleFlagsChanged(key: .function, modifiers: control, timestamp: 1000.1)
            _ = composer.handleFlagsChanged(key: .modifier(.control, .left), modifiers: [], timestamp: 1000.15)
            OffMain.say("listening", composer.listensHandsFree)
            click(in: anotherApp)
            OffMain.say("listeningAfterClick", composer.voice != .off)
        }
    }
    """#
}
