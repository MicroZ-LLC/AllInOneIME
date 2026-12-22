import CoreGraphics
import Foundation
import Testing

@testable import AllInOneIMEMac

@Suite(.serialized)
struct MagicChordTakeoverKeyTapAcceptanceTests {
    @Test func theFirstPressOfTheChordIsKeptFromTheOtherApp() throws {
        let report = try ControllerOffMainChild.run("tap-takeover-first")
        #expect(report["client"] == "true", "the controller's client() isn't the test field: \(report)")
        #expect(report["plainPassed"] == "true", "a plain key with nothing open was kept: \(report)")
        #expect(report["down"] == "true", "the chord's first press reached the other app: \(report)")
        #expect(report["draft"] == "true", "the chord didn't open the commands: \(report)")
        #expect(report["up"] == "true", "the chord's key up reached the other app: \(report)")
    }

    @Test func repeatsAndASecondPressWithMarkedTextInTheFieldAreKept() throws {
        let report = try ControllerOffMainChild.run("tap-takeover-marked")
        #expect(report["first"] == "true" && report["draft"] == "true", "the first press didn't open the commands: \(report)")
        #expect(report["markedAtRepeat"] == "true", "no marked text of ours when the repeat came: \(report)")
        #expect(report["repeat"] == "true", "an auto-repeat reached the other app: \(report)")
        #expect(report["repeatAgain"] == "true", "a later auto-repeat reached the other app: \(report)")
        #expect(report["repeatUp"] == "true", "the key up after the repeats reached the other app: \(report)")
        #expect(report["typed"] == "true" && report["markedAtSecond"] == "true",
                "no marked text of ours when the second press came: \(report)")
        #expect(report["second"] == "true", "the second press reached the other app: \(report)")
        #expect(report["secondUp"] == "true", "the second press's key up reached the other app: \(report)")
        #expect(report["stillDraft"] == "true", "the command draft was lost: \(report)")
    }

    @Test func aNewControllerKeepsTheChordRightAfterItAttachesBeforeItsSettingsAreApplied() throws {
        let report = try ControllerOffMainChild.run("tap-takeover-cold")
        #expect(report["client"] == "true", "the controller's client() isn't the test field: \(report)")
        #expect(report["unapplied"] == "true", "the controller already had the chord: the test proves nothing: \(report)")
        #expect(report["down"] == "true", "the first press after the focus reached the other app: \(report)")
        #expect(report["draft"] == "true", "the chord didn't open the commands: \(report)")
        #expect(report["up"] == "true", "the chord's key up reached the other app: \(report)")
    }

    @Test func aStalledMainThreadKeepsTheChordItsRepeatsAndItsKeyUp() throws {
        let report = try ControllerOffMainChild.run("tap-takeover-stall")
        #expect(report["finished"] == "true", "the tap waited on the held main thread: \(report)")
        #expect(report["down"] == "1", "the chord reached the other app during a stall: \(report)")
        #expect(report["repeat"] == "1", "an auto-repeat reached the other app during a stall: \(report)")
        #expect(report["up"] == "1", "the key up reached the other app during a stall: \(report)")
        #expect(report["plainPassed"] == "1", "a plain key was kept during a stall: \(report)")
        #expect(report["recovered"] == "true", "\(report)")
    }

    @Test func aFieldThatIsNoLongerServedLeavesTheChordToTheApp() throws {
        let report = try ControllerOffMainChild.run("tap-takeover-detached")
        #expect(report["attachedKept"] == "true", "the chord wasn't kept while attached: \(report)")
        #expect(report["down"] == "true" && report["repeat"] == "true" && report["up"] == "true",
                "a detached field's chord didn't reach the app: \(report)")
    }

    @Test func aSecureFieldLeavesTheChordToTheApp() throws {
        let report = try ControllerOffMainChild.run("tap-takeover-secure")
        #expect(report["down"] == "true" && report["repeat"] == "true" && report["up"] == "true",
                "a password field's chord didn't reach the app: \(report)")
        #expect(report["plainFieldKept"] == "true", "the chord wasn't kept once secure input was off: \(report)")
    }

    static let chordKey: Int64 = 49
    static let option = CGEventFlags.maskAlternate.rawValue

    static func attachedState() -> KeyTapState {
        var state = KeyTapState()
        state.attach()
        state.chord = (chordKey, option)
        return state
    }

    @Test func theChordsRepeatsAreRoutedToTheMainThreadAndItsKeyUpFollowsTheKeyTaken() {
        var state = Self.attachedState()
        let first = state.route(keyDown: true, keyCode: Self.chordKey, flags: Self.option)
        state.took(keyCode: Self.chordKey)
        let repeated = state.route(keyDown: true, keyCode: Self.chordKey, flags: Self.option)
        let up = state.route(keyDown: false, keyCode: Self.chordKey, flags: Self.option)
        let secondUp = state.route(keyDown: false, keyCode: Self.chordKey, flags: Self.option)
        #expect(first == .askMain && repeated == .askMain)
        #expect(up == .take && secondUp == .pass)
    }

    @Test func withTheMainThreadBehindTheChordItsRepeatsAndKeyUpAreTaken() {
        var state = Self.attachedState()
        state.mainDidNotAnswer()
        let first = state.route(keyDown: true, keyCode: Self.chordKey, flags: Self.option)
        let repeated = state.route(keyDown: true, keyCode: Self.chordKey, flags: Self.option)
        let up = state.route(keyDown: false, keyCode: Self.chordKey, flags: Self.option)
        let plain = state.route(keyDown: true, keyCode: 0, flags: 0)
        #expect(first == .take && repeated == .take && up == .take)
        #expect(plain == .pass)
        state.detach()
        let detached = state.route(keyDown: true, keyCode: Self.chordKey, flags: Self.option)
        #expect(detached == .pass)
    }

    static let harness = #"""

    @MainActor
    enum TakeoverTap {
        static let chord = KeyShortcut(keyCode: 49, modifiers: .option, name: "⌥Space")
        static let field = OffMainField()
        static var cold: AllInOneIMEInputController?

        static var config: Config {
            var config = Config.default
            config.setOrder([Language.english])
            config.autocomplete = false
            config.findRaycastScripts = false
            config.magicChord = chord
            return config
        }

        static func run(_ way: String) {
            KeyGuard.shared.installTestPort()
            UpdateController.shared.checksInBackground = false
            standInClient()
            let made = config
            OffMain.controller.services.loadSettings = { made }
            OffMain.controller.applySettings()
            switch way {
            case "tap-takeover-first": firstPress()
            case "tap-takeover-marked": marked()
            case "tap-takeover-cold": newController()
            case "tap-takeover-stall": stall()
            case "tap-takeover-detached": detached()
            case "tap-takeover-secure": secure()
            default: exit(3)
            }
        }

        static func standInClient() {
            let served = field
            let answer: @convention(block) (AnyObject) -> AnyObject = { _ in served }
            guard let method = class_getInstanceMethod(IMKInputController.self, NSSelectorFromString("client")) else { exit(3) }
            method_setImplementation(method, imp_implementationWithBlock(answer))
        }

        static func isServed(_ controller: AllInOneIMEInputController) -> Bool {
            (controller.client() as AnyObject?) === field
        }

        nonisolated static func pressed(_ code: CGKeyCode = 49, down: Bool = true, flags: CGEventFlags = .maskAlternate,
                                        repeated: Bool = false) -> Bool {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down) else { exit(3) }
            event.flags = flags
            event.setIntegerValueField(.keyboardEventAutorepeat, value: repeated ? 1 : 0)
            return keyTap.callback(down ? .keyDown : .keyUp, event) == nil
        }

        static func handedOver(_ characters: String, unmodified: String, code: UInt16, flags: NSEvent.ModifierFlags) -> Bool {
            guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                               timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil,
                                               characters: characters, charactersIgnoringModifiers: unmodified,
                                               isARepeat: false, keyCode: code) else { exit(3) }
            return OffMain.controller.handle(event, client: field)
        }

        static func firstPress() {
            OffMain.controller.attachKeyGuard()
            OffMain.say("client", isServed(OffMain.controller))
            OffMain.say("plainPassed", !pressed(0, flags: []))
            OffMain.say("down", pressed())
            OffMain.say("draft", OffMain.controller.composer.isComposing)
            OffMain.say("up", pressed(down: false))
        }

        static func marked() {
            field.app = "com.apple.Terminal"
            OffMain.controller.activateServer(field)
            OffMain.say("first", handedOver("\u{A0}", unmodified: " ", code: 49, flags: [.option]))
            OffMain.say("draft", OffMain.controller.composer.isComposing)
            OffMain.say("markedAtRepeat", OffMain.controller.hasMarkedText)
            OffMain.say("repeat", pressed(repeated: true))
            OffMain.say("repeatAgain", pressed(repeated: true))
            OffMain.say("repeatUp", pressed(down: false))
            OffMain.say("typed", handedOver("q", unmodified: "q", code: 12, flags: []))
            OffMain.say("markedAtSecond", OffMain.controller.hasMarkedText)
            OffMain.say("second", pressed())
            OffMain.say("secondUp", pressed(down: false))
            OffMain.say("stillDraft", OffMain.controller.composer.isComposing)
        }

        static func newController() {
            guard let made = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else { exit(3) }
            cold = made
            let settings = config
            made.services.loadSettings = { settings }
            made.services.secureInputActive = { false }
            OffMain.say("client", isServed(made))
            OffMain.say("unapplied", made.composer.magicChord == nil)
            made.attachKeyGuard()
            OffMain.say("down", pressed())
            OffMain.say("draft", made.composer.isComposing)
            OffMain.say("up", pressed(down: false))
        }

        static func stall() {
            OffMain.controller.attachKeyGuard()
            let counts = OffMainCount()
            let done = DispatchSemaphore(value: 0)
            Thread {
                if pressed() { counts.add("down") }
                if pressed(repeated: true) { counts.add("repeat") }
                if pressed(down: false) { counts.add("up") }
                if !pressed(0, flags: []) { counts.add("plainPassed") }
                done.signal()
            }.start()
            OffMain.say("finished", done.wait(timeout: .now() + 1.5) == .success)
            for key in ["down", "repeat", "up", "plainPassed"] { OffMain.say(key, counts.get(key)) }
            OffMain.say("recovered", OffMain.pump(2) { !keyTap.state.withLock { $0.mainBehind } })
        }

        static func detached() {
            OffMain.controller.attachKeyGuard()
            let down = pressed(), up = pressed(down: false)
            OffMain.say("attachedKept", down && up)
            KeyGuard.shared.detach(OffMain.controller)
            OffMain.say("down", !pressed())
            OffMain.say("repeat", !pressed(repeated: true))
            OffMain.say("up", !pressed(down: false))
        }

        static func secure() {
            OffMain.controller.services.secureInputActive = { true }
            SecureInput.probe = { { -1 } }
            OffMain.controller.attachKeyGuard()
            OffMain.say("down", !pressed())
            OffMain.say("repeat", !pressed(repeated: true))
            OffMain.say("up", !pressed(down: false))
            OffMain.controller.services.secureInputActive = { false }
            SecureInput.probe = { nil }
            let down = pressed(), up = pressed(down: false)
            OffMain.say("plainFieldKept", down && up)
        }
    }
    """#
}
