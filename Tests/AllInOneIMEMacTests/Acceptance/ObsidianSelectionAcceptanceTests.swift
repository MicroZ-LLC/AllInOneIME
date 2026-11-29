import AllInOneIMETestSupport
import Foundation
import Testing

// Spec (0.7.6, Obsidian bug 2; seen on screen in Obsidian 1.15.1): DATA LOSS. `hello` selected in an
// Obsidian note, `~bold` (the snippet `**{selection}**`), ⏎: the note held `****`, `hello` gone. In the runs that
// failed no selection was read (no "selection read" line in the log, no "On the selection" row): Obsidian told none
// through IMK, and Accessibility's read after the key (`SelectedText.readWithAccessibility`) asks the system-wide
// focused element, which is nil for Obsidian (its tree asleep, and it never shows up there). The snippet's result, built
// without the selection, then went in with no range, which Electron puts in place of what is still selected.
//
// Wanted:
//  a. The read after the key asks the focused element of the app being typed in (its own element, by the field's
//     bundle id; the system-wide one where there is none), waking an Electron app's tree as the kept draft's reads do
//     (`AXManualAccessibility`, once per process) and waiting for it briefly (half a second at most in all), off the
//     main thread. Then the panel says "On the selection" and the result is `**hello**`.
//  b. Never a selection replaced by a result built without it: in an app built on Chromium or Electron, with no
//     selection read (none told through IMK, none by Accessibility), the result goes in at the caret, with an explicit
//     zero-length range at the end of what IMK says is selected (`selectedRange().location + length`) where IMK tells a
//     range; where it tells none, as today. A selection that was read is replaced as today (by its range, or with no
//     range where Accessibility read it). Native apps (TextEdit) are unchanged.
//  c. The log says which way it went, never the text: "selection read (AX…" as today, and a line "inserted at the
//     caret, selection not told".
//
// The controller runs in a child (ObsidianAcceptanceHarness.swift): an Electron field of its own that honours a range
// given with text and puts text given with none in place of what it has selected (as Electron does), Accessibility
// answered by C stand-ins as Obsidian answers it (asleep until `AXManualAccessibility` is set), the input method's own
// `FocusedField`, `SelectedText` and password-field check (`focusedFieldReaders.isSecure`) reading them, except where a
// test says the field was told to be no password field.

@Suite(.serialized)
struct ObsidianSelectionAcceptanceTests {
    static func run(_ way: String) throws -> ObsidianChild.Report { try ObsidianChild.run("sel:" + way) }

    /// The selection read, the panel saying so, and `**hello**` in its place, nothing left marked.
    static func expectReplaced(_ report: ObsidianChild.Report, _ comment: String) {
        #expect(report["selectionRead"] == "hello", "\(comment): no selection read (\(report["selectionRead"] ?? "?")): \(report)")
        #expect(report["header"]?.hasPrefix("On the selection") == true, "the panel doesn't say \"On the selection\": \(report)")
        #expect(report["document"] == "**hello**" && report["marked"] == "",
                "the note holds \"\(report["document"] ?? "?")\", not **hello**: \(report)")
        #expect(report["returnReachedPage"] == "false", "the ⏎ that put the result in reached the page: \(report)")
    }

    /// No selection read, and nothing selected taken out: `****` put in after `hello`, at the end of the range IMK
    /// tells selected ({0, 5}), with that zero-length range given ({5, 0}), and the log saying so (never the text).
    static func expectInsertedAtTheCaret(_ report: ObsidianChild.Report) {
        #expect(report["selectionRead"] == "", "premise (no selection read): \(report)")
        // The keys typed after the trigger (`bold`) take nothing out either: marked text with no range takes the place
        // of what is selected, in Electron as in any field (`beforeReturn`: the field's text and selection before ⏎).
        #expect(report["beforeReturn"]?.hasPrefix("hello|") == true,
                "the selected text was taken out by the keys typed after the trigger, before ⏎: \(report)")
        #expect(report["document"] == "hello****" && report["marked"] == "",
                "the note holds \"\(report["document"] ?? "?")\": the selected text was replaced by a result built without it: \(report)")
        let calls = (report["pickCalls"] ?? "").components(separatedBy: " | ")
        #expect(calls.contains { $0 == "insert ****@{5, 0}" || $0 == "mark ****@{5, 0}" },
                "the result wasn't given the zero-length range at the end of the selection IMK tells ({5, 0}): \(report)")
        #expect(report["returnReachedPage"] == "false", "the ⏎ that put the result in reached the page (a line break in the note): \(report)")
        #expect(report["logInsertedAtTheCaret"] == "true", "the log doesn't say \"inserted at the caret, selection not told\": \(report)")
        #expect(report["logHasTheText"] == "false", "the selected text is in the log: \(report)")
    }

    // MARK: Wanted (fail before the fix)

    /// Obsidian's tree awake (another assistive app woke it), its own element telling the selection, the system-wide
    /// element telling nothing (as on screen): the read after the key asks Obsidian's element, the panel says "On the
    /// selection", and ⏎ puts `**hello**` in place of `hello`.
    @Test func obsidiansSelectionIsReadFromItsOwnElement() throws {
        let report = try Self.run("obsidian-ax-awake")
        Self.expectReplaced(report, "Obsidian's own element tells the selection")
        #expect(report["logSelectionReadAX"] == "true", "the log doesn't say \"selection read (AX…\": \(report)")
        #expect(report["logHasTheText"] == "false", "the selected text is in the log: \(report)")
        #expect(report["appFocusReadsOnMain"] == "0", "Obsidian's element was asked on the main thread: \(report)")
    }

    /// Obsidian's tree asleep, as on screen, awake 0.2 s after it is asked for (the field told no password field): the
    /// read after the key wakes it (once, off the main thread), waits for it, and reads the selection: `**hello**`.
    @Test func obsidiansAsleepTreeIsWokenAndWaitedForToReadTheSelection() throws {
        let report = try Self.run("obsidian-ax-wakes")
        Self.expectReplaced(report, "Obsidian's tree asleep, awake 0.2 s after it is asked for")
        #expect(report["manualSets"] == "1", "Obsidian's tree wasn't woken once (\(report["manualSets"] ?? "?") times): \(report)")
        #expect(report["manualSetsOnMain"] == "0" && report["appFocusReadsOnMain"] == "0",
                "Accessibility asked or set on the main thread: \(report)")
    }

    /// The same, everything as the input method asks it (whether the field is a password field too, asked of Obsidian's
    /// element as it takes the focus): with the tree asleep at first, the selection is still read and replaced.
    @Test func obsidiansAsleepTreeAsOnScreenStillGivesTheSelection() throws {
        let report = try Self.run("obsidian-ax-wakes-real")
        Self.expectReplaced(report, "Obsidian as on screen (its tree asleep), every read the input method's own")
        #expect(Int(report["manualSets"] ?? "") ?? 0 == 1, "Obsidian's tree wasn't woken once: \(report)")
    }

    /// No selection read anywhere (IMK tells the range {0, 5} but reads nothing back; the tree never wakes; the field
    /// told no password field): `hello` stays, `****` goes in after it with the range {5, 0}; the log says so.
    @Test func withNoSelectionReadNothingSelectedIsReplaced() throws {
        let report = try Self.run("obsidian-none")
        Self.expectInsertedAtTheCaret(report)
        // Half a second at most waiting for the tree, in all (a little more for the child's own run loop).
        #expect(Double(report["settled"] ?? "") ?? 99 < 1.0, "the read after the key waited \(report["settled"] ?? "?") s: \(report)")
    }

    /// The same as on screen (whether the field is a password field asked of Obsidian's element too, which tells
    /// nothing): `hello` stays, `****` after it.
    @Test func asOnScreenWithNoSelectionReadNothingSelectedIsReplaced() throws {
        let report = try Self.run("obsidian-none-real")
        Self.expectInsertedAtTheCaret(report)
    }

    // MARK: Must stay (pass before the fix too)

    /// The runs that passed on screen: Obsidian tells the selection through IMK (its tree awake, so no password field):
    /// "On the selection", replaced by its range: `**hello**`.
    @Test func aSelectionToldThroughIMKInObsidianIsReplacedByItsRange() throws {
        let report = try Self.run("obsidian-imk")
        Self.expectReplaced(report, "Obsidian tells the selection through IMK")
        #expect(report["logSelectionReadIMK"] == "true" && report["logSelectionReplacedByRange"] == "true",
                "not read through IMK and replaced by its range: \(report)")
    }

    /// Obsidian's field telling no range at all through IMK (NSNotFound), nothing read: the result goes in as today
    /// (no range), the spec's "where it tells none, the existing path".
    @Test func whereIMKTellsNoRangeTheResultGoesInAsToday() throws {
        let report = try Self.run("obsidian-no-range")
        #expect(report["selectionRead"] == "", "premise: \(report)")
        let calls = (report["pickCalls"] ?? "").components(separatedBy: " | ")
        #expect(calls.contains("insert ****@{NotFound}"), "not the existing path (inserted with no range): \(report)")
    }

    /// TextEdit, the control on screen: the selection told through IMK, replaced by its range: `**hello**`.
    @Test func inTextEditTheSelectionIsReplacedAsBefore() throws {
        let report = try Self.run("textedit-imk")
        Self.expectReplaced(report, "TextEdit")
        #expect(report["pickCalls"]?.contains("insert **hello**@{0, 5}") == true, "not replaced by its range: \(report)")
        #expect(report["manualSets"] == "0" && report["otherSets"] == "", "Accessibility written to in TextEdit: \(report)")
    }

    /// A native app is unchanged: a field telling its range but no text (nothing read) gets the result with no range,
    /// as today, never the zero-length range at the end of it.
    @Test func inANativeAppWithNoSelectionReadTheResultGoesInAsBefore() throws {
        let report = try Self.run("textedit-unreadable")
        #expect(report["selectionRead"] == "", "premise: \(report)")
        let calls = (report["pickCalls"] ?? "").components(separatedBy: " | ")
        #expect(calls.contains("insert ****@{NotFound}") && !calls.contains { $0.hasSuffix("@{5, 0}") },
                "a native app's result didn't go in as before: \(report)")
    }

    /// An app no process runs by its id (no app element to ask), its field telling no range: the selection is read
    /// from the system-wide element, as today, and replaced: `**hello**`.
    @Test func withNoAppElementTheSystemWideElementStillTellsTheSelection() throws {
        let report = try Self.run("native-ax-sys")
        Self.expectReplaced(report, "the system-wide element tells the selection")
        #expect(report["logSelectionReadAX"] == "true", "\(report)")
    }
}
