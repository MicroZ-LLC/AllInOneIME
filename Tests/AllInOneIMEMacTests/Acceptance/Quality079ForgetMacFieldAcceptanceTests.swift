import Foundation
import Testing

@Suite(.serialized)
struct Quality079ForgetMacFieldAcceptanceTests {
    typealias Child = Quality079ForgetMacChild
    static func run(_ way: String) throws -> [String: String] { try Child.run(Child.today, way) }

    @Test(arguments: ["composing", "kept"])
    func aFieldAlreadyComposingShowsNoForgottenQuestion(_ how: String) throws {
        let r = try Self.run("list-" + how)
        #expect(r["listedBefore"] == "true", "setup: the question wasn't listed before: \(r)")
        if how == "kept" { #expect(r["keptOnLeave"] == "true" && r["restored"] == "true", "setup: \(r)") }
        #expect(r["listedAfter"] == "false", "the forgotten question is still listed: \(r)")
        #expect(r["listedAfterKey"] == "false", "listed after ↓: \(r)")
        #expect(r["answerShown"] == "false", "1 showed the forgotten question's saved answer: \(r)")
    }

    @Test func aNewCompositionAfterwardsListsNothing() throws {
        let r = try Self.run("list-new")
        #expect(r["listedAfter"] == "false", "\(r)")
    }

    @Test(arguments: ["before-save", "broken-config"])
    func anAnswerArrivingAfterRememberIsOffIsNotKept(_ when: String) throws {
        let r = try Self.run("late-" + when)
        #expect(r["asked"] == "true" && r["answered"] == "true", "setup: \(r)")
        #expect(r["lateOnDisk"] == "false", "the late question was written to disk: \(r)")
        #expect(r["lateShown"] == "false", "the late question is listed: \(r)")
    }

    @Test(arguments: ["composing", "kept"])
    func typedUnsentTextIsKeptWhenRememberGoesOff(_ how: String) throws {
        let r = try Self.run("typed-" + how)
        #expect(r["draftKept"] == "true", "the unsent text is gone: \(r)")
        #expect(r["typedIntoField"] == "false", "\(r)")
    }

    static let ways = #"""

    /// Answers held until the way gives them (`answer`), behind the on-device model's interface: nothing is sent.
    final class ForgetHeldModel: AppleModelBackend, @unchecked Sendable {
        private let lock = NSLock()
        private var waiting: [AsyncThrowingStream<AppleModelSnapshot, Error>.Continuation] = []
        private var asked = 0
        var availability: AppleModelAvailability { .available }
        var contextSize: Int { 4096 }
        var supportedLanguages: Set<String> { ["en", "zh"] }
        var requests: Int { lock.withLock { asked } }

        func respond(to request: AppleModelRequest) -> AsyncThrowingStream<AppleModelSnapshot, Error> {
            AsyncThrowingStream { continuation in
                lock.withLock {
                    waiting.append(continuation)
                    asked += 1
                }
            }
        }

        func answer(_ text: String) {
            let all = lock.withLock { () -> [AsyncThrowingStream<AppleModelSnapshot, Error>.Continuation] in
                defer { waiting = [] }
                return waiting
            }
            for continuation in all {
                continuation.yield(AppleModelSnapshot(text: text))
                continuation.finish()
            }
        }
    }

    @MainActor
    enum ForgetFieldWays {
        typealias F = Forget
        static let model = ForgetHeldModel()
        static let late = "tell me about the late question"
        static let unsent = "my own unsent words"
        static var controller: AllInOneIMEInputController { OffMain.controller }
        static let codes: [Character: UInt16] = [
            "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13,
            "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "o": 31, "u": 32, "i": 34, "p": 35, "l": 37, "j": 38, "k": 40,
            "n": 45, "m": 46, " ": 49,
        ]

        /// The controller as the app wires it (see the suite), in a field of its own that has the focus.
        static func make() -> OffMainField {
            F.writeConfig(remember: true)
            KeptDrafts.make()
            controller.services.loadSettings = { LiveConfig.current }
            let asWritten = LiveConfig.current
            controller.services.converter = Converter(loadConfig: { asWritten }, appleModel: model)
            controller.applySettings()
            controller.composer.setInputMode(.english)
            let field = OffMainField()
            controller.activateServer(field)
            F.openSettings()
            return field
        }

        static func press(_ characters: String, code: UInt16, into field: OffMainField) {
            KeptDrafts.press(characters, code: code, on: controller, into: field)
        }

        static func type(_ text: String, into field: OffMainField) {
            for character in text { press(String(character), code: codes[character] ?? 0, into: field) }
        }

        /// "@question " typed: the recent questions listed.
        static func questionList(in field: OffMainField) {
            KeptDrafts.press("@", code: 19, shift: true, on: controller, into: field)
            type("question", into: field)
            press("\t", code: 48, into: field)
            OffMain.pump(0.1)
        }

        /// Everything the panel would show, and the composer's list.
        static func listed(_ text: String) -> Bool {
            String(describing: controller.session.panelModel()).contains(text)
                || controller.composer.questionMatches.contains { $0.question == text }
        }

        /// Shown after the switch went off, then after ↓, then after 1 (a saved answer).
        static func sayListedAfter(in field: OffMainField) {
            F.say("listedAfter", listed(F.secret))
            let down = UnicodeScalar(UInt32(NSDownArrowFunctionKey)).map { String(Character($0)) } ?? ""
            press(down, code: 125, into: field)
            F.say("listedAfterKey", listed(F.secret))
            press("1", code: 18, into: field)
            F.say("answerShown", String(describing: controller.session.panelModel()).contains(F.secretAnswer))
        }

        static func list(kept: Bool) {
            F.seed([F.secret])
            let field = make()
            questionList(in: field)
            F.say("listedBefore", listed(F.secret))
            if kept {
                controller.deactivateServer(field)
                F.say("keptOnLeave", controller.session.keepsDraft)
            }
            F.turnOff(saved: true)
            F.drainFileQueue()
            if kept {
                controller.activateServer(field)
                OffMain.pump(0.3)
                F.say("restored", KeptDrafts.restored)
            }
            sayListedAfter(in: field)
        }

        static func listNew() {
            F.seed([F.secret])
            let field = make()
            F.turnOff(saved: true)
            F.drainFileQueue()
            questionList(in: field)
            F.say("listedAfter", listed(F.secret))
        }

        static func late(brokenConfig: Bool) {
            F.seed([F.shared])
            let field = make()
            questionList(in: field)
            type(late, into: field)
            press("\r", code: 36, into: field)
            F.say("asked", OffMain.pump(5) { model.requests == 1 })
            F.turnOff(saved: brokenConfig)
            if brokenConfig {
                F.drainFileQueue()
                F.must("the config broken") { try "{ \"rememberQuestions\": false, }".write(to: Config.defaultURL, atomically: true, encoding: .utf8) }
            }
            model.answer("The late answer")
            F.say("answered", OffMain.pump(10) { controller.composer.phase == .choosing })
            if !brokenConfig { F.settings?.save() }
            F.drainFileQueue()
            F.say("lateOnDisk", F.onDisk().contains(late))
            F.say("lateShown", F.shown().contains(late))
        }

        static func typed(kept: Bool) {
            F.seed([F.secret])
            let field = make()
            questionList(in: field)
            type(unsent, into: field)
            if kept { controller.deactivateServer(field) }
            F.turnOff(saved: true)
            F.drainFileQueue()
            if kept {
                controller.activateServer(field)
                OffMain.pump(0.3)
            }
            F.say("draftKept", controller.composer.draft.contains(unsent))
            F.say("typedIntoField", field.document.contains(unsent))
        }

        static func run(_ way: String) -> Bool {
            switch way {
            case "list-composing": list(kept: false)
            case "list-kept": list(kept: true)
            case "list-new": listNew()
            case "late-before-save": late(brokenConfig: false)
            case "late-broken-config": late(brokenConfig: true)
            case "typed-composing": typed(kept: false)
            case "typed-kept": typed(kept: true)
            default: return false
            }
            return true
        }
    }

    """#
}
