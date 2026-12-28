enum TakenOverHarness {
    static let swift = #"""

    struct TakenOver: Sendable {
        enum By: Sendable { case shift, letter }
        var by: By
        var keys: [LatePress]
        var typed: String
        var from = Language.english
        var app: TimeInterval
        var first: TimeInterval
        var next: TimeInterval
        var meanwhile = false
    }

    @MainActor
    enum TakeOvers {
        nonisolated static var log: KeyOrderLog { KeyOrder.log }
        static let paces: [(name: String, app: TimeInterval, first: TimeInterval, next: TimeInterval)] = [
            ("100", 0.1, 0.05, 0.035), ("150", 0.15, 0.07, 0.05), ("300", 0.3, 0.14, 0.1), ("300.unhurried", 0.3, 0.1, 0.23)]

        static func run(_ way: String) {
            let word = [SwitchTaps.n, SwitchTaps.i, SwitchTaps.n], enter = LatePress(characters: "\r", code: 36)
            switch way {
            case "tap-two-taken-by-shift":
                for pace in paces {
                    say(pace.name, TakenOver(by: .shift, keys: word, typed: "nin|", app: pace.app, first: pace.first, next: pace.next))
                }
            case "tap-two-taken-by-letter":
                for (name, app, next) in [("50", 0.05, 0.035), ("100", 0.1, 0.07), ("140", 0.14, 0.09)] as [(String, TimeInterval, TimeInterval)] {
                    say(name, TakenOver(by: .letter, keys: word, typed: "nin|", app: app, first: 0.02, next: next))
                }
            case "tap-two-taken-return":
                let keys = [SwitchTaps.n, SwitchTaps.i, enter]
                say("byShift", TakenOver(by: .shift, keys: keys, typed: "|ni\\r", from: .chinese, app: 0.1, first: 0.03, next: 0.03))
                say("byLetter", TakenOver(by: .letter, keys: keys, typed: "|ni\\r", from: .chinese, app: 0.1, first: 0.02, next: 0.03))
            case "tap-two-taken-meanwhile":
                for (name, app, first, next) in [("250", 0.25, 0.1, 0.2), ("300", 0.3, 0.2, 0.16), ("300.unhurried", 0.3, 0.12, 0.25)] as [(String, TimeInterval, TimeInterval, TimeInterval)] {
                    say(name, TakenOver(by: .shift, keys: word, typed: "nin|", app: app, first: first, next: next, meanwhile: true))
                }
            default: exit(3)
            }
        }

        static func straddles(_ way: TakenOver) -> Bool {
            var (sent, came) = (0, 0)
            let takes = way.by == .shift ? 2 : 1, letters = way.by == .shift ? 3 : 1
            for entry in log.order.split(separator: ",") {
                if entry == "came" { came += 1 }
                guard entry == "sent" else { continue }
                if way.keys.last?.code == 36 {
                    if sent == letters, came < takes { return true }
                } else if came == takes, sent >= letters {
                    return true
                }
                sent += 1
            }
            return false
        }

        static func activatedMeanwhile() -> Bool {
            let entries = log.order.split(separator: ",")
            guard let activated = entries.firstIndex(of: "activated") else { return false }
            let before = entries[..<activated]
            return before.filter { $0 == "sent" }.count >= 2 && before.filter { $0 == "came" }.count < 2
        }

        static func activateOnceShiftIsReleased(_ other: TwoTypist) {
            log.clear()
            let box = MainThreadBox(other)
            Thread {
                while log.count("sent") < 2 { Thread.sleep(forTimeInterval: 0.001) }
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        let controller = box.value.controller
                        controller.passwordField = { false }
                        controller.activateServer(KeyOrder.page)
                        AllInOneIMEInputController.pointerOwner = nil
                        log.add("activated")
                    }
                }
            }.start()
        }

        static func type(_ way: TakenOver, _ typist: TwoTypist, _ other: TwoTypist) -> String? {
            defer { for each in [typist, other] { each.controller.deactivateServer(KeyOrder.page) } }
            TwoControllers.begin(typist, other, TwoWay(activated: .beforeShift, last: "other", keys: way.keys, typed: way.typed, from: way.from))
            guard typist.controller.composer.inputLanguage == way.from, other.controller.composer.inputLanguage == .english else { return nil }
            var presses = SwitchTaps.keys(way.keys, first: way.first, next: way.next)
            if way.by == .shift {
                presses = SwitchTaps.tap + presses
            } else {
                guard SwitchTaps.pressed(SwitchTaps.tap, handedOverAfter: 0.01), typist.controller.composer.inputLanguage != way.from else { return nil }
            }
            if way.meanwhile { activateOnceShiftIsReleased(other) } else { other.activate() }
            AllInOneIMEInputController.pointerOwner = nil
            guard SwitchTaps.pressed(presses, handedOverAfter: way.app) else { return "keys are missing" }
            OffMain.pump(0.1)
            let composed = [typist, other].map(\.engine.rawInput).filter { !$0.isEmpty }
            return "\(composed.joined(separator: "+"))|\(KeyOrder.page.document.replacingOccurrences(of: "\r", with: "\\r"))"
        }

        static func say(_ name: String, _ way: TakenOver) {
            for (who, typist, other) in [("first", TwoControllers.first, TwoControllers.second), ("second", TwoControllers.second, TwoControllers.first)] {
                var seen = Set<String>(), tries = 0
                for _ in 0..<8 where tries < 2 {
                    guard let typed = type(way, typist, other) else { continue }
                    guard (straddles(way) && way.meanwhile == activatedMeanwhile()) || typed != way.typed else { continue }
                    seen.insert(typed)
                    tries += 1
                }
                OffMain.say("\(name).\(who)", seen.sorted().joined(separator: " or "))
                OffMain.say("\(name).\(who).tries", tries)
            }
        }
    }
    """#
}
