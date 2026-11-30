import AllInOneIMETestSupport
import Foundation
import Testing

// Spec (0.7.6, Obsidian bug 1; seen on screen in Obsidian 1.15.1, its log and its accessibility tree probed): a draft
// typed in Obsidian (an Electron app), the field left with ⌘Tab to another app's text field and back, is lost:
// Obsidian's accessibility tree is asleep
// (Chromium builds it only on demand), its own focused element and the system-wide one tell nothing, at the start and
// on return, and the draft goes ("another element has the focus, or none told"), where WeChat's (an app that tells no
// field) comes back. With the tree awake the same element comes back on return and the draft shows again.
//
// Wanted:
//  a. In an app built on Chromium or Electron (`chromiumApp`) whose focused element is told neither when the draft
//     starts nor on return, with Accessibility allowed, the kept draft shows again (as WeChat's). Where an element is
//     told and differs (Chrome A → B, another field of the same app) it still goes. An app that isn't one, telling none
//     either time, keeps today's behaviour: it goes. Never in a password field or while secure input is on; never
//     without Accessibility.
//  b. The element a draft is told by, in such an app, is asked of the app's own element (as the caret is), not only
//     the system-wide one (Obsidian never shows up there), and the app's tree is woken first: `AXManualAccessibility`
//     set true on its application element, once per process. Never without Accessibility.
//
// The controller runs in a child (ObsidianAcceptanceHarness.swift): its own fields, Accessibility answered by C
// stand-ins as Obsidian answers it on screen (asleep until `AXManualAccessibility` is set; the note's text area then),
// the input method's own `FocusedField` and `DraftKeeper` reading them. "~q" is the draft (the command list, "q" typed).

@Suite(.serialized)
struct ObsidianKeptDraftAcceptanceTests {
    static func run(_ way: String) throws -> ObsidianChild.Report { try ObsidianChild.run("kept:" + way) }

    /// The draft as it was, back in its field: composing, the panel up, nothing of it in the field.
    static func expectBack(_ report: ObsidianChild.Report, round: String = "", _ comment: String) {
        #expect(report["keptOnLeave" + round] == "true" && report["panelOnLeave" + round] == "false",
                "premise (kept, the panel hidden, while the field is left): \(report)")
        #expect(report["restored" + round] == "true" && report["kept" + round] == "false", "\(comment): \(report)")
        #expect(report["input" + round] == report["inputBefore"] && report["input" + round]?.isEmpty == false,
                "not the draft as it was typed: \(report)")
        #expect(report["typed" + round] == "", "something of the draft went into the field: \(report)")
    }

    /// The draft gone, nothing of it in the field.
    static func expectGone(_ report: ObsidianChild.Report, _ comment: String) {
        #expect(report["restored"] == "false" && report["composing"] == "false" && report["kept"] == "false"
                && report["panel"] == "false", "\(comment): \(report)")
        #expect(report["typed"] == "", "something of the draft went into the field: \(report)")
    }

    // MARK: Wanted (fail before the fix)

    /// Obsidian's tree asleep, as on screen: it is woken (`AXManualAccessibility` on Obsidian's application element)
    /// and its own element read, so the note's text area is told when the draft starts and again on return: the draft
    /// shows again, both times it is left and back. The tree is woken once for the process, off the main thread, and
    /// the app's element is asked off the main thread (rule 6).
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

    /// Obsidian's tree that doesn't wake (nothing told by its element or the system-wide one, at the start and on
    /// return), Accessibility allowed: an app built on Chromium or Electron, so no element told both times is its
    /// field (1a), and the draft shows again, as WeChat's does.
    @Test func inAnElectronAppThatTellsNoElementTheKeptDraftComesBack() throws {
        let report = try Self.run("obsidian-never")
        Self.expectBack(report, "the draft didn't come back in an Electron app that told no element at the start and on return")
        #expect(Int(report["manualSets"] ?? "") ?? 0 <= 1, "the tree was asked for more than once: \(report)")
    }

    /// A password field focused in Obsidian (its tree woken): no draft is kept for it (as in any app whose
    /// Accessibility tells a password field), and nothing of it comes back.
    @Test func aPasswordFieldInObsidianKeepsNoDraft() throws {
        let report = try Self.run("obsidian-password")
        #expect(report["keptOnLeave"] == "false", "a draft was kept for an Electron app's password field: \(report)")
        #expect(report["restored"] == "false" && report["typed"] == "", "\(report)")
    }

    /// A live draft in Obsidian (its tree woken, the note's text area told), the focus moved to its search field with
    /// no click (the page's script): the draft ends as a click ends it (#222), nothing of it in a field. Obsidian's
    /// element is asked while the draft is live as Chrome's is (1b: every identity read asks the app's own element).
    @Test func aLiveDraftInObsidianEndsWhenItsFocusMovesToAnotherField() throws {
        let report = try Self.run("obsidian-focus-moves")
        #expect(report["composingAfterMove"] == "false" && report["keptAfterMove"] == "false",
                "the draft stayed live with Obsidian's focus in another field: \(report)")
        #expect(report["typedAfterMove"] == "", "\(report)")
    }

    // MARK: Must stay (pass before the fix too)

    /// Without Accessibility: Obsidian's draft goes (no field can be told), and Accessibility isn't asked or written to.
    @Test func withoutAccessibilityObsidiansDraftGoesAndNothingIsAsked() throws {
        let report = try Self.run("obsidian-never-noax")
        #expect(report["keptOnLeave"] == "true", "premise: \(report)")
        Self.expectGone(report, "the draft came back without Accessibility allowed")
        #expect(report["axCalls"] == "0" && report["manualSets"] == "0",
                "Accessibility asked or set without being allowed: \(report)")
    }

    /// Another field of Obsidian told on return (its search field, not the note's text area): the draft goes.
    @Test func anotherFieldOfObsidianOnReturnDropsTheDraft() throws {
        let report = try Self.run("obsidian-other")
        #expect(report["keptOnLeave"] == "true", "premise: \(report)")
        Self.expectGone(report, "the draft came back in another field of Obsidian")
    }

    /// Secure input on when Obsidian's field takes the focus again (nothing told, Accessibility allowed): the draft goes.
    @Test func secureInputOnReturnDropsObsidiansDraft() throws {
        let report = try Self.run("obsidian-secure")
        #expect(report["keptOnLeave"] == "true", "premise: \(report)")
        Self.expectGone(report, "the draft came back while secure input is on")
    }

    /// Chrome: the same page field told on return: the draft comes back, as before.
    @Test func chromesSameFieldGetsTheDraftBack() throws {
        let report = try Self.run("chrome-same")
        Self.expectBack(report, "the draft didn't come back in Chrome's same field")
    }

    /// Chrome: another page field told on return (A → B): the draft goes, as before.
    @Test func chromesOtherFieldDropsTheDraft() throws {
        let report = try Self.run("chrome-other")
        #expect(report["keptOnLeave"] == "true", "premise: \(report)")
        Self.expectGone(report, "the draft came back in another of Chrome's fields")
    }

    /// An app that isn't built on Chromium or Electron, telling no element at the start and on return (Accessibility
    /// allowed): the draft goes, as before (only an app that tells no field, WeChat, gets it back then).
    @Test func aNativeAppThatTellsNoElementStillDropsTheDraft() throws {
        let report = try Self.run("native-none")
        #expect(report["keptOnLeave"] == "true", "premise: \(report)")
        Self.expectGone(report, "the draft came back in a native app that told no element")
        #expect(report["manualSets"] == "0" && report["otherSets"] == "", "Accessibility written to for a native app: \(report)")
    }
}
