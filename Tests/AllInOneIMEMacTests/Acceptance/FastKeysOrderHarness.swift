enum FastKeysOrderHarness {
    static let swift = tap + "\n" + FastKeysLeftToTheAppHarness.swift + "\n" + FastKeysHeldKeyHarness.swift + "\n" + LateLetterHarness.swift + "\n" + LateEdgeHarness.swift + "\n" + LateClickHarness.swift + "\n" + SwitchTapHarness.swift + "\n" + TwoControllersHarness.swift + "\n" + TakenOverHarness.swift

    private static let tap = #"""

    final class KeyOrderLog: @unchecked Sendable {
        private let lock = NSLock()
        private var entries: [(name: String, at: TimeInterval)] = []
        private static let notHandled: Set<String> = ["pressed", "asked", "refused", "followed", "kept", "passed"]
        func add(_ name: String) { lock.withLock { entries.append((name, ProcessInfo.processInfo.systemUptime)) } }
        func clear() { lock.withLock { entries = [] } }
        func time(_ name: String) -> TimeInterval? { lock.withLock { entries.first { $0.name == name }?.at } }
        func count(_ name: String) -> Int { lock.withLock { entries.filter { $0.name == name }.count } }
        var order: String {
            lock.withLock { entries.map(\.name).filter { !Self.notHandled.contains($0) }.joined(separator: ",") }
        }
        var answered: TimeInterval? { time("kept") ?? time("passed") }
    }

    final class KeyOrderPage: NSObject, IMKTextInput {
        var document: NSString
        var selection: NSRange
        var whileMarking: (() -> Void)?
        init(selected text: String) {
            document = text as NSString
            selection = NSRange(location: 0, length: (text as NSString).length)
        }

        func insertText(_ string: Any!, replacementRange: NSRange) {
            let text = (string as? NSAttributedString)?.string ?? string as? String ?? ""
            let range = replacementRange.location == NSNotFound ? selection : replacementRange
            guard NSMaxRange(range) <= document.length else { return }
            document = document.replacingCharacters(in: range, with: text) as NSString
            selection = NSRange(location: range.location + (text as NSString).length, length: 0)
        }
        func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {
            let then = whileMarking
            whileMarking = nil
            then?()
        }
        func selectedRange() -> NSRange { selection }
        func markedRange() -> NSRange { NSRange(location: NSNotFound, length: 0) }
        func attributedSubstring(from range: NSRange) -> NSAttributedString! {
            guard range.location != NSNotFound, NSMaxRange(range) <= document.length else { return nil }
            return NSAttributedString(string: document.substring(with: range))
        }
        func length() -> Int { document.length }
        func characterIndex(for point: NSPoint, tracking mappingMode: IMKLocationToOffsetMappingMode,
                            inMarkedRange: UnsafeMutablePointer<ObjCBool>!) -> Int { NSNotFound }
        func attributes(forCharacterIndex index: Int, lineHeightRectangle lineRect: UnsafeMutablePointer<NSRect>!) -> [AnyHashable: Any]! {
            lineRect?.pointee = FollowUpDETap.line
            return [:]
        }
        func validAttributesForMarkedText() -> [Any]! { [] }
        func overrideKeyboard(withKeyboardNamed keyboardUniqueName: String!) {}
        func selectMode(_ modeIdentifier: String!) {}
        func supportsUnicode() -> Bool { true }
        func bundleIdentifier() -> String! { "com.example.page" }
        func windowLevel() -> CGWindowLevel { CGWindowLevelForKey(.normalWindow) }
        func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool { false }
        func uniqueClientIdentifierString() -> String! { "key-order-page" }
        func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { nil }
        func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect { FollowUpDETap.line }
    }

    @MainActor
    enum KeyOrder {
        nonisolated static let log = KeyOrderLog()
        nonisolated static let limit: TimeInterval = 0.15
        nonisolated static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
        nonisolated(unsafe) static var page = KeyOrderPage(selected: "hello")
        static let field = OffMainField()
        static var panelUp = false

        static func run(_ way: String) {
            KeyGuard.shared.installTestPort()
            UpdateController.shared.checksInBackground = false
            attach()
            handOver(0)
            switch way {
            case "tap-order-first": letterFirst()
            case "tap-order-never": neverComes()
            case "tap-order-nothing": nothingOnItsWay()
            case "tap-order-two": twoLetters()
            case "tap-order-held": heldUp()
            case "tap-order-left": leftToTheApp()
            case "tap-order-shortcut": shortcutOfTheSameKey()
            case "tap-order-selection": overASelection()
            case "tap-order-suggestion": overASuggestion()
            case "tap-order-three": threeKeys()
            case "tap-order-follow": aLetterFollows()
            case "tap-order-refused": behindARefusedKey()
            case "tap-order-word": aWordInAPage()
            case "tap-order-word-end": aWordAndAPanelKeyInAPage()
            case "tap-order-held-key": heldKeys()
            case "tap-order-paste": backspacesAndPaste()
            case "tap-order-behind-shortcut": behindAShortcut()
            case let name where name.hasPrefix("tap-box-"): EmptiedBox.run(name)
            case let name where name.hasPrefix("tap-late-"): LateLetters.run(name)
            case let name where name.hasPrefix("tap-switch-"): SwitchTaps.run(name)
            case let name where name.hasPrefix("tap-two-"): TwoControllers.run(name)
            default: exit(3)
            }
        }

        static func attach(taken name: String = "escape", panelTakes: @escaping (Int64) -> Bool = { _ in true }) {
            log.clear()
            panelUp = false
            KeyGuard.shared.attach(OffMain.controller, wantsKeys: { panelUp }) { event in
                log.add("asked")
                guard panelTakes(event.getIntegerValueField(.keyboardEventKeycode)) else { return false }
                log.add(name)
                return true
            }
        }

        static func panelShows() {
            panelUp = true
            CandidatePanel.publishKeys?(false)
        }

        static func letPass(_ code: CGKeyCode, _ flags: CGEventFlags = []) {
            guard !TapCheck.took(code, flags: flags) else {
                print("FAIL key \(code) was kept with no panel showing")
                exit(3)
            }
        }

        static func handOver(_ code: UInt16, as name: String = "letter") {
            _ = OffMain.controller.handle(FollowUpDETap.keyDown(code), client: field)
            log.add(name)
        }

        static func pressEscape() { press(53) }

        static func press(_ code: CGKeyCode) {
            Thread { pressNow(code) }.start()
        }

        nonisolated static func pressNow(_ code: CGKeyCode, _ flags: CGEventFlags = []) {
            log.add("pressed")
            let kept = TapCheck.took(code, flags: flags)
            log.add(kept ? "kept" : "passed")
        }

        static func answeredAt() -> TimeInterval {
            guard OffMain.pump(5, until: { log.answered != nil }), let answered = log.answered else { exit(3) }
            return answered
        }

        static var overtook: Bool { log.answered != nil || log.time("escape") != nil }

        static func letterFirst() {
            var (tries, early, passed) = (0, 0, 0)
            var orders = Set<String>(), soonest = TimeInterval.infinity
            for _ in 0..<15 where tries < 5 {
                attach()
                let start = now
                letPass(0)
                panelShows()
                pressEscape()
                OffMain.pump(0.05)
                let overtaken = overtook
                handOver(0)
                let late = now - start >= limit, answered = answeredAt()
                if late { continue }
                tries += 1
                early += overtaken ? 1 : 0
                passed += log.count("passed")
                orders.insert(log.order)
                soonest = min(soonest, answered - start)
            }
            OffMain.say("tries", tries)
            OffMain.say("early", early)
            OffMain.say("passed", passed)
            OffMain.say("orders", orders.sorted().joined(separator: " or "))
            OffMain.say("soonest", soonest)
        }

        static func neverComes() {
            var times: [TimeInterval] = [], (asked, passed) = (0, 0)
            for _ in 0..<5 {
                attach()
                let start = now
                letPass(0)
                panelShows()
                pressEscape()
                times.append(answeredAt() - start)
                asked += log.count("asked")
                passed += log.count("passed")
            }
            OffMain.say("shortest", times.min() ?? 0)
            OffMain.say("longest", times.max() ?? 0)
            OffMain.say("asked", asked)
            OffMain.say("passed", passed)
        }

        static func postOurs() {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true) else { exit(3) }
            event.setIntegerValueField(.eventSourceUserData, value: PostedKeys.marker)
            guard keyTap.callback(.keyDown, event) != nil else { exit(3) }
        }

        static func nothingOnItsWay() {
            let ways: [(String, @MainActor () -> Void)] = [
                ("nothing", {}),
                ("handedOver", { letPass(0); handOver(0) }),
                ("expired", { letPass(0); OffMain.pump(0.2) }),
                ("command", { letPass(8, .maskCommand) }),
                ("control", { letPass(8, .maskControl) }),
                ("keyUp", { _ = TapCheck.took(0, down: false) }),
                ("ours", { postOurs() }),
                ("otherField", { letPass(0); attach() })]
            for (name, before) in ways {
                for (key, code) in [("escape", 53), ("letter", 46)] as [(String, CGKeyCode)] {
                    var (shortest, kept) = (TimeInterval.infinity, 0)
                    for _ in 0..<4 {
                        attach()
                        before()
                        panelShows()
                        press(code)
                        let answered = answeredAt()
                        shortest = min(shortest, answered - (log.time("pressed") ?? 0))
                        kept += log.count("asked") * log.count("kept")
                    }
                    OffMain.say("\(name).\(key)", shortest)
                    OffMain.say("\(name).\(key).kept", kept)
                }
            }
        }

        static func twoLetters() {
            var (tries, early) = (0, 0)
            var orders = Set<String>()
            for _ in 0..<15 where tries < 5 {
                attach()
                let start = now
                letPass(0)
                letPass(9)
                panelShows()
                pressEscape()
                OffMain.pump(0.03)
                handOver(0)
                OffMain.pump(0.03)
                let overtaken = overtook
                handOver(9)
                let late = now - start >= limit
                _ = answeredAt()
                if late { continue }
                tries += 1
                early += overtaken ? 1 : 0
                orders.insert(log.order)
            }
            OffMain.say("tries", tries)
            OffMain.say("early", early)
            OffMain.say("orders", orders.sorted().joined(separator: " or "))

            var (laterTries, soonest) = (0, TimeInterval.infinity)
            for _ in 0..<15 where laterTries < 5 {
                attach()
                let start = now
                letPass(0)
                letPass(9)
                panelShows()
                pressEscape()
                OffMain.pump(0.03)
                handOver(9)
                let late = now - start >= limit, answered = answeredAt()
                if late { continue }
                laterTries += 1
                soonest = min(soonest, answered - start)
            }
            OffMain.say("laterTries", laterTries)
            OffMain.say("laterSoonest", soonest)
        }

        static func heldUp() {
            attach()
            letPass(0)
            panelShows()
            let done = DispatchSemaphore(value: 0)
            Thread {
                for code: CGKeyCode in [53, 36, 125, 48] {
                    if !TapCheck.took(code) { log.add("passed") }
                    if !TapCheck.took(code, down: false) { log.add("passed") }
                }
                done.signal()
            }.start()
            OffMain.say("finished", done.wait(timeout: .now() + 1.5) == .success)
            OffMain.say("passed", log.count("passed"))
            OffMain.say("asked", log.count("asked"))
        }

        static func countEarly(_ press: () -> Void) {
            var (tries, early) = (0, 0)
            var orders = Set<String>()
            for _ in 0..<15 where tries < 5 {
                let start = now
                press()
                let overtaken = overtook
                handOver(0)
                let late = now - start >= limit
                _ = answeredAt()
                if late { continue }
                tries += 1
                early += overtaken ? 1 : 0
                orders.insert(log.order)
            }
            OffMain.say("tries", tries)
            OffMain.say("early", early)
            OffMain.say("orders", orders.sorted().joined(separator: " or "))
        }

        static func leftToTheApp() {
            countEarly {
                attach { $0 == 53 }
                panelShows()
                guard !TapCheck.took(0) else { exit(3) }
                pressEscape()
                OffMain.pump(0.05)
            }
        }

        static func shortcutOfTheSameKey() {
            countEarly {
                attach()
                letPass(0, .maskControl)
                letPass(0)
                panelShows()
                pressEscape()
                OffMain.pump(0.02)
                _ = OffMain.controller.handle(FollowUpDETap.keyDown(0, .control), client: field)
                OffMain.pump(0.04)
            }
        }
    }
    """#
}
