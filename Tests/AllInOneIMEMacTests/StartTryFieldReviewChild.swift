// The ways of StartTryFieldReviewTests in the child process of Review076SecondPassChild (compiled into it after the About
// review's, and asked by that suite's dispatch for a way none of the others knows): when and how the start's try step
// (step 4 since 0.7.7's Permissions step; step 3 before) puts the magic key, or an example, into its field
// (`StartModel.tryInput`, `StartModel.windowBecameKey`). Nothing is posted, no window shown: the model alone, with
// defaults in the test's folder.

enum StartTryFieldReviewChild {
    static let ways = #"""

    extension P2 {
        /// `StartModel.tryInput` for each case `name`, as "keys", "text" or "none".
        static func tryInputs() {
            func say(_ name: String, example: String?, step: Int = 4, key: Bool, typed: Bool = false, trusted: Bool) {
                let input = StartModel.tryInput(example: example, step: step, windowIsKey: key, typed: typed, trusted: trusted)
                P2.say(name, input.map { $0 == .keys ? "keys" : "text" } ?? "none")
            }
            // With Accessibility: keys, only into the key window's field; the magic key alone only once, and only on step 4.
            say("triggerKey", example: nil, key: true, trusted: true)
            say("triggerNotKey", example: nil, key: false, trusted: true)
            say("triggerTyped", example: nil, key: true, typed: true, trusted: true)
            say("triggerStepTwo", example: nil, step: 2, key: true, trusted: true)
            say("triggerStepThree", example: nil, step: 3, key: true, trusted: true)
            say("exampleKey", example: "safari", key: true, trusted: true)
            say("exampleTyped", example: "safari", key: true, typed: true, trusted: true)
            // Without it: text put in the field, the window key or not; still the magic key alone only once, on step 4.
            say("untrustedTriggerKey", example: nil, key: true, trusted: false)
            say("untrustedTriggerNotKey", example: nil, key: false, trusted: false)
            say("untrustedTriggerTyped", example: nil, key: true, typed: true, trusted: false)
            say("untrustedTriggerStepTwo", example: nil, step: 2, key: false, trusted: false)
            say("untrustedTriggerStepThree", example: nil, step: 3, key: false, trusted: false)
            say("untrustedExample", example: "200*15%", key: true, typed: true, trusted: false)
        }

        /// A model on step 4 (reached while the window wasn't key): the asks the window becoming key makes, before and
        /// after the field had its magic key, and on steps 2 (Permissions) and 3; what it says of Accessibility after each.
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
            // Its ask came to nothing (the window left again before the keys): asked again as it comes back.
            model.windowBecameKey(trusted: false)
            say("asksAgain", model.triggerAsks)
            say("allowedWithout", model.keysAllowed)
            model.triggerWasTyped()
            model.windowBecameKey(trusted: true)
            say("asksAfterTyped", model.triggerAsks)
            say("allowedWith", model.keysAllowed)
        }

        /// This suite's way `way`; false: none of that name.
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
