enum StartTryFieldReviewChild {
    static let ways = #"""

    extension P2 {
        static func tryInputs() {
            func say(_ name: String, example: String?, step: Int = 4, key: Bool, typed: Bool = false, trusted: Bool) {
                let input = StartModel.tryInput(example: example, step: step, windowIsKey: key, typed: typed, trusted: trusted)
                P2.say(name, input.map { $0 == .keys ? "keys" : "text" } ?? "none")
            }
            say("triggerKey", example: nil, key: true, trusted: true)
            say("triggerNotKey", example: nil, key: false, trusted: true)
            say("triggerTyped", example: nil, key: true, typed: true, trusted: true)
            say("triggerStepTwo", example: nil, step: 2, key: true, trusted: true)
            say("triggerStepThree", example: nil, step: 3, key: true, trusted: true)
            say("exampleKey", example: "safari", key: true, trusted: true)
            say("exampleTyped", example: "safari", key: true, typed: true, trusted: true)
            say("untrustedTriggerKey", example: nil, key: true, trusted: false)
            say("untrustedTriggerNotKey", example: nil, key: false, trusted: false)
            say("untrustedTriggerTyped", example: nil, key: true, typed: true, trusted: false)
            say("untrustedTriggerStepTwo", example: nil, step: 2, key: false, trusted: false)
            say("untrustedTriggerStepThree", example: nil, step: 3, key: false, trusted: false)
            say("untrustedExample", example: "200*15%", key: true, typed: true, trusted: false)
        }

        static func windowBecameKey() {
            let defaults = UserDefaults(suiteName: home.appendingPathComponent("start-defaults").path) ?? .standard
            let ours = InputSourceRegistrar.sourceID
            let model = StartModel(defaults: defaults, ourSourceID: ours)
            model.start(currentSourceID: ours)
            say("allowedAtFirst", model.keysAllowed)
            model.windowBecameKey(trusted: true)
            say("asksAtTwo", model.triggerAsks)
            model.permissionsDone()
            model.windowBecameKey(trusted: true)
            say("asksAtThree", model.triggerAsks)
            model.later()
            say("step", model.step)
            model.windowBecameKey(trusted: true)
            say("asksAtFour", model.triggerAsks)
            model.windowBecameKey(trusted: false)
            say("asksAgain", model.triggerAsks)
            say("allowedWithout", model.keysAllowed)
            model.triggerWasTyped()
            model.windowBecameKey(trusted: true)
            say("asksAfterTyped", model.triggerAsks)
            say("allowedWith", model.keysAllowed)
        }

        static func chineseQuestion() {
            func ways(_ setup: ChineseSetup, _ languages: [String]) -> String {
                let asked = ChineseStart.question(setup, systemLanguages: languages)
                return asked.map { $0.map { "\($0.scheme.rawValue)/\($0.characters.rawValue)" }.joined(separator: " ") } ?? "none"
            }
            let pinyin = ChineseTyping(scheme: .full, characters: .simplified)
            say("knownWay", ways(.chosen(pinyin), ["zh-Hans-CN"]))
            say("offered", ways(.ask([pinyin]), ["zh-Hant-HK"]))
            say("english", ways(.none, ["en-US"]))
            say("englishThenHongKong", ways(.none, ["en-HK", "zh-Hant-HK"]))
        }

        static func sourceAdded() {
            let defaults = UserDefaults(suiteName: home.appendingPathComponent("start-defaults").path) ?? .standard
            let model = StartModel(defaults: defaults, ourSourceID: InputSourceRegistrar.sourceID)
            var switches = 0
            func changed(_ added: Bool) { model.inputSourcesChanged(added: added) { switches += 1 } }
            model.start(currentSourceID: "com.apple.keylayout.ABC")
            model.inputSourceAdded(true)
            changed(true)
            say("addedBefore", switches)
            model.inputSourceAdded(false)
            changed(false)
            say("anotherAdded", switches)
            changed(true)
            say("oursAdded", switches)
            changed(true)
            say("toldTwice", switches)
            model.inputSourceChanged(to: InputSourceRegistrar.sourceID)
            changed(false)
            changed(true)
            say("pastStepOne", switches)
        }

        static func startTryField(_ way: String) -> Bool {
            switch way {
            case "start-try-input": tryInputs()
            case "start-became-key": windowBecameKey()
            case "start-source-added": sourceAdded()
            case "start-chinese-question": chineseQuestion()
            default: return false
            }
            return true
        }
    }
    """#
}
