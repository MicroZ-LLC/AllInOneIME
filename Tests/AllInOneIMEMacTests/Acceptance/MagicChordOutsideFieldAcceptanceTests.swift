import Foundation
import Testing

@Suite(.serialized)
struct MagicChordOutsideFieldAcceptanceTests {
    private func expectAll(_ way: String, _ names: [String], _ comment: Comment) throws {
        let report = try ControllerOffMainChild.run(way)
        for name in names {
            #expect(report[name] == "true", "\(name): \(comment) \(report)")
        }
        #expect(report["onMain"] == "0", "Accessibility was asked on the main thread: \(report)")
    }

    @Test func theChordPassesWhereTheFocusIsKnownNotToBeATextField() throws {
        try expectAll("tap-outside-passes",
                      ["list", "outline", "table", "browser", "button", "calculatorWindow", "groupWithButtons",
                       "desktopWithIcons", "emptyDesktop", "slider", "controlVStillAsked"],
                      "the chord was kept outside a text field")
    }

    @Test func theChordStaysKeptInTextFieldsAndPlacesThatMayBeOne() throws {
        try expectAll("tap-outside-kept-fields",
                      ["textField", "textArea", "comboBox", "searchField", "webArea", "listInWebArea", "customEditorWindow",
                       "windowWithEmptyGroup", "emptyGroup", "groupNamingSelection", "settableGroup", "editableAncestor", "editableCell"],
                      "the chord reached the app")
    }

    @Test func theChordStaysKeptWhereTheFocusIsNotKnown() throws {
        try expectAll("tap-outside-kept-unknown",
                      ["roleUnread", "parentUnread", "unknownRole", "noFocus", "focusUnread", "untrusted", "terminal", "weChat"],
                      "the chord reached the app")
    }

    @Test func aKeyThatMayMoveTheFocusHasItReadAgain() throws {
        try expectAll("tap-outside-follow-keys",
                      ["commandListPassed", "commandKeyPassed", "keptAtOnceAfterCommand", "keptLaterAfterCommand",
                       "keptAtOnceAfterTab", "keptAtOnceAfterLetter", "listAgainAfterCommand", "escPassed", "passesAfterEsc",
                       "returnListPassed", "keptAfterDelayedRename"],
                      "the answer didn't follow the focus")
    }

    @Test func aMouseDownHasTheFocusReadAgain() throws {
        try expectAll("tap-outside-follow-pointer",
                      ["listPassed", "keptAtOnce", "keptLater", "passesAfterClickOnList"],
                      "the answer didn't follow the focus")
    }

    @Test func withThePanelOpenEveryKeyIsOursOutsideATextField() throws {
        try expectAll("tap-outside-panel", ["listPassed", "draft", "chordKept", "wantsKeys", "letterKept"],
                      "a key of the open panel reached the app")
    }

    @Test func nothingIsAskedWithoutAReason() throws {
        try expectAll("tap-outside-quiet",
                      ["askedInList", "quietInList", "quietWhileTyping", "noneWithoutChord"],
                      "Accessibility was asked without a reason")
    }

    @Test func withoutALauncherOnTheCombinationItIsOursOutsideTextFields() throws {
        let places = ["list", "outline", "buttons", "desktop"]
        try expectAll("tap-outside-no-launcher",
                      ["none", "otherCombination", "extraModifier"].flatMap { launcher in places.map { "\(launcher)-\($0)" } },
                      "the chord was left to a launcher that isn't there")
    }

    @Test func aLauncherThatQuitsLeavesTheCombinationToUsFromTheNextFocusRead() throws {
        try expectAll("tap-outside-launcher-quits",
                      ["passedBeforeClick", "keptAfterQuitAndClick", "passedBeforeActivation", "keptAfterQuitAndActivation"],
                      "the answer didn't follow the launcher")
    }

    static let fakeAccessibility = #"""
    import AppKit
    import ApplicationServices
    import os

    struct FakeNode {
        var role: String
        var subrole: String?
        var names: [String] = []
        var settable = false
        var selection = false
        var editableAncestor = false
        var failing: Set<String> = []
        var focused = false
        var children: [FakeNode] = []
    }

    enum FakeAX {
        struct Stored {
            var node: FakeNode
            var parent: pid_t?
            var children: [pid_t] = []
        }
        struct State {
            var nodes: [pid_t: Stored] = [:]
            var next: pid_t = 900_001
            var active = false
            var trusted = true
            var focus: pid_t?
            var window: pid_t?
            var focusError = AXError.noValue
            var finder: pid_t = 0
            var focusRequests = 0
            var onMain = 0
        }
        static let app: pid_t = 900_000
        static let state = OSAllocatedUnfairLock(initialState: State())

        static func set(_ top: FakeNode, focusError: AXError = .noValue, trusted: Bool = true) {
            let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.processIdentifier ?? 0
            state.withLock { state in
                (state.active, state.trusted, state.focus, state.window) = (true, trusted, nil, nil)
                (state.focusError, state.finder) = (focusError, finder)
                state.nodes = [app: Stored(node: FakeNode(role: "AXApplication"), parent: nil)]
                let added = add(top, under: app, to: &state)
                state.nodes[app]?.children = [added]
                if top.role == "AXWindow" { state.window = added }
            }
        }

        private static func add(_ node: FakeNode, under parent: pid_t, to state: inout State) -> pid_t {
            let id = state.next
            state.next += 1
            state.nodes[id] = Stored(node: node, parent: parent)
            if node.focused { state.focus = id }
            let children = node.children.map { add($0, under: id, to: &state) }
            state.nodes[id]?.children = children
            return id
        }

        static var focusRequests: Int { state.withLock { $0.focusRequests } }
        static var onMain: Int { state.withLock { $0.onMain } }

        static func id(_ element: AXUIElement) -> pid_t? {
            guard state.withLock({ $0.active }) else { return nil }
            if CFEqual(element, AXUIElementCreateSystemWide()) { return app }
            var pid: pid_t = 0
            _ = ApplicationServices.AXUIElementGetPid(element, &pid)
            return state.withLock { $0.nodes[pid] == nil ? app : pid }
        }

        static func element(_ id: pid_t) -> AXUIElement {
            AXUIElementCreateApplication(id == app ? state.withLock { $0.finder } : id)
        }

        static func copy(_ id: pid_t, _ name: String) -> (AXError, CFTypeRef?) {
            let onMain = Thread.isMainThread
            let (snapshot, stored) = state.withLock { state -> (State, Stored?) in
                if name == "AXFocusedUIElement" { state.focusRequests += 1 }
                if onMain, name == "AXFocusedUIElement" || name == "AXRole" { state.onMain += 1 }
                return (state, state.nodes[id])
            }
            guard let stored else { return (.invalidUIElement, nil) }
            let node = stored.node
            if node.failing.contains(name) { return (.cannotComplete, nil) }
            func one(_ id: pid_t?) -> (AXError, CFTypeRef?) { id.map { (.success, element($0)) } ?? (.noValue, nil) }
            switch name {
            case "AXFocusedApplication": return one(app)
            case "AXFocusedUIElement": return snapshot.focus.map { one($0) } ?? (snapshot.focusError, nil)
            case "AXFocusedWindow": return one(snapshot.window)
            case "AXWindow", "AXTopLevelUIElement": return one(snapshot.window)
            case "AXRole": return (.success, node.role as CFString)
            case "AXSubrole": return (node.subrole == nil ? .attributeUnsupported : .success, node.subrole.map { $0 as CFString })
            case "AXParent": return stored.parent.map { one($0) } ?? (.attributeUnsupported, nil)
            case "AXChildren": return (.success, stored.children.map { element($0) } as CFArray)
            case "AXEditableAncestor": return node.editableAncestor ? one(stored.parent) : (.attributeUnsupported, nil)
            case "AXSelectedTextRange":
                guard node.selection else { return (.attributeUnsupported, nil) }
                var range = CFRange(location: FakeBox.caret, length: FakeBox.selected)
                return (.success, AXValueCreate(.cfRange, &range))
            default: return FakeBox.copy(node, name) ?? (node.names.contains(name) ? .noValue : .attributeUnsupported, nil)
            }
        }
    }

    func AXIsProcessTrusted() -> Bool {
        let fake = FakeAX.state.withLock { $0.active ? $0.trusted : nil }
        return fake ?? ApplicationServices.AXIsProcessTrusted()
    }

    func AXUIElementCopyAttributeValue(_ element: AXUIElement, _ attribute: CFString,
                                       _ value: UnsafeMutablePointer<CFTypeRef?>) -> AXError {
        guard let id = FakeAX.id(element) else { return ApplicationServices.AXUIElementCopyAttributeValue(element, attribute, value) }
        let (error, found) = FakeAX.copy(id, attribute as String)
        value.pointee = found
        return error
    }

    func AXUIElementCopyMultipleAttributeValues(_ element: AXUIElement, _ attributes: CFArray,
                                                _ options: AXCopyMultipleAttributeOptions,
                                                _ values: UnsafeMutablePointer<CFArray?>) -> AXError {
        guard let id = FakeAX.id(element) else {
            return ApplicationServices.AXUIElementCopyMultipleAttributeValues(element, attributes, options, values)
        }
        var list: [AnyObject] = []
        for name in (attributes as? [String]) ?? [] {
            var (error, found) = FakeAX.copy(id, name)
            if let found { list.append(found) } else if let failed = AXValueCreate(.axError, &error) { list.append(failed) }
        }
        values.pointee = list as CFArray
        return .success
    }

    func AXUIElementCopyAttributeNames(_ element: AXUIElement, _ names: UnsafeMutablePointer<CFArray?>) -> AXError {
        guard let id = FakeAX.id(element) else { return ApplicationServices.AXUIElementCopyAttributeNames(element, names) }
        guard let node = FakeAX.state.withLock({ $0.nodes[id]?.node }) else { return .invalidUIElement }
        names.pointee = (["AXRole", "AXParent", "AXChildren"] + node.names) as CFArray
        return .success
    }

    func AXUIElementIsAttributeSettable(_ element: AXUIElement, _ attribute: CFString,
                                        _ settable: UnsafeMutablePointer<DarwinBoolean>) -> AXError {
        guard let id = FakeAX.id(element) else {
            return ApplicationServices.AXUIElementIsAttributeSettable(element, attribute, settable)
        }
        let node = FakeAX.state.withLock { $0.nodes[id]?.node }
        settable.pointee = DarwinBoolean(node?.settable == true && attribute as String == "AXValue")
        return node == nil ? .invalidUIElement : .success
    }

    func AXUIElementGetPid(_ element: AXUIElement, _ pid: UnsafeMutablePointer<pid_t>) -> AXError {
        guard let id = FakeAX.id(element), id != FakeAX.app else { return ApplicationServices.AXUIElementGetPid(element, pid) }
        pid.pointee = FakeAX.state.withLock { $0.finder }
        return .success
    }

    func AXUIElementSetMessagingTimeout(_ element: AXUIElement, _ timeoutInSeconds: Float) -> AXError {
        guard FakeAX.id(element) != nil else { return ApplicationServices.AXUIElementSetMessagingTimeout(element, timeoutInSeconds) }
        return .success
    }
    """#

    static let harness = #"""

    @MainActor
    enum OutsideTap {
        static var field: OffMainField { TakeoverTap.field }

        static func run(_ way: String) {
            KeyGuard.shared.installTestPort()
            UpdateController.shared.checksInBackground = false
            TakeoverTap.standInClient()
            field.app = "com.apple.finder"
            OffMain.controller.passwordField = { false }
            configure(TakeoverTap.config)
            launcher([.option])
            switch way {
            case "tap-outside-passes": passes()
            case "tap-outside-kept-fields": keptFields()
            case "tap-outside-kept-unknown": keptUnknown()
            case "tap-outside-follow-keys": followKeys()
            case "tap-outside-follow-pointer": followPointer()
            case "tap-outside-panel": panel()
            case "tap-outside-quiet": quiet()
            case "tap-outside-no-launcher": noLauncher()
            case "tap-outside-launcher-quits": launcherQuits()
            default: exit(3)
            }
            OffMain.say("onMain", FakeAX.onMain)
        }

        static func configure(_ config: Config) {
            OffMain.controller.services.loadSettings = { config }
            OffMain.controller.applySettings()
        }


        static func launcher(_ combinations: [Modifiers]) {
            let running = combinations.map {
                LauncherHotkey(bundleID: LauncherHotkeys.raycastID, name: "Raycast", keyCode: 49, modifiers: $0)
            }
            LauncherHotkeys.running.withLock { $0 = { running } }
        }

        static func node(_ role: String, _ subrole: String? = nil, focused: Bool = false,
                         children: [FakeNode] = []) -> FakeNode {
            FakeNode(role: role, subrole: subrole, focused: focused, children: children)
        }

        static var title: [FakeNode] {
            ["AXCloseButton", "AXMinimizeButton", "AXZoomButton", "AXFullScreenButton"].map { node("AXButton", $0) }
                + [node("AXStaticText")]
        }

        static func window(_ content: FakeNode...) -> FakeNode { node("AXWindow", "AXStandardWindow", children: title + content) }

        static func focused(_ role: String, _ subrole: String? = nil) -> FakeNode { window(node(role, subrole, focused: true)) }

        static func buttons() -> [FakeNode] { [node("AXButton"), node("AXButton")] }

        static func group(_ change: (inout FakeNode) -> Void = { _ in }) -> FakeNode {
            var made = node("AXGroup", focused: true, children: buttons())
            change(&made)
            return window(made)
        }

        static func desktop(icons: Bool) -> FakeNode {
            var made = node("AXGroup", focused: true, children: icons ? [node("AXImage"), node("AXImage")] : [])
            made.selection = true
            made.names = ["AXValue"]
            return node("AXScrollArea", children: [made])
        }

        static var list: FakeNode { focused("AXList") }
        static var text: FakeNode { focused("AXTextField") }


        static func activate(_ tree: FakeNode, focusError: AXError = .noValue, trusted: Bool = true) {
            OffMain.controller.deactivateServer(field)
            FakeAX.set(tree, focusError: focusError, trusted: trusted)
            OffMain.controller.activateServer(field)
        }

        static func wouldPass() -> Bool {
            keyTap.state.withLock { state in
                var copy = state
                return copy.route(keyDown: true, keyCode: 49, flags: CGEventFlags.maskAlternate.rawValue) == .pass
            }
        }

        static func passesNow() -> Bool {
            _ = OffMain.pump(3) { wouldPass() }
            let down = TakeoverTap.pressed(), repeated = TakeoverTap.pressed(repeated: true)
            let up = TakeoverTap.pressed(down: false)
            return !down && !repeated && !up
        }

        static func keptNow() -> Bool {
            let down = TakeoverTap.pressed(), up = TakeoverTap.pressed(down: false)
            return down && up
        }

        static func wait(_ seconds: TimeInterval) { _ = OffMain.pump(seconds) { false } }

        static func typed(_ code: CGKeyCode, _ flags: CGEventFlags = []) -> Bool {
            let down = TakeoverTap.pressed(code, flags: flags), up = TakeoverTap.pressed(code, down: false, flags: flags)
            return !down && !up
        }


        static func passes() {
            let calculator = node("AXWindow", "AXStandardWindow", children: title + [node("AXGroup", children: buttons())])
            var calculatorFocused = calculator
            calculatorFocused.focused = true
            let variants: [(String, FakeNode)] = [
                ("list", list), ("outline", focused("AXOutline")), ("table", focused("AXTable")),
                ("browser", focused("AXBrowser")), ("button", focused("AXButton")),
                ("calculatorWindow", calculatorFocused), ("groupWithButtons", group()),
                ("desktopWithIcons", desktop(icons: true)), ("emptyDesktop", desktop(icons: false))]
            var slider = node("AXSlider", focused: true)
            (slider.names, slider.settable) = (["AXValue"], true)
            for (name, tree) in variants + [("slider", window(slider))] {
                activate(tree)
                OffMain.say(name, passesNow())
            }
            activate(list)
            wait(1.5)
            let route = keyTap.state.withLock { state in
                var copy = state
                return copy.route(keyDown: true, keyCode: 9, flags: CGEventFlags.maskControl.rawValue)
            }
            OffMain.say("controlVStillAsked", route == .askMain)
        }

        static func keep(_ name: String, _ tree: FakeNode, focusError: AXError = .noValue, trusted: Bool = true) {
            activate(tree, focusError: focusError, trusted: trusted)
            wait(1.5)
            OffMain.say(name, keptNow())
        }

        static func keptFields() {
            keep("textField", text)
            keep("textArea", focused("AXTextArea"))
            keep("comboBox", focused("AXComboBox"))
            keep("searchField", focused("AXTextField", "AXSearchField"))
            keep("webArea", focused("AXWebArea"))
            keep("listInWebArea", window(node("AXWebArea", children: [node("AXList", focused: true)])))
            var editor = node("AXWindow", "AXStandardWindow", children: title)
            editor.focused = true
            keep("customEditorWindow", editor)
            editor.children.append(node("AXGroup"))
            keep("windowWithEmptyGroup", editor)
            keep("emptyGroup", window(node("AXGroup", focused: true)))
            keep("groupNamingSelection", group { $0.names = ["AXSelectedTextRange"]; $0.selection = true })
            keep("settableGroup", group { $0.names = ["AXValue"]; $0.settable = true })
            keep("editableAncestor", group { $0.names = ["AXEditableAncestor"]; $0.editableAncestor = true })
            var cell = node("AXCell", focused: true)
            (cell.names, cell.settable) = (["AXValue"], true)
            keep("editableCell", window(node("AXTable", children: [cell])))
        }

        static func keptUnknown() {
            keep("roleUnread", group { $0.failing = ["AXRole"] })
            keep("parentUnread", group { $0.failing = ["AXParent"] })
            keep("unknownRole", focused("AXSomething"))
            keep("noFocus", window(node("AXList")))
            keep("focusUnread", window(node("AXList")), focusError: .cannotComplete)
            keep("untrusted", list, trusted: false)
            field.app = "com.apple.Terminal"
            keep("terminal", list)
            field.app = "com.tencent.xinWeChat"
            keep("weChat", list)
        }

        static func followKeys() {
            activate(list)
            OffMain.say("commandListPassed", passesNow())
            FakeAX.set(text)
            OffMain.say("commandKeyPassed", typed(3, .maskCommand))
            OffMain.say("keptAtOnceAfterCommand", keptNow())

            activate(list)
            _ = passesNow()
            FakeAX.set(text)
            _ = typed(3, .maskCommand)
            wait(1.5)
            OffMain.say("keptLaterAfterCommand", keptNow())

            for (name, code) in [("keptAtOnceAfterTab", CGKeyCode(48)), ("keptAtOnceAfterLetter", CGKeyCode(0))] {
                activate(list)
                let passed = passesNow()
                FakeAX.set(text)
                let key = typed(code)
                OffMain.say(name, passed && key && keptNow())
            }

            activate(list)
            _ = passesNow()
            _ = typed(3, .maskCommand)
            wait(1.3)
            OffMain.say("listAgainAfterCommand", passesNow())

            activate(text)
            wait(1.5)
            FakeAX.set(list)
            OffMain.say("escPassed", typed(53))
            OffMain.say("passesAfterEsc", passesNow())

            activate(list)
            let listed = passesNow()
            let returned = typed(36)
            OffMain.say("returnListPassed", listed && returned)
            wait(0.7)
            FakeAX.set(text)
            wait(1.3)
            OffMain.say("keptAfterDelayedRename", keptNow())
        }

        static func followPointer() {
            activate(list)
            OffMain.say("listPassed", passesNow())
            FakeAX.set(text)
            OffMain.controller.pointerDown()
            OffMain.say("keptAtOnce", keptNow())

            activate(list)
            _ = passesNow()
            FakeAX.set(text)
            OffMain.controller.pointerDown()
            wait(1.5)
            OffMain.say("keptLater", keptNow())

            activate(text)
            wait(1.5)
            FakeAX.set(list)
            OffMain.controller.pointerDown()
            OffMain.say("passesAfterClickOnList", passesNow())
        }

        static func panel() {
            activate(list)
            OffMain.say("listPassed", passesNow())
            _ = TakeoverTap.handedOver("\u{A0}", unmodified: " ", code: 49, flags: [.option])
            OffMain.say("draft", OffMain.controller.composer.isComposing)
            wait(1.3)
            OffMain.say("chordKept", keptNow())
            wait(0.2)
            OffMain.say("wantsKeys", keyTap.state.withLock { $0.wantsKeys })
            let down = TakeoverTap.pressed(0, flags: []), up = TakeoverTap.pressed(0, down: false, flags: [])
            OffMain.say("letterKept", down && up)
        }

        static func noLauncher() {
            let launchers: [(String, [Modifiers])] = [
                ("none", []), ("otherCombination", [.command]), ("extraModifier", [[.option, .shift]])]
            let places = [("list", list), ("outline", focused("AXOutline")), ("buttons", group()),
                          ("desktop", desktop(icons: true))]
            for (running, combinations) in launchers {
                launcher(combinations)
                for (place, tree) in places { keep("\(running)-\(place)", tree) }
            }
        }

        static func launcherQuits() {
            activate(list)
            OffMain.say("passedBeforeClick", passesNow())
            launcher([])
            OffMain.controller.pointerDown()
            wait(1.5)
            OffMain.say("keptAfterQuitAndClick", keptNow())

            launcher([.option])
            activate(list)
            OffMain.say("passedBeforeActivation", passesNow())
            launcher([])
            keep("keptAfterQuitAndActivation", list)
        }

        static func quiet() {
            activate(list)
            wait(1.8)
            let listed = FakeAX.focusRequests
            OffMain.say("askedInList", listed > 0)
            wait(1.5)
            OffMain.say("quietInList", FakeAX.focusRequests == listed)

            activate(text)
            wait(1.8)
            let settled = FakeAX.focusRequests
            for code: CGKeyCode in [0, 11, 8] { _ = typed(code) }
            wait(1.5)
            OffMain.say("quietWhileTyping", FakeAX.focusRequests == settled)

            OffMain.controller.deactivateServer(field)
            wait(1.5)
            var config = TakeoverTap.config
            config.magicChord = nil
            configure(config)
            let before = FakeAX.focusRequests
            activate(list)
            wait(1.5)
            _ = typed(48)
            _ = typed(3, .maskCommand)
            OffMain.controller.pointerDown()
            wait(1.5)
            OffMain.say("noneWithoutChord", FakeAX.focusRequests == before)
        }
    }
    """#
}
