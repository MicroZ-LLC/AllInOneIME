enum LateLetterHarness {
    static let swift = #"""

    final class LateLetterEngine: PinyinEngine {
        private(set) var rawInput = ""
        private var ascii = false, committed: String?
        func processKey(_ keycode: Int32, mask: Int32) -> Bool {
            guard !ascii, mask & (RimeKey.releaseMask | RimeKey.controlMask | RimeKey.altMask | RimeKey.superMask) == 0 else { return false }
            switch keycode {
            case 0x41...0x5A, 0x61...0x7A: rawInput.append(Character(Unicode.Scalar(UInt8(keycode))))
            case _ where rawInput.isEmpty: return false
            case RimeKey.space: (committed, rawInput) = (rawInput, "")
            default: break
            }
            return true
        }
        func takeCommit() -> String? {
            defer { committed = nil }
            return committed
        }
        func snapshot() -> EngineSnapshot {
            EngineSnapshot(isComposing: !rawInput.isEmpty, preedit: rawInput, cursor: rawInput.count,
                           candidates: rawInput.isEmpty ? [] : [EngineCandidate(label: "1", text: rawInput)], isAsciiMode: ascii)
        }
        func selectCandidate(onPage index: Int) -> Bool { false }
        func commitComposition() -> String? {
            defer { rawInput = "" }
            return rawInput.isEmpty ? nil : rawInput
        }
        func clearComposition() { rawInput = "" }
        func setAsciiMode(_ on: Bool) { ascii = on }
    }

    struct LatePress: Sendable {
        let characters: String, code: CGKeyCode
        var flags: UInt64 = 0
    }

    struct LateWay: Sendable {
        enum Hold: Sendable { case never, beforeItsTurn, inItsTurn }
        enum Turn: String, Sendable { case notBegun, taken, refused }
        var hold: Hold
        var marked = false
        var slowApp = false
        var release: TimeInterval?
        var wanted = Turn.notBegun
    }

    @MainActor
    enum LateLetters {
        nonisolated static var log: KeyOrderLog { KeyOrder.log }
        nonisolated static let waiting = OSAllocatedUnfairLock(initialState: [LatePress]())
        static let engine = LateLetterEngine()
        static var pressed = DispatchSemaphore(value: 0)
        static var turn = LateWay.Turn.notBegun
        static var askedAt: TimeInterval = 0, releasedAt: TimeInterval = 0
        static var controller: AllInOneIMEInputController { OffMain.controller }

        static let w = LatePress(characters: "w", code: 13), e = LatePress(characters: "e", code: 14), n = LatePress(characters: "n", code: 45)
        static let words: [(name: String, keys: [LatePress])] = [
            ("letter", [w, LatePress(characters: "o", code: 31), LatePress(characters: "m", code: 46), e, n]),
            ("shift", [w, LatePress(characters: "O", code: 31, flags: CGEventFlags.maskShift.rawValue), LatePress(characters: "m", code: 46), e, n]),
            ("space", [w, LatePress(characters: " ", code: 49), LatePress(characters: "m", code: 46), e, n])]

        static func run(_ way: String) {
            switch way {
            case "tap-late-not-begun": everyWord(LateWay(hold: .beforeItsTurn))
            case "tap-late-refused": everyWord(LateWay(hold: .inItsTurn, marked: true, wanted: .refused))
            case "tap-late-taken": everyWord(LateWay(hold: .inItsTurn, wanted: .taken))
            case "tap-late-suggestion": throughASuggestion()
            case "tap-late-near-not-begun": nearTheLimit(LateWay(hold: .beforeItsTurn))
            case "tap-late-near-refused": nearTheLimit(LateWay(hold: .inItsTurn, marked: true, wanted: .refused))
            case "tap-late-near-taken": nearTheLimit(LateWay(hold: .inItsTurn, wanted: .taken))
            case "tap-late-kept": otherKeys()
            default: LateEdges.run(way)
            }
        }

        static func compose() {
            _ = KeyOrder.composingInAPage()
            controller.services.engineIsValid = { $0 === engine }
            controller.services.levelOne = { .engine(engine) }
            controller.ensureEngine()
        }

        static func begin(_ page: KeyOrderPage, _ way: LateWay) {
            log.clear()
            waiting.withLock { $0 = [] }
            (turn, askedAt, releasedAt) = (.notBegun, 0, 0)
            pressed = DispatchSemaphore(value: 0)
            KeyOrder.page = page
            AllInOneIMEInputController.keyEchoes = KeyEchoes()
            controller.passwordField = { false }
            controller.activateServer(page)
            AllInOneIMEInputController.pointerOwner = nil
            KeyGuard.shared.attach(controller, wantsKeys: { controller.wantsKeysAtTap }) { answer($0, way) }
        }

        static func answer(_ event: CGEvent, _ way: LateWay) -> Bool? {
            let taken = controller.keyAtTap(event)
            guard way.hold == .inItsTurn, turn == .notBegun else { return taken }
            turn = taken == true ? .taken : .refused
            holdMain(way)
            return taken
        }

        static func holdMain(_ way: LateWay) {
            if let release = way.release {
                while KeyOrder.now < askedAt + release { Thread.sleep(forTimeInterval: 0.0005) }
            } else if pressed.wait(timeout: .now() + 10) != .success {
                print("FAIL the tap waited on the held main thread")
                exit(3)
            }
            releasedAt = KeyOrder.now
        }

        nonisolated static func keptAtTap(_ key: LatePress) -> Bool {
            KeyOrder.keptAtTap(key.characters, key.code, CGEventFlags(rawValue: key.flags), pressed: KeyOrder.now)
        }

        static func comes(_ key: LatePress) {
            KeyOrder.comeFromTheApp(key.characters, UInt16(key.code), NSEvent.ModifierFlags(rawValue: UInt(key.flags)))
        }

        nonisolated static func handOver(_ key: LatePress) {
            DispatchQueue.main.async {
                MainActor.assumeIsolated { comes(key) }
                log.add("came")
            }
        }

        static func press(_ keys: [LatePress], _ way: LateWay) {
            while MainQueueAsk.asked.wait(timeout: .now()) == .success {}
            let done = pressed
            let tap = Thread {
                for (index, key) in keys.enumerated() {
                    let kept = keptAtTap(key)
                    if index == 0 { log.add(kept ? "kept" : "passed") }
                    if !kept {
                        log.add("sent")
                        if way.slowApp { waiting.withLock { $0.append(key) } } else { handOver(key) }
                    }
                    if way.hold == .never { Thread.sleep(forTimeInterval: 0.12) }
                }
                log.add("done")
                done.signal()
            }
            tap.qualityOfService = .userInteractive
            tap.start()
            guard way.hold != .never else { return }
            if MainQueueAsk.asked.wait(timeout: .now() + 3) == .success { log.add("asked") }
            askedAt = KeyOrder.now
        }

        static func everythingCame(_ way: LateWay) -> Bool {
            guard OffMain.pump(10, until: { log.count("done") > 0 }) else { return false }
            if way.slowApp {
                OffMain.pump(0.2)
                for key in waiting.withLock({ $0 }) { handOver(key) }
            }
            let came = OffMain.pump(5) { log.count("came") == log.count("sent") }
            OffMain.pump(0.1)
            return came
        }

        static func type(_ keys: [LatePress], _ way: LateWay, by press: @escaping @MainActor ([LatePress], LateWay) -> Void = LateLetters.press) -> String {
            engine.clearComposition()
            begin(KeyOrderPage(selected: ""), way)
            defer { controller.deactivateServer(KeyOrder.page) }
            OffMain.pump(0.05)
            controller.passwordField = nil
            let rest = Array(keys.dropFirst())
            guard !keptAtTap(keys[0]) else { return "the first letter was kept at the tap" }
            if way.marked {
                KeyOrder.page.whileMarking = {
                    press(rest, way)
                    Thread.sleep(forTimeInterval: 0.04)
                }
            }
            comes(keys[0])
            if !way.marked {
                let shown = OffMain.pump(3) {
                    CandidatePanel.shared.isShowing && !controller.hasMarkedText && keyTap.state.withLock { $0.wantsKeys }
                }
                guard shown else { return "no panel" }
                press(rest, way)
            }
            if way.hold == .beforeItsTurn { holdMain(way) }
            guard everythingCame(way) else { return "keys are missing" }
            if way.hold != .never, log.count("asked") != 1 { return "the main thread was not asked for the key" }
            return "\(engine.rawInput)|\(KeyOrder.page.document)"
        }

        static func say(_ name: String, _ way: LateWay, _ once: @MainActor (LateWay) -> String) {
            var seen = Set<String>(), tries = 0, passed = 0
            for _ in 0..<8 where tries < 2 {
                seen.insert(once(way))
                guard turn == way.wanted else { continue }
                tries += 1
                passed += log.count("passed")
            }
            OffMain.say(name, seen.sorted().joined(separator: " or "))
            OffMain.say("\(name).tries", tries)
            OffMain.say("\(name).passed", passed)
        }

        static func everyWord(_ way: LateWay) {
            compose()
            for (name, keys) in words {
                OffMain.say("\(name).slowly", type(keys, LateWay(hold: .never)))
                OffMain.say("\(name).without", type([keys[0]] + keys.dropFirst(2), LateWay(hold: .never)))
                for (app, slowApp) in [("quick", false), ("slow", true)] {
                    var way = way
                    way.slowApp = slowApp
                    say("\(name).\(app)", way) { type(keys, $0) }
                }
            }
        }

        static func nearTheLimit(_ way: LateWay) {
            compose()
            let keys = words[0].keys
            var seen = Set<String>(), (near, before, after) = (0, 0, 0)
            let offsets = [0.45, 0.47, 0.48, 0.49, 0.495, 0.498, 0.5, 0.502, 0.505, 0.51, 0.52, 0.53, 0.55]
            for offset in offsets + offsets {
                for _ in 0..<2 {
                    var way = way
                    way.release = offset
                    seen.insert(type(keys, way))
                    let held = releasedAt - askedAt
                    guard turn == way.wanted, abs(held - offset) < 0.01 else { continue }
                    near += 1
                    before += held < 0.5 ? 1 : 0
                    after += held > 0.5 ? 1 : 0
                    break
                }
            }
            OffMain.say("typed", seen.sorted().joined(separator: " or "))
            OffMain.say("near", near)
            OffMain.say("before", before)
            OffMain.say("after", after)
        }

        static func suggest() {
            KeyOrder.servePage()
            GhostOverlay.watchesPointer = false
            controller.fieldFrame = { nil }
            var config = controller.services.loadSettings()
            Platform.current.machineID = "test-mac-one"
            config.turnAutocomplete(true)
            let settled = config
            controller.services.loadSettings = { settled }
            controller.services.converter = AutocompleteStubCloud.converter { settled }
            controller.services.pointerUsedWithin = { _ in false }
            controller.services.buttonUsedWithin = { _ in false }
            controller.applySettings()
        }

        static func throughASuggestion() {
            suggest()
            OffMain.say("slowly", typeThrough(LateWay(hold: .never)))
            for (app, slowApp) in [("quick", false), ("slow", true)] {
                say("notBegun.\(app)", LateWay(hold: .beforeItsTurn, slowApp: slowApp), typeThrough)
                say("refused.\(app)", LateWay(hold: .inItsTurn, slowApp: slowApp, wanted: .refused), typeThrough)
            }
        }

        static func typeThrough(_ way: LateWay) -> String {
            let store = AutocompleteStore()
            store.keep(.init(KeyOrder.rest, for: .init(before: KeyOrder.typed + "l"), in: "com.example.page"))
            controller.services.autocomplete = store
            let page = KeyOrderPage(selected: KeyOrder.typed)
            page.selection = NSRange(location: page.document.length, length: 0)
            begin(page, way)
            defer { controller.deactivateServer(page) }
            OffMain.pump(0.3)
            let l = LatePress(characters: "l", code: 37), o = LatePress(characters: "o", code: 31)
            comes(l)
            guard OffMain.pump(3, until: { GhostOverlay.shared.isVisible }) else { return "no suggestion" }
            OffMain.pump(0.2)
            press([l, o], way)
            if way.hold == .beforeItsTurn { holdMain(way) }
            guard everythingCame(way) else { return "keys are missing" }
            if way.hold != .never, log.count("asked") != 1 { return "the main thread was not asked for the key" }
            return page.document as String
        }

        static let others: [(name: String, key: LatePress)] = [
            ("return", LatePress(characters: "\r", code: 36)), ("escape", LatePress(characters: "\u{1B}", code: 53)),
            ("left", LatePress(characters: "\u{F702}", code: 123)), ("right", LatePress(characters: "\u{F703}", code: 124)),
            ("down", LatePress(characters: "\u{F701}", code: 125)), ("up", LatePress(characters: "\u{F700}", code: 126)),
            ("tab", LatePress(characters: "\t", code: 48)), ("backspace", LatePress(characters: "\u{7F}", code: 51)),
            ("commandA", LatePress(characters: "a", code: 0, flags: CGEventFlags.maskCommand.rawValue)),
            ("controlA", LatePress(characters: "\u{1}", code: 0, flags: CGEventFlags.maskControl.rawValue)),
            ("optionA", LatePress(characters: "å", code: 0, flags: CGEventFlags.maskAlternate.rawValue))]

        static func otherKeys() {
            KeyOrder.servePage()
            for (name, key) in others {
                OffMain.say("\(name).notBegun", end(of: key, LateWay(hold: .beforeItsTurn)))
                OffMain.say("\(name).refused", end(of: key, LateWay(hold: .inItsTurn, wanted: .refused)))
            }
        }

        static func end(of key: LatePress, _ way: LateWay) -> String {
            for _ in 0..<5 {
                pressed = DispatchSemaphore(value: 0)
                turn = .notBegun
                KeyOrder.page = KeyOrderPage(selected: "")
                KeyOrder.attach { _ in
                    guard way.hold == .inItsTurn, turn == .notBegun else { return false }
                    turn = .refused
                    holdMain(way)
                    return false
                }
                KeyOrder.panelShows()
                press([key], way)
                if way.hold == .beforeItsTurn { holdMain(way) }
                guard OffMain.pump(10, until: { log.count("done") > 0 }) else { return "no answer" }
                OffMain.pump(0.05)
                let typed = KeyOrder.page.document as String
                let end = (log.count("kept") == 1 ? "kept" : "goes on") + (typed.isEmpty ? "" : ", typed \(typed.debugDescription)")
                if turn == way.wanted || end != "kept" { return end }
            }
            return "the machine was too slow"
        }
    }
    """#
}
