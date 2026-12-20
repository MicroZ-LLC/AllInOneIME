import Foundation
import Testing

@Suite("Start, step 4's field: typed once the window is key; put in without Accessibility", .serialized)
struct StartTryFieldReviewTests {
    @Test func withAccessibilityKeysGoOnlyIntoTheKeyWindowAndTheMagicKeyOnlyOnce() throws {
        let report = try Review076SecondPassChild.run("start-try-input")
        #expect(report["triggerKey"] == "keys", "\(report)")
        #expect(report["triggerNotKey"] == "none", "keys posted with another window key: \(report)")
        #expect(report["triggerTyped"] == "none", "the magic key typed again over what the field has: \(report)")
        #expect(report["triggerStepTwo"] == "none" && report["triggerStepThree"] == "none",
                "the magic key typed outside step 4: \(report)")
        #expect(report["exampleKey"] == "keys" && report["exampleTyped"] == "keys", "an example's click isn't typed: \(report)")
    }

    @Test func withoutAccessibilityTheTextIsPutInTheFieldAndNoKeysArePosted() throws {
        let report = try Review076SecondPassChild.run("start-try-input")
        #expect(report["untrustedTriggerKey"] == "text" && report["untrustedTriggerNotKey"] == "text",
                "the magic key posted as keys macOS drops, or never put in: \(report)")
        #expect(report["untrustedExample"] == "text", "an example's keys posted that macOS drops: \(report)")
        #expect(report["untrustedTriggerTyped"] == "none" && report["untrustedTriggerStepTwo"] == "none"
                    && report["untrustedTriggerStepThree"] == "none", "\(report)")
    }

    @Test func theWindowBecomingKeyOnStepFourAsksForTheMagicKeyUntilTheFieldHasIt() throws {
        let report = try Review076SecondPassChild.run("start-became-key")
        #expect(report["step"] == "4", "\(report)")
        #expect(report["asksAtTwo"] == "0", "asked on step 2: \(report)")
        #expect(report["asksAtThree"] == "0", "asked on step 3: \(report)")
        #expect(report["asksAtFour"] == "1", "step 4 shown behind another window never gets its magic key: \(report)")
        #expect(report["asksAgain"] == "2", "\(report)")
        #expect(report["asksAfterTyped"] == "2", "asked again once the field had it: \(report)")
    }

    @Test func theWindowBecomingKeySaysWhetherKeysMayBePosted() throws {
        let report = try Review076SecondPassChild.run("start-became-key")
        #expect(report["allowedAtFirst"] == "true", "\(report)")
        #expect(report["allowedWithout"] == "false" && report["allowedWith"] == "true", "\(report)")
    }
}
