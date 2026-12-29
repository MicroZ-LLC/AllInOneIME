enum SwitchTapHarness {
    static let swift = #"""

    struct SwitchPress: Sendable {
        enum Kind: Sendable { case down, up, capsLock, key(LatePress) }
        var kind: Kind
        var after: TimeInterval
    }

    struct SwitchCase: Sendable {
        enum Shown: Sendable { case notice, noticeAfterAWord, suggestion, panel }
        var name: String
        var shown: Shown
        var from: Language
        var keys: [LatePress]
        var typed: String
        var switches: [SwitchPress]
    }

    struct SwitchPace: Sendable {
        var name: String
        var app: TimeInterval
        var first: TimeInterval
        var next: TimeInterval
    }

    @MainActor
    enum SwitchTaps {
        nonisolated static var log: KeyOrderLog { KeyOrder.log }
        nonisolated static let routes = OSAllocatedUnfairLock(initialState: [String]())
        static var controller: AllInOneIMEInputController { OffMain.controller }
        static var byCapsLock = false

        static let n = LateLetters.n, i = LatePress(characters: "i", code: 34), h = LatePress(characters: "h", code: 4)
        static let space = LatePress(characters: " ", code: 49), backspace = LatePress(characters: "\u{7F}", code: 51)
        static let tap = [SwitchPress(kind: .down, after: 0.05), SwitchPress(kind: .up, after: 0.06)]
        static let twice = tap + [SwitchPress(kind: .down, after: 0.14), SwitchPress(kind: .up, after: 0.06)]
        static let quick = [SwitchPace(name: "50", app: 0.05, first: 0.02, next: 0.03), SwitchPace(name: "150", app: 0.15, first: 0.02, next: 0.03),
                            SwitchPace(name: "300", app: 0.3, first: 0.02, next: 0.03)]
        static let unhurried = SwitchPace(name: "300.unhurried", app: 0.3, first: 0.15, next: 0.17)

        static func run(_ way: String) {
            LateLetters.compose()
            controller.setCapsLock = { _ in }
            let toChinese = SwitchCase(name: "toChinese", shown: .noticeAfterAWord, from: .english, keys: [n, i], typed: "ni|", switches: tap)
            let toEnglish = SwitchCase(name: "toEnglish", shown: .notice, from: .chinese, keys: [h, space, i], typed: "|h i", switches: tap)
            switch way {
            case "tap-switch-notice":
                for tapped in [toChinese, toEnglish] { say(tapped, quick) }
            case "tap-switch-unhurried":
                for tapped in [toChinese, toEnglish] { say(tapped, [unhurried]) }
            case "tap-switch-suggestion":
                LateLetters.suggest()
                say(SwitchCase(name: "toChinese", shown: .suggestion, from: .english, keys: [n, i], typed: "ni|Say hel", switches: tap), quick)
            case "tap-switch-panel":
                say(SwitchCase(name: "toEnglish", shown: .panel, from: .chinese, keys: [h, space, i], typed: "|nih i", switches: tap), quick)
            case "tap-switch-caps-lock":
                byCapsLock = true
                set { $0.switchKey = .capsLock }
                for var tapped in [toChinese, toEnglish] {
                    tapped.switches = [SwitchPress(kind: .capsLock, after: 0.05)]
                    say(tapped, quick)
                }
            case "tap-switch-twice":
                var tapped = toEnglish
                (tapped.name, tapped.from, tapped.switches) = ("backToEnglish", .english, twice)
                say(tapped, [SwitchPace(name: "300", app: 0.3, first: 0.16, next: 0.03)])
            case "tap-switch-unchanged": unchanged()
            case "tap-switch-translate-mode": translateMode()
            default: exit(3)
            }
        }

        static func translateMode() {
            TranslateModeShared.defaults = UserDefaults(suiteName: "translate-switch-\(UUID().uuidString)") ?? .standard
            set { $0.setOrder([OutputLanguage.english, .chinese]) }
            controller.activateServer(KeyOrder.page)
            controller.setTranslateMode(true)
            sayMode("turnedOn")
            set { $0.translateAsYouType = false }
            sayMode("switchedOff")
            controller.setTranslateMode(true)
            sayMode("askedWhileOff")
            set { $0.translateAsYouType = true }
            sayMode("switchedOnAgain")
            controller.setTranslateMode(true)
            sayMode("turnedOnAgain")
        }

        static func sayMode(_ name: String) {
            OffMain.pump(0.05)
            let mode = controller.composer.translateMode != nil
            OffMain.say(name, "\(TranslateModeShared.state.isOn) \(mode) \(MenuBarIcon.shared.translating)")
        }

        static func set(_ change: (inout Config) -> Void) {
            var config = controller.services.loadSettings()
            change(&config)
            let settled = config
            controller.services.loadSettings = { settled }
            controller.applySettings()
        }

        nonisolated static func flags(_ kind: SwitchPress.Kind) -> (code: CGKeyCode, flags: UInt64) {
            switch kind {
            case .down: (56, CGEventFlags.maskShift.rawValue | 0x102)
            case .up: (56, 0x100)
            case .capsLock: (57, 0x10100)
            case .key(let key): (key.code, key.flags)
            }
        }

        nonisolated static func keptAtTap(_ kind: SwitchPress.Kind, at time: TimeInterval) -> Bool {
            if case .key(let key) = kind { return KeyOrder.keptAtTap(key.characters, key.code, CGEventFlags(rawValue: key.flags), pressed: time) }
            let (code, flags) = flags(kind)
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true) else { exit(3) }
            event.type = .flagsChanged
            event.flags = CGEventFlags(rawValue: flags)
            event.timestamp = CGEventTimestamp(time * 1_000_000_000)
            return keyTap.callback(.flagsChanged, event) == nil
        }

        static func comes(_ kind: SwitchPress.Kind, at time: TimeInterval) {
            var characters = ""
            var type = NSEvent.EventType.flagsChanged
            if case .key(let key) = kind { (characters, type) = (key.characters, .keyDown) }
            let (code, flags) = flags(kind)
            guard let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(flags)),
                                               timestamp: time, windowNumber: 0, context: nil, characters: characters,
                                               charactersIgnoringModifiers: characters.lowercased(), isARepeat: false, keyCode: UInt16(code)) else { exit(3) }
            guard !controller.handle(event, client: KeyOrder.page), type == .keyDown else { return }
            leftToTheApp(characters, code)
        }

        static func leftToTheApp(_ characters: String, _ code: CGKeyCode) {
            let page = KeyOrder.page, nowhere = NSRange(location: NSNotFound, length: 0)
            if code == backspace.code {
                guard page.document.length > 0 else { return }
                page.insertText("", replacementRange: NSRange(location: page.document.length - 1, length: 1))
            } else {
                page.insertText(characters, replacementRange: nowhere)
            }
        }

        nonisolated static func press(_ presses: [SwitchPress], handedOverAfter delay: TimeInterval) {
            var due = KeyOrder.now, free = due, judged = false
            for press in presses {
                due += press.after
                Thread.sleep(forTimeInterval: max(0, due - KeyOrder.now))
                let time = KeyOrder.now
                if time - max(due, free) > 0.03 { log.add("late") }
                while MainQueueAsk.asked.wait(timeout: .now()) == .success {}
                if case .key = press.kind, !judged {
                    judged = true
                    if keyTap.state.withLock({ $0.wantsKeys }) { log.add("wanted") }
                    if log.count("came") == log.count("sent") { log.add("alreadyCame") }
                }
                let kept = keptAtTap(press.kind, at: time)
                let asked = MainQueueAsk.asked.wait(timeout: .now()) == .success
                if case .key = press.kind { routes.withLock { $0.append((asked ? "asked" : "not asked") + (kept ? ", kept" : ", goes on")) } }
                free = KeyOrder.now
                if !kept { handOver(press.kind, at: time, arriving: free + delay) }
            }
            log.add("done")
        }

        nonisolated static func handOver(_ kind: SwitchPress.Kind, at time: TimeInterval, arriving arrival: TimeInterval) {
            log.add("sent")
            KeyOrder.theApp.async {
                Thread.sleep(forTimeInterval: max(0, arrival - KeyOrder.now))
                DispatchQueue.main.sync { MainActor.assumeIsolated { comes(kind, at: time) } }
                log.add("came")
            }
        }

        static func pressed(_ presses: [SwitchPress], handedOverAfter delay: TimeInterval) -> Bool {
            log.clear()
            routes.withLock { $0 = [] }
            let tap = Thread { press(presses, handedOverAfter: delay) }
            tap.qualityOfService = .userInteractive
            tap.start()
            return OffMain.pump(10) { log.count("done") > 0 && log.count("came") == log.count("sent") }
        }

        static func switchNow() {
            let switches = byCapsLock ? [SwitchPress(kind: .capsLock, after: 0.02)] : tap
            _ = pressed(switches, handedOverAfter: 0)
            OffMain.pump(0.02)
        }

        static func noticeGoes() {
            if let notice = controller.notice { controller.endNotice(notice) }
            OffMain.pump(0.02)
        }

        static func begin(_ language: Language, _ text: String = "") {
            LateLetters.engine.clearComposition()
            AllInOneIMEInputController.modifierEchoes = ModifierEchoes()
            AllInOneIMEInputController.capsLockCopies = CapsLockCopies()
            let page = KeyOrderPage(selected: text)
            page.selection = NSRange(location: page.document.length, length: 0)
            LateLetters.begin(page, LateWay(hold: .never))
            OffMain.pump(0.05)
            for _ in 0..<2 where controller.composer.inputLanguage != language { switchNow() }
            noticeGoes()
        }

        static func keys(_ keys: [LatePress], first: TimeInterval, next: TimeInterval) -> [SwitchPress] {
            keys.enumerated().map { SwitchPress(kind: .key($1), after: $0 == 0 ? first : next) }
        }

        static func shows(_ shown: SwitchCase.Shown, in language: Language) -> Bool {
            switch shown {
            case .notice, .noticeAfterAWord:
                begin(language == .chinese ? .english : .chinese)
                controller.passwordField = nil
                switchNow()
                if shown == .noticeAfterAWord {
                    guard pressed(keys([n, i, backspace, backspace], first: 0.05, next: 0.06), handedOverAfter: 0.01) else { return false }
                }
                guard KeyOrder.page.document.length == 0, LateLetters.engine.rawInput.isEmpty else { return false }
            case .suggestion:
                begin(language, KeyOrder.typed)
                OffMain.pump(0.3)
                LateLetters.comes(LatePress(characters: "l", code: 37))
                guard OffMain.pump(3, until: { GhostOverlay.shared.isVisible }) else { return false }
                OffMain.pump(0.2)
            case .panel:
                begin(language)
                controller.passwordField = nil
                guard pressed(keys([n, i], first: 0.02, next: 0.06), handedOverAfter: 0.01),
                      OffMain.pump(3, until: { CandidatePanel.shared.isShowing && !controller.hasMarkedText }) else { return false }
            }
            return controller.composer.inputLanguage == language && keyTap.state.withLock { $0.wantsKeys }
        }

        static func suggestAgain() {
            let store = AutocompleteStore()
            store.keep(.init(KeyOrder.rest, for: .init(before: KeyOrder.typed + "l"), in: "com.example.page"))
            controller.services.autocomplete = store
        }

        static func type(_ tapped: SwitchCase, _ pace: SwitchPace) -> String? {
            if tapped.shown == .suggestion { suggestAgain() }
            defer { controller.deactivateServer(KeyOrder.page) }
            guard shows(tapped.shown, in: tapped.from) else { return nil }
            guard pressed(tapped.switches + keys(tapped.keys, first: pace.first, next: pace.next), handedOverAfter: pace.app) else { return "keys are missing" }
            OffMain.pump(0.1)
            return "\(LateLetters.engine.rawInput)|\(KeyOrder.page.document)"
        }

        static func say(_ tapped: SwitchCase, _ paces: [SwitchPace]) {
            let slowly = SwitchPace(name: "slowly", app: 0.005, first: 0.3, next: 0.15)
            for pace in [slowly] + paces {
                var seen = Set<String>(), tries = 0
                for _ in 0..<8 where tries < 2 {
                    guard let typed = type(tapped, pace) else { continue }
                    let meant = log.count("wanted") > 0 && (pace.name == "slowly" || log.count("alreadyCame") == 0)
                    if meant || typed != tapped.typed { seen.insert(typed) }
                    tries += meant ? 1 : 0
                }
                OffMain.say("\(tapped.name).\(pace.name)", seen.sorted().joined(separator: " or "))
                OffMain.say("\(tapped.name).\(pace.name).tries", tries)
            }
        }

        static func sayRoutes(_ name: String, _ shown: SwitchCase.Shown, in language: Language, handedOverAfter delay: TimeInterval, _ presses: [SwitchPress]) {
            var seen = Set<String>(), tries = 0
            for _ in 0..<8 where tries < 2 {
                defer { controller.deactivateServer(KeyOrder.page) }
                guard shows(shown, in: language) else { continue }
                guard pressed(presses, handedOverAfter: delay), log.count("late") == 0 else { continue }
                OffMain.pump(0.05)
                seen.insert(routes.withLock { $0.joined(separator: "; ") })
                tries += 1
            }
            OffMain.say(name, seen.sorted().joined(separator: " or "))
            OffMain.say("\(name).tries", tries)
        }

        static func unchanged() {
            let capital = LatePress(characters: "N", code: 45, flags: CGEventFlags.maskShift.rawValue | 0x102)
            let capitalThenLetter = [SwitchPress(kind: .down, after: 0.05), SwitchPress(kind: .key(capital), after: 0.04),
                                     SwitchPress(kind: .up, after: 0.04), SwitchPress(kind: .key(i), after: 0.03)]
            for (name, delay) in [("50", 0.05), ("300", 0.3)] as [(String, TimeInterval)] {
                sayRoutes("capital.\(name)", .panel, in: .chinese, handedOverAfter: delay, capitalThenLetter)
            }
            sayRoutes("handedOver", .noticeAfterAWord, in: .english, handedOverAfter: 0.005, tap + keys([n, i], first: 0.2, next: 0.1))
            for (name, key) in LateLetters.others where key.flags == 0 && !["tab", "backspace"].contains(name) {
                sayRoutes("\(name).alone", .panel, in: .chinese, handedOverAfter: 0.3, keys([key], first: 0.05, next: 0))
                sayRoutes("\(name).tapped", .panel, in: .chinese, handedOverAfter: 0.3, tap + keys([key], first: 0.02, next: 0))
            }
        }
    }
    """#
}
