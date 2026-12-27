enum LateEdgeHarness {
    static let swift = #"""

    @MainActor
    enum LateEdges {
        typealias Typing = @MainActor (LateWay) -> String
        nonisolated static var log: KeyOrderLog { KeyOrder.log }
        static var controller: AllInOneIMEInputController { OffMain.controller }
        static let refused = LateWay(hold: .inItsTurn, wanted: .refused)
        static let l = LatePress(characters: "l", code: 37), o = LatePress(characters: "o", code: 31)
        static let selectAll = LatePress(characters: "a", code: 0, flags: CGEventFlags.maskCommand.rawValue)

        static func run(_ way: String) {
            switch way {
            case "tap-late-chord": besideTheMagicChord()
            case "tap-late-doubled-marked": doubledWhileMarked()
            case "tap-late-doubled-suggestion": doubledThroughASuggestion()
            case "tap-late-function-key": functionKey()
            case "tap-late-select-all": beforeSelectAll()
            default: LateClicks.run(way)
            }
        }

        static func besideTheMagicChord() {
            LateLetters.compose()
            var config = controller.services.loadSettings()
            config.magicChord = TakeoverTap.chord
            let settled = config
            controller.services.loadSettings = { settled }
            controller.applySettings()
            let keys = LateLetters.words[2].keys
            OffMain.say("slowly", LateLetters.type(keys, LateWay(hold: .never)))
            OffMain.say("without", LateLetters.type([keys[0]] + keys.dropFirst(2), LateWay(hold: .never)))
            for (app, slowApp) in [("quick", false), ("slow", true)] {
                LateLetters.say("space.\(app)", LateWay(hold: .beforeItsTurn, slowApp: slowApp)) { LateLetters.type(keys, $0) }
            }
            let chord = LatePress(characters: "\u{A0}", code: 49, flags: CGEventFlags.maskAlternate.rawValue)
            OffMain.say("optionSpace", LateLetters.end(of: chord, LateWay(hold: .beforeItsTurn)))
            OffMain.say("chord", keyTap.state.withLock { $0.chord?.keyCode == 49 && $0.chord?.flags == CGEventFlags.maskAlternate.rawValue })
        }

        static func afterASuggestion(_ letter: LatePress, typed: String, rest: String, _ way: LateWay, then press: () -> Void) -> String {
            let store = AutocompleteStore()
            store.keep(.init(rest, for: .init(before: typed + letter.characters), in: "com.example.page"))
            controller.services.autocomplete = store
            let page = KeyOrderPage(selected: typed)
            page.selection = NSRange(location: page.document.length, length: 0)
            LateLetters.begin(page, way)
            defer { controller.deactivateServer(page) }
            OffMain.pump(0.3)
            LateLetters.comes(letter)
            guard OffMain.pump(3, until: { GhostOverlay.shared.isVisible }) else { return "no suggestion" }
            OffMain.pump(0.2)
            press()
            guard LateLetters.everythingCame(way) else { return "keys are missing" }
            if way.hold != .never, log.count("asked") != 1 { return "the main thread was not asked for the key" }
            return page.document as String
        }

        nonisolated static func send(_ key: LatePress, handedOverAfter delay: TimeInterval) {
            guard !LateLetters.keptAtTap(key) else { return }
            log.add("sent")
            guard delay > 0 else { return LateLetters.handOver(key) }
            let arrival = KeyOrder.now + delay
            KeyOrder.theApp.async {
                Thread.sleep(forTimeInterval: max(0, arrival - KeyOrder.now))
                LateLetters.handOver(key)
            }
        }

        static func onTheTap(_ work: @escaping @Sendable () -> Void) {
            while MainQueueAsk.asked.wait(timeout: .now()) == .success {}
            let tap = Thread(block: work)
            tap.qualityOfService = .userInteractive
            tap.start()
            if MainQueueAsk.asked.wait(timeout: .now() + 3) == .success { log.add("asked") }
            LateLetters.askedAt = KeyOrder.now
        }

        static func pressLastAsMainComesFree(_ keys: [LatePress], after wait: TimeInterval, handedOverAfter delay: TimeInterval) {
            let held = LateLetters.pressed, free = DispatchSemaphore(value: 0)
            onTheTap {
                for key in keys.dropLast() { send(key, handedOverAfter: delay) }
                let gone = KeyOrder.now
                DispatchQueue.main.async { free.signal() }
                held.signal()
                _ = free.wait(timeout: .now() + 5)
                if wait > 0 { Thread.sleep(forTimeInterval: wait) }
                for key in keys.suffix(1) { send(key, handedOverAfter: delay) }
                if KeyOrder.now - gone > 0.1 { log.add("late") }
                log.add("done")
            }
        }

        static func sayDoubled(_ way: LateWay, as word: String, _ type: (LateWay, @escaping @MainActor ([LatePress], LateWay) -> Void) -> String) {
            OffMain.say("slowly", type(LateWay(hold: .never), LateLetters.press))
            for (app, slowApp) in [("quick", false), ("slow", true)] {
                var way = way
                way.slowApp = slowApp
                LateLetters.say("held.\(app)", way) { type($0, LateLetters.press) }
            }
            for (app, delay) in [("quick", 0), ("slow", 0.1)] as [(String, TimeInterval)] {
                for wait in [0, 5, 30] {
                    var seen = Set<String>(), tries = 0
                    for _ in 0..<8 where tries < 2 {
                        let typed = type(way) { keys, _ in
                            pressLastAsMainComesFree(keys, after: Double(wait) / 1_000, handedOverAfter: delay)
                        }
                        let inTime = log.count("late") == 0
                        if inTime || typed.sorted() != word.sorted() { seen.insert(typed) }
                        tries += inTime && LateLetters.turn == .refused ? 1 : 0
                    }
                    OffMain.say("free.\(app).\(wait)", seen.sorted().joined(separator: " or "))
                    OffMain.say("free.\(app).\(wait).tries", tries)
                }
            }
        }

        static func doubledWhileMarked() {
            LateLetters.compose()
            var way = refused
            way.marked = true
            sayDoubled(way, as: "wllo|") { LateLetters.type([LateLetters.w, l, l, o], $0, by: $1) }
        }

        static func doubledThroughASuggestion() {
            LateLetters.suggest()
            sayDoubled(refused, as: "Say hello") { way, press in
                afterASuggestion(LateLetters.e, typed: "Say h", rest: "llo there", way) { press([l, l, o], way) }
            }
        }

        static func functionKey() {
            LateLetters.suggest()
            for (name, flags) in [("f5", CGEventFlags.maskSecondaryFn.rawValue), ("f5WithoutFn", 0)] {
                let key = LatePress(characters: "\u{F708}", code: 96, flags: flags)
                LateLetters.say(name, refused) { way in
                    afterASuggestion(l, typed: KeyOrder.typed, rest: KeyOrder.rest, way) { LateLetters.press([key], way) }
                }
            }
        }

        static func beforeSelectAll() {
            LateLetters.suggest()
            LateLetters.say("alone", refused) { way in
                afterASuggestion(l, typed: KeyOrder.typed, rest: KeyOrder.rest, way) { LateLetters.press([l], way) }
            }
            LateLetters.say("selected", refused) { way in
                let text = afterASuggestion(l, typed: KeyOrder.typed, rest: KeyOrder.rest, way) { pressThenSelectAll(l) }
                return log.count("selected") == 1 ? text : "\(text), ⌘A not left to the app"
            }
        }

        static func pressThenSelectAll(_ letter: LatePress) {
            let held = LateLetters.pressed, shortcut = selectAll
            onTheTap {
                send(letter, handedOverAfter: 0)
                if !keyTap.state.withLock({ $0.wantsKeys }) { log.add("closed") }
                if !LateLetters.keptAtTap(shortcut) {
                    KeyOrder.page.selection = NSRange(location: 0, length: KeyOrder.page.document.length)
                    log.add("selected")
                }
                log.add("done")
                held.signal()
            }
        }
    }
    """#
}
