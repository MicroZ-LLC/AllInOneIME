import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized)
struct ObsidianKeptDraftAcceptanceTests {
    static func run(_ way: String) throws -> ObsidianChild.Report { try ObsidianChild.run("kept:" + way) }

    static func expectBack(_ report: ObsidianChild.Report, round: String = "", _ comment: String) {
        #expect(report["keptOnLeave" + round] == "true" && report["panelOnLeave" + round] == "false",
                "premise (kept, the panel hidden, while the field is left): \(report)")
        #expect(report["restored" + round] == "true" && report["kept" + round] == "false", "\(comment): \(report)")
        #expect(report["input" + round] == report["inputBefore"] && report["input" + round]?.isEmpty == false,
                "not the draft as it was typed: \(report)")
        #expect(report["typed" + round] == "", "something of the draft went into the field: \(report)")
    }

    static func expectGone(_ report: ObsidianChild.Report, _ comment: String) {
        #expect(report["restored"] == "false" && report["composing"] == "false" && report["kept"] == "false"
                && report["panel"] == "false", "\(comment): \(report)")
        #expect(report["typed"] == "", "something of the draft went into the field: \(report)")
    }

    @Test func obsidiansTreeIsWokenAndTheKeptDraftComesBackInItsField() throws {
        let report = try Self.run("obsidian-wakes")
        Self.expectBack(report, "the draft didn't come back in Obsidian's field (its tree asleep, as on screen)")
        if report["restored"] == "true" { Self.expectBack(report, round: "Again", "the draft didn't come back the second time") }
        #expect(report["manualSets"] == "1",
                "Obsidian's tree wasn't woken once for its process (AXManualAccessibility set true \(report["manualSets"] ?? "?") times): \(report)")
        #expect(report["manualSetsOnMain"] == "0", "the tree was woken on the main thread: \(report)")
        #expect(Int(report["appFocusReads"] ?? "") ?? 0 >= 1, "Obsidian's own element was never asked: \(report)")
        #expect(report["appFocusReadsOnMain"] == "0", "Obsidian's element was asked on the main thread: \(report)")
    }

    @Test func inAnElectronAppThatTellsNoElementTheKeptDraftComesBack() throws {
        let report = try Self.run("obsidian-never")
        Self.expectBack(report, "the draft didn't come back in an Electron app that told no element at the start and on return")
        #expect(Int(report["manualSets"] ?? "") ?? 0 <= 1, "the tree was asked for more than once: \(report)")
    }

    @Test func aPasswordFieldInObsidianKeepsNoDraft() throws {
        let report = try Self.run("obsidian-password")
        #expect(report["keptOnLeave"] == "false", "a draft was kept for an Electron app's password field: \(report)")
        #expect(report["restored"] == "false" && report["typed"] == "", "\(report)")
    }

    @Test func aLiveDraftInObsidianEndsWhenItsFocusMovesToAnotherField() throws {
        let report = try Self.run("obsidian-focus-moves")
        #expect(report["composingAfterMove"] == "false" && report["keptAfterMove"] == "false",
                "the draft stayed live with Obsidian's focus in another field: \(report)")
        #expect(report["typedAfterMove"] == "", "\(report)")
    }

    @Test func withoutAccessibilityObsidiansDraftGoesAndNothingIsAsked() throws {
        let report = try Self.run("obsidian-never-noax")
        #expect(report["keptOnLeave"] == "true", "premise: \(report)")
        Self.expectGone(report, "the draft came back without Accessibility allowed")
        #expect(report["axCalls"] == "0" && report["manualSets"] == "0",
                "Accessibility asked or set without being allowed: \(report)")
    }

    @Test func anotherFieldOfObsidianOnReturnDropsTheDraft() throws {
        let report = try Self.run("obsidian-other")
        #expect(report["keptOnLeave"] == "true", "premise: \(report)")
        Self.expectGone(report, "the draft came back in another field of Obsidian")
    }

    @Test func secureInputOnReturnDropsObsidiansDraft() throws {
        let report = try Self.run("obsidian-secure")
        #expect(report["keptOnLeave"] == "true", "premise: \(report)")
        Self.expectGone(report, "the draft came back while secure input is on")
    }

    @Test func chromesSameFieldGetsTheDraftBack() throws {
        let report = try Self.run("chrome-same")
        Self.expectBack(report, "the draft didn't come back in Chrome's same field")
    }

    @Test func chromesOtherFieldDropsTheDraft() throws {
        let report = try Self.run("chrome-other")
        #expect(report["keptOnLeave"] == "true", "premise: \(report)")
        Self.expectGone(report, "the draft came back in another of Chrome's fields")
    }

    @Test func aNativeAppThatTellsNoElementStillDropsTheDraft() throws {
        let report = try Self.run("native-none")
        #expect(report["keptOnLeave"] == "true", "premise: \(report)")
        Self.expectGone(report, "the draft came back in a native app that told no element")
        #expect(report["manualSets"] == "0" && report["otherSets"] == "", "Accessibility written to for a native app: \(report)")
    }
}
