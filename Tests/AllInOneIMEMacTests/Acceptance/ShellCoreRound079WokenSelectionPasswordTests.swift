import AllInOneIMETestSupport
import Foundation
import Testing

// Acceptance tests for the #356 review's follow-up (a) (0.7.9, the shell's round on the core's #19), written from the
// spec by a separate agent (AGENTS.md rules 11 and 20): the implementer never edits this file, nor
// ShellCoreRound079Child.swift and ShellCoreRound079ChildHarness.swift; if a test looks wrong, say so in the PR.
//
// The spec (the #356 review, 2026-12-17, follow-up (a)): `readSelectionAfterKey`, for an app whose accessibility tree the
// shell wakes (Microsoft Teams, Slack and Electron apps alike), goes through `SelectedText.readWithAccessibility`, which
// refuses only a focused element whose subrole is read back as a password field's. The core lets the selection be read
// after the key in such an app (`readTellsField` is true where `SessionServices.wakesTree` is: an Electron app with a
// tree to wake, and a web view host). Require `FrontContextReader.isNoPassword(focused)` after the wake, as
// `SelectedText.readInBrowser` does for a Chromium browser: a focused field whose password state can't be told gives no
// selection; one known to be no password field still gives its selection.
//
// Decisions where the spec leaves room (nobody could be asked):
//   - "Password state unknown" is what `FrontContextReader.passwordState` calls unknown: the field's role is read (a
//     text area) and its subrole read gets no answer in time (`kAXErrorCannotComplete`); its selection read back stays
//     readable ("hello"). Today's `readWithAccessibility` reads it: no subrole read back as a password field's.
//   - How the read is reached: the session was told no password field as the field took the focus (its subrole had no
//     value then), and the field's subrole can't be read by the time the selection is read after the trigger key (the
//     app busy, or the focus moved inside it). The read after the key reads the element it finds then; that element's
//     own state decides. (The core's other path, the session's password state itself unknown in such an app, asks no
//     read after the magic key at the pinned core: the key's read asks no selected range there.)
//   - Both kinds the core counts (`SessionServices.wakesTree` on the Mac: `FrontContextReader.wakesTree` or a web view
//     host) are tested: an Electron app, whose read wakes its tree (`AXManualAccessibility`), and a web view host
//     (Microsoft Teams's id and frameworks), read as any other app since R9, its page tree never woken by a key.
//   - "Gives no selection": the draft takes none, and the field's selected text isn't read at all (no
//     `AXSelectedText` copy after the key).
//
// Reproductions (rule 20): on 0.7.9/shell-core-round at 30d1878a the unknown cases fail by assertion for that reason (the
// field's selected text is read once after the key and the draft takes "hello", in both kinds); the known cases pass
// (controls). `SelectedText`'s focused element refused unless `FrontContextReader.isNoPassword` (a prototype, not part of
// this change) passes all four.
//
// How: ShellCoreRound079Child (its header): the input method's controller as shipped, Accessibility answered by C stand-ins
// (every call recorded), the app made to run in the Dock's process with a bundle of its kind; "~" (the command trigger
// there) pressed in a field that tells IMK no range, so the selection is read after the key. No seam is needed.
@Suite(.serialized)
struct ShellCoreRound079WokenSelectionPasswordTests {
    typealias Report = ShellCoreRound079Child.Report

    /// The kinds of app whose tree the shell wakes for its fields, as the core counts them.
    enum Kind: String, CaseIterable, Sendable, CustomTestStringConvertible {
        case electron, webview
        var testDescription: String { self == .electron ? "an Electron app (Slack alike)" : "a web view host (Microsoft Teams)" }
        /// How the product tells it (`AllInOneIMEInputController.chromiumApps`), over the bundle the child made.
        var told: String {
            self == .electron ? "browser=false chromium=true electron=true webViewHost=false"
                : "browser=false chromium=true electron=false webViewHost=true"
        }
    }

    /// The trigger pressed in `kind`'s field, its subrole readable (`known`) or not (`unknown`) after the focus.
    static func select(_ kind: Kind, _ password: String) throws -> Report {
        let report = try ShellCoreRound079Child.run("select:\(kind.rawValue):\(password)")
        premise(report, kind: kind)
        return report
    }

    /// The run is the one it stands for: the app told as its kind, its field told no password field as it took the focus
    /// (asked of Accessibility), the trigger taken and a draft started with a selection read following it, the window in
    /// front never asked for (the other read of a page), nothing still waited for at the end.
    static func premise(_ report: Report, kind: Kind, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(report["kind"] == kind.told, "premise: the app isn't told as \(kind): \(report["kind"] ?? "?")",
                sourceLocation: sourceLocation)
        #expect((report.int("passwordAsked") ?? -1) >= 0 && (report.int("subroleReadsAtFocus") ?? 0) >= 1,
                "premise: the field's password check wasn't asked of Accessibility as it took the focus: \(report)",
                sourceLocation: sourceLocation)
        #expect(report["handled"] == "true" && report["composing"] == "true",
                "premise: the trigger started no draft: \(report)", sourceLocation: sourceLocation)
        #expect(report["pendingAfterKey"] == "true",
                "premise: no selection read follows the key (the field tells IMK no range): \(report)", sourceLocation: sourceLocation)
        #expect(report["frontAsked"] == "0", "premise: the window in front was asked for: \(report)", sourceLocation: sourceLocation)
        #expect(report["pendingAtEnd"] == "false", "premise: the draft still waits for the selection at the end: \(report)",
                sourceLocation: sourceLocation)
    }

    /// The focused field's subrole can't be read when the selection is read after the key (its password state
    /// unknown): no selection is read, and the draft takes none. Fails today: `readWithAccessibility` refuses only a
    /// subrole read back as a password field's, so "hello" is read and taken.
    @Test(arguments: Kind.allCases)
    func aWokenAppsFieldWhosePasswordStateIsUnknownGivesNoSelection(kind: Kind) throws {
        let report = try Self.select(kind, "unknown")
        #expect(report["selectedTextReadsAfterKey"] == "0",
                "\(kind): the selected text of a field whose password state is unknown was read after the key: \(report)")
        #expect(report["selection"] == "",
                "\(kind): the draft took the selection of a field whose password state is unknown: \(report["selection"] ?? "?")")
    }

    /// Control (passes today and after): the field known to be no password field (no subrole) still gives its
    /// selection after the key.
    @Test(arguments: Kind.allCases)
    func aWokenAppsFieldKnownToBeNoPasswordFieldStillGivesItsSelection(kind: Kind) throws {
        let report = try Self.select(kind, "known")
        #expect(report["selection"] == "hello",
                "\(kind): the selection of a field known to be no password field wasn't taken after the key: \(report)")
    }
}
