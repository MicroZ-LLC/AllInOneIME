enum FastKeysLeftToTheAppHarness {
    static let swift = #"""

    struct KeyOrderModel: AppleModelBackend {
        var availability: AppleModelAvailability { .available }
        var contextSize: Int { 4096 }
        var supportedLanguages: Set<String> { ["en"] }
        func respond(to request: AppleModelRequest) -> AsyncThrowingStream<AppleModelSnapshot, Error> {
            AsyncThrowingStream { $0.finish() }
        }
    }

    final class KeyOrderEngine: PinyinEngine {
        private var input = "", ascii = false, committed: String?
        func processKey(_ keycode: Int32, mask: Int32) -> Bool {
            guard !ascii, mask & (RimeKey.releaseMask | RimeKey.controlMask | RimeKey.altMask | RimeKey.superMask) == 0 else { return false }
            let composing = !input.isEmpty
            switch keycode {
            case 0x61...0x7A:
                input.append(Character(Unicode.Scalar(UInt8(keycode))))
                return true
            case RimeKey.backSpace where composing: input.removeLast()
            case RimeKey.escape where composing: input = ""
            case RimeKey.returnKey where composing: (committed, input) = (input, "")
            default: break
            }
            return composing
        }
        func takeCommit() -> String? {
            defer { committed = nil }
            return committed
        }
        func snapshot() -> EngineSnapshot {
            EngineSnapshot(isComposing: !input.isEmpty, preedit: input, cursor: input.count,
                           candidates: input.isEmpty ? [] : [EngineCandidate(label: "1", text: input)], isAsciiMode: ascii)
        }
        func selectCandidate(onPage index: Int) -> Bool { false }
        func commitComposition() -> String? {
            defer { input = "" }
            return input.isEmpty ? nil : input
        }
        var rawInput: String { input }
        func clearComposition() { input = "" }
        func setAsciiMode(_ on: Bool) { ascii = on }
    }

    extension KeyOrder {
        static let typed = "Say he", rest = "lo there"

        static func overASuggestion() {
            servePage()
            GhostOverlay.watchesPointer = false
            let controller = OffMain.controller!
            controller.passwordField = { false }
            controller.fieldFrame = { nil }
            var config = controller.services.loadSettings()
            config.autocomplete = true
            config.provider = .apple
            let settled = config
            controller.services.loadSettings = { settled }
            controller.services.converter = Converter(loadConfig: { settled }, appleModel: KeyOrderModel())
            controller.services.pointerUsedWithin = { _ in false }
            controller.services.buttonUsedWithin = { _ in false }
            controller.applySettings()
            OffMain.say("slow", typedThroughASuggestion(fast: false) ?? "nothing")
            var fast: String?
            for _ in 0..<10 where fast == nil { fast = typedThroughASuggestion(fast: true) }
            OffMain.say("fast", fast ?? "the machine was too slow")
        }

        static func typedThroughASuggestion(fast: Bool) -> String? {
            let store = AutocompleteStore()
            store.keep(.init(rest, for: .init(before: typed + "l"), in: "com.example.page"))
            OffMain.controller.services.autocomplete = store
            page = KeyOrderPage(selected: typed)
            page.selection = NSRange(location: page.document.length, length: 0)
            log.clear()
            OffMain.controller.activateServer(page)
            AllInOneIMEInputController.pointerOwner = nil
            defer { OffMain.controller.deactivateServer(page) }
            OffMain.pump(0.05)
            comeFromTheApp("l", 37)
            guard OffMain.pump(3, until: { GhostOverlay.shared.isVisible }) else { return "no suggestion" }
            OffMain.pump(0.2)
            let start = now
            guard !keptAtTap("l", 37) else { return "the letter was kept at the tap" }
            var late = false
            if fast {
                press(48)
                OffMain.pump(0.03)
                late = now - start >= limit
                comeFromTheApp("l", 37)
                _ = answeredAt()
                if log.count("passed") > 0 { comeFromTheApp("\t", 48) }
            } else {
                comeFromTheApp("l", 37)
                OffMain.pump(0.05)
                if !keptAtTap("\t", 48) { comeFromTheApp("\t", 48) }
            }
            OffMain.pump(0.1)
            return late ? nil : page.document as String
        }

        static func afterTheFirst(panelTakes: @escaping (Int64) -> Bool = { $0 != 31 }) {
            attach(taken: "last", panelTakes: panelTakes)
            letPass(13)
            handOver(13, as: "first")
            panelShows()
        }

        static func refusedInTime() -> Bool {
            let inTime = OffMain.pump(0.1) { log.count("refused") > 0 }
            if !inTime { _ = answeredAt() }
            return inTime
        }

        static func threeKeys() {
            var (tries, early, passed) = (0, 0, 0)
            var orders = Set<String>(), soonest = TimeInterval.infinity
            for _ in 0..<15 where tries < 5 {
                afterTheFirst()
                let start = now
                Thread {
                    guard !TapCheck.took(31) else { exit(3) }
                    log.add("refused")
                    pressNow(53)
                }.start()
                guard refusedInTime() else { continue }
                OffMain.pump(0.04)
                let overtaken = overtook || log.count("last") > 0
                handOver(31, as: "second")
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

        static func aLetterFollows() {
            var (tries, early, followed, asked) = (0, 0, 0, 0)
            var orders = Set<String>(), soonest = TimeInterval.infinity
            for _ in 0..<15 where tries < 5 {
                afterTheFirst()
                let start = now
                Thread {
                    guard !TapCheck.took(31) else { exit(3) }
                    log.add("refused")
                    if !TapCheck.took(46) { log.add("followed") }
                    pressNow(53)
                }.start()
                guard refusedInTime() else { continue }
                OffMain.pump(0.03)
                handOver(31, as: "second")
                OffMain.pump(0.03)
                let overtaken = overtook || log.count("last") > 0
                handOver(46, as: "third")
                let late = now - start >= limit
                _ = answeredAt()
                if late { continue }
                tries += 1
                early += overtaken ? 1 : 0
                followed += log.count("followed")
                asked += log.count("asked")
                orders.insert(log.order)
                if let went = log.time("followed"), let refused = log.time("refused") { soonest = min(soonest, went - refused) }
            }
            OffMain.say("tries", tries)
            OffMain.say("followed", followed)
            OffMain.say("soonest", soonest)
            OffMain.say("asked", asked)
            OffMain.say("early", early)
            OffMain.say("orders", orders.sorted().joined(separator: " or "))
        }

        static func behindARefusedKey() {
            let refused: [(String, CGEventFlags)] = [("plain", []), ("shift", .maskShift), ("command", .maskCommand), ("control", .maskControl)]
            let next: [(String, CGKeyCode, CGEventFlags)] = [
                ("letter", 46, []), ("space", 49, []), ("escape", 53, []), ("backspace", 51, []), ("down", 125, []),
                ("controlV", 9, .maskControl), ("option1", 18, .maskAlternate)]
            for (first, held) in refused {
                for (name, code, flags) in next {
                    var shortest = TimeInterval.infinity, ends = Set<String>()
                    for _ in 0..<3 {
                        afterTheFirst()
                        let start = now
                        Thread {
                            guard !TapCheck.took(31, flags: held) else { exit(3) }
                            pressNow(code, flags)
                        }.start()
                        shortest = min(shortest, answeredAt() - start)
                        ends.insert((log.count("asked") == 2 ? "asked" : "not asked") + (log.count("kept") == 1 ? ", kept" : ", goes on"))
                    }
                    OffMain.say("\(first).\(name)", ends.sorted().joined(separator: " or "))
                    OffMain.say("\(first).\(name).shortest", shortest)
                }
            }
        }

        static func servePage() {
            let answer: @convention(block) (AnyObject) -> AnyObject = { _ in KeyOrder.page }
            guard let method = class_getInstanceMethod(IMKInputController.self, NSSelectorFromString("client")) else { exit(3) }
            method_setImplementation(method, imp_implementationWithBlock(answer))
        }

        static func overASelection() {
            servePage()
            OffMain.controller.passwordField = { false }
            OffMain.controller.services.pointerUsedWithin = { _ in false }
            OffMain.controller.services.buttonUsedWithin = { _ in false }
            OffMain.say("slow", typedOverASelection(fast: false) ?? "nothing")
            var fast: String?
            for _ in 0..<10 where fast == nil { fast = typedOverASelection(fast: true) }
            OffMain.say("fast", fast ?? "the machine was too slow")
        }

        static func typedOverASelection(fast: Bool) -> String? {
            page = KeyOrderPage(selected: "hello")
            log.clear()
            OffMain.controller.activateServer(page)
            AllInOneIMEInputController.pointerOwner = nil
            OffMain.pump(0.05)
            defer { OffMain.controller.deactivateServer(page) }
            guard !keptAtTap("@", 19, .maskShift) else { return "the magic key was kept at the tap" }
            let start = now
            if fast, keptAtTap("q", 12) { return "the letter was kept at the tap" }
            comeFromTheApp("@", 19, .shift, plain: "2")
            guard OffMain.pump(1, until: { CandidatePanel.shared.isShowing }) else { return "no list" }
            var late = false
            if fast {
                pressEscape()
                OffMain.pump(0.03)
                late = now - start >= limit
                comeFromTheApp("q", 12)
                _ = answeredAt()
                if log.count("passed") > 0 { comeFromTheApp("\u{1B}", 53) }
            } else {
                if !keptAtTap("q", 12) { comeFromTheApp("q", 12) }
                OffMain.pump(0.05)
                if !keptAtTap("\u{1B}", 53) { comeFromTheApp("\u{1B}", 53) }
            }
            OffMain.pump(0.3)
            guard !late else { return nil }
            let open = CandidatePanel.shared.isShowing || OffMain.controller.composer.isComposing
            return "\(page.document) \(page.selection.location)+\(page.selection.length), list \(open ? "open" : "closed")"
        }

        nonisolated static func keptAtTap(_ characters: String, _ code: CGKeyCode, _ flags: CGEventFlags = [],
                                          pressed: TimeInterval? = nil) -> Bool {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true) else { exit(3) }
            event.flags = flags
            if let pressed { event.timestamp = CGEventTimestamp(pressed * 1_000_000_000) }
            let units = Array(characters.utf16)
            event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            return keyTap.callback(.keyDown, event) == nil
        }

        static func comeFromTheApp(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = [], plain: String? = nil) {
            guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                               timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil,
                                               characters: characters, charactersIgnoringModifiers: plain ?? characters,
                                               isARepeat: false, keyCode: code) else { exit(3) }
            guard !OffMain.controller.handle(event, client: page), code != 53 else { return }
            page.insertText(characters, replacementRange: NSRange(location: NSNotFound, length: 0))
        }

        typealias Typed = (characters: String, code: CGKeyCode)
        nonisolated static let theApp = DispatchQueue(label: "the app in front")
        nonisolated static let word: [Typed] = [("w", 13), ("o", 31), ("m", 46), ("e", 14), ("n", 45)]

        static func aWordInAPage() {
            let engine = composingInAPage()
            OffMain.say("slowly", wordTyped(word, pace: 120, handedOverAfter: 0.03, engine))
            for (app, delay) in [("quick", 0.03), ("slow", 0.4)] as [(String, TimeInterval)] {
                for pace in [0, 3, 10, 30] { OffMain.say("\(app).\(pace)", wordTyped(word, pace: pace, handedOverAfter: delay, engine)) }
            }
        }

        static func aWordAndAPanelKeyInAPage() {
            let engine = composingInAPage()
            for (name, key) in [("backspace", ("\u{7F}", 51)), ("return", ("\r", 36)), ("escape", ("\u{1B}", 53))] as [(String, Typed)] {
                OffMain.say("\(name).slowly", wordTyped(word + [key], pace: 120, handedOverAfter: 0.03, engine))
                for pace in [0, 10, 30] { OffMain.say("\(name).quick.\(pace)", wordTyped(word + [key], pace: pace, handedOverAfter: 0.03, engine)) }
                OffMain.say("\(name).slow.10", wordTyped(word + [key], pace: 10, handedOverAfter: 0.4, engine))
            }
        }

        static func composingInAPage() -> KeyOrderEngine {
            servePage()
            let controller = OffMain.controller!, engine = KeyOrderEngine()
            var config = Config.default
            config.setOrder([Language.chinese, .english])
            config.autocomplete = false
            config.findRaycastScripts = false
            let settled = config
            controller.chromiumApp = { $0 == "com.example.page" }
            controller.passwordField = { false }
            controller.services.loadSettings = { settled }
            controller.services.levelOne = { .engine(engine) }
            controller.services.engineIsValid = { _ in true }
            controller.services.usableLanguages = { $0 }
            controller.services.englishDictionary = { nil }
            controller.services.pointerUsedWithin = { _ in false }
            controller.services.buttonUsedWithin = { _ in false }
            controller.applySettings()
            controller.ensureEngine()
            return engine
        }

        static func wordTyped(_ keys: [Typed], pace: Int, handedOverAfter delay: TimeInterval, _ engine: KeyOrderEngine) -> String {
            var seen = Set<String>(), tries = 0
            for _ in 0..<8 where tries < (pace > 100 ? 1 : 3) {
                guard let result = wordTypedOnce(keys, every: Double(pace) / 1_000, handedOverAfter: delay, engine) else { continue }
                seen.insert(result)
                tries += 1
            }
            return tries == 0 ? "the machine was too slow" : seen.sorted().joined(separator: " or ")
        }

        static func wordTypedOnce(_ keys: [Typed], every pace: TimeInterval, handedOverAfter delay: TimeInterval, _ engine: KeyOrderEngine) -> String? {
            let controller = OffMain.controller!
            engine.clearComposition()
            log.clear()
            page = KeyOrderPage(selected: "")
            controller.passwordField = { false }
            controller.activateServer(page)
            AllInOneIMEInputController.pointerOwner = nil
            defer { controller.deactivateServer(page) }
            OffMain.pump(0.05)
            controller.passwordField = nil
            page.whileMarking = {
                while MainQueueAsk.asked.wait(timeout: .now()) == .success {}
                Thread { pressInBatches(Array(keys.dropFirst()), every: pace, handedOverAfter: delay) }.start()
                if MainQueueAsk.asked.wait(timeout: .now() + 0.3) == .success { log.add("asked") }
                Thread.sleep(forTimeInterval: 0.04)
            }
            guard !keptAtTap(keys[0].characters, keys[0].code) else { return "the first letter was kept at the tap" }
            comeFromTheApp(keys[0].characters, UInt16(keys[0].code))
            guard OffMain.pump(8, until: { log.count("done") > 0 && log.count("sent") == log.count("came") }) else { return "keys are missing" }
            OffMain.pump(0.05)
            guard log.count("late") == 0 else { return nil }
            guard log.count("asked") == 1, log.count("left") == 1 else { return "the second letter was not left to the app while the first was marked" }
            return "\(engine.rawInput)|\(page.document)"
        }

        nonisolated static func pressInBatches(_ keys: [Typed], every pace: TimeInterval, handedOverAfter delay: TimeInterval) {
            let start = now
            func due(_ index: Int) -> TimeInterval { start + Double(index) * pace }
            var next = 0
            while next < keys.count {
                Thread.sleep(forTimeInterval: max(0, due(next) - now))
                var goOn: [Typed] = [], free = due(next)
                repeat {
                    let key = keys[next], began = now
                    let kept = keptAtTap(key.characters, key.code, pressed: due(next))
                    if !kept { goOn.append(key) }
                    if next == 0 { log.add(kept ? "kept" : "left") }
                    if began - free > 0.05 || now - began > 0.4 { log.add("late") }
                    free = now
                    next += 1
                } while next < keys.count && due(next) <= free
                let arrival = now + delay
                for key in goOn {
                    log.add("sent")
                    theApp.async {
                        Thread.sleep(forTimeInterval: max(0, arrival - now))
                        DispatchQueue.main.sync { MainActor.assumeIsolated { comeFromTheApp(key.characters, UInt16(key.code)) } }
                        log.add("came")
                    }
                }
            }
            log.add("done")
        }
    }
    """#
}
