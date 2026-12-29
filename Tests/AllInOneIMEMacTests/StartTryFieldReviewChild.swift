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

        static func startTryField(_ way: String) -> Bool {
            switch way {
            case "start-try-input": tryInputs()
            case "start-became-key": windowBecameKey()
            default: return false
            }
            return true
        }
    }
    """#
}
