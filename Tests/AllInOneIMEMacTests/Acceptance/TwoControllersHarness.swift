enum TwoControllersHarness {
    static let swift = #"""

    @MainActor
    struct TwoTypist {
        let controller: AllInOneIMEInputController
        let engine: LateLetterEngine

        static func made() -> TwoTypist {
            guard let controller = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else { exit(3) }
            controller.services.secureInputActive = { false }
            OffMain.controller = controller
            _ = KeyOrder.composingInAPage()
            let engine = LateLetterEngine()
            controller.services.engineIsValid = { $0 === engine }
            controller.services.levelOne = { .engine(engine) }
            controller.ensureEngine()
            controller.setCapsLock = { _ in }
            return TwoTypist(controller: controller, engine: engine)
        }

        func activate() {
            controller.passwordField = { false }
            controller.activateServer(KeyOrder.page)
            AllInOneIMEInputController.pointerOwner = nil
            OffMain.pump(0.05)
            controller.passwordField = nil
        }

        func switchTo(_ language: Language) {
            OffMain.controller = controller
            for _ in 0..<2 where controller.composer.inputLanguage != language { SwitchTaps.switchNow() }
            SwitchTaps.noticeGoes()
        }
    }

    struct TwoWay: Sendable {
        enum Activated: String, CaseIterable, Sendable { case beforeShift, afterShift, beforeTheWord }
        var activated: Activated
        var last: String
        var keys: [LatePress]
        var typed: String
        var from: Language
        var otherIn = Language.english
        var pause: TimeInterval = 0.9
        var next: TimeInterval = 0.16
        var app: TimeInterval = 0.03
        var noticeUp = true
    }

    @MainActor
    enum TwoControllers {
        static let first = TwoTypist.made(), second = TwoTypist.made()
        nonisolated static var log: KeyOrderLog { KeyOrder.log }

        static func run(_ way: String) {
            let (n, i) = (SwitchTaps.n, SwitchTaps.i)
            switch way {
            case "tap-two-to-chinese": everyOrder([n, i], "ni|", from: .english)
            case "tap-two-to-english": everyOrder([n, n, i], "|nni", from: .chinese)
            case "tap-two-doubled": doubled([n, n, i], "nni|", from: .english)
            case "tap-two-doubled-english": doubled([n, n, i], "|nni", from: .chinese)
            case "tap-two-other-in-chinese":
                say("beforeShift.other", TwoWay(activated: .beforeShift, last: "other", keys: [n, n, i], typed: "|nni", from: .chinese, otherIn: .chinese, pause: 1.2))
            default: TakeOvers.run(way)
            }
        }

        static func everyOrder(_ keys: [LatePress], _ typed: String, from language: Language) {
            for activated in TwoWay.Activated.allCases {
                say("\(activated.rawValue).other", TwoWay(activated: activated, last: "other", keys: keys, typed: typed, from: language))
            }
            say("afterShift.same", TwoWay(activated: .afterShift, last: "same", keys: keys, typed: typed, from: language))
            var quiet = TwoWay(activated: .beforeShift, last: "other", keys: keys, typed: typed, from: language)
            (quiet.pause, quiet.noticeUp) = (0.2, false)
            say("beforeShift.noNotice", quiet)
        }

        static func doubled(_ keys: [LatePress], _ typed: String, from language: Language) {
            for activated in [TwoWay.Activated.beforeShift, .afterShift] {
                for (app, delay) in [("quick", 0.005), ("slow", 0.2)] as [(String, TimeInterval)] {
                    var way = TwoWay(activated: activated, last: "other", keys: keys, typed: typed, from: language)
                    (way.pause, way.next, way.app) = (0.4, 0.05, delay)
                    say("\(activated.rawValue).\(app)", way)
                }
            }
        }

        static func begin(_ typist: TwoTypist, _ other: TwoTypist, _ way: TwoWay) {
            AllInOneIMEInputController.keyEchoes = KeyEchoes()
            AllInOneIMEInputController.modifierEchoes = ModifierEchoes()
            AllInOneIMEInputController.capsLockCopies = CapsLockCopies()
            KeyOrder.page = KeyOrderPage(selected: "")
            for (each, language) in [(other, way.otherIn), (typist, way.from)] {
                each.engine.clearComposition()
                each.activate()
                each.switchTo(language)
            }
        }

        static func typesAndDeletes(_ keys: [LatePress]) -> Bool {
            let erased = Array(repeating: SwitchTaps.backspace, count: keys.count)
            return SwitchTaps.pressed(SwitchTaps.keys(keys + erased, first: 0.05, next: 0.08), handedOverAfter: 0.01)
                && KeyOrder.page.document.length == 0
        }

        static func type(_ way: TwoWay, _ typist: TwoTypist, _ other: TwoTypist) -> String? {
            defer { for each in [typist, other] { each.controller.deactivateServer(KeyOrder.page) } }
            begin(typist, other, way)
            if way.from == .english {
                guard typesAndDeletes([SwitchTaps.n, SwitchTaps.i]) else { return nil }
            }
            guard typist.controller.composer.inputLanguage == way.from, other.controller.composer.inputLanguage == way.otherIn else { return nil }
            let last = way.last == "same" ? typist : other
            if way.activated == .beforeShift { last.activate() }
            guard SwitchTaps.pressed(SwitchTaps.tap, handedOverAfter: 0.01) else { return nil }
            let switched = KeyOrder.now
            if way.activated == .afterShift { last.activate() }
            guard typist.controller.composer.inputLanguage != way.from else { return "Shift switched nothing" }
            if !way.noticeUp { SwitchTaps.noticeGoes() }
            OffMain.pump(switched + way.pause - 0.06 - KeyOrder.now)
            if way.activated == .beforeTheWord { last.activate() }
            AllInOneIMEInputController.pointerOwner = nil
            guard SwitchTaps.pressed(SwitchTaps.keys(way.keys, first: 0.01, next: way.next), handedOverAfter: way.app) else { return "keys are missing" }
            OffMain.pump(0.1)
            let composed = [typist, other].map(\.engine.rawInput).filter { !$0.isEmpty }
            return "\(composed.joined(separator: "+"))|\(KeyOrder.page.document)"
        }

        static func say(_ name: String, _ way: TwoWay) {
            for (who, typist, other) in [("first", first, second), ("second", second, first)] {
                var seen = Set<String>(), tries = 0
                for _ in 0..<8 where tries < 2 {
                    guard let typed = type(way, typist, other) else { continue }
                    let meant = (log.count("wanted") > 0) == way.noticeUp
                    if meant || typed != way.typed { seen.insert(typed) }
                    tries += meant ? 1 : 0
                }
                OffMain.say("\(name).\(who)", seen.sorted().joined(separator: " or "))
                OffMain.say("\(name).\(who).tries", tries)
            }
        }
    }
    """#
}
