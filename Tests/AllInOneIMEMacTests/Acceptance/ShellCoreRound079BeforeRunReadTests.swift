import AllInOneIMETestSupport
import Foundation
import Testing

// Acceptance tests for the Mac shell's answer to the core's late read of what is before a run (0.7.9, the shell's round
// on the core's #19, round 2), written from the spec by a separate agent (AGENTS.md rules 11 and 20): the implementer
// never edits this file, nor ShellCoreRound079Child.swift and ShellCoreRound079ChildHarness.swift; if a test looks
// wrong, say so in the PR.
//
// The spec (the core's report on #19 round 2, and the lead's brief for this lane):
//   After the first key of a run of characters typed straight in, where nothing told what is before the run, the session
//   asks `SessionOutput.readBeforeRun(id:focus:)` (only in a field told no password field, never during secure input,
//   in a terminal or a password manager; at most once a run). The shell answers `SessionEvent.beforeRun(text, id:,
//   focus:)` with the same id and focus: up to two characters right before the caret (fewer only at the field's start;
//   the last of them the run's own first character, in the field by then), nil where it can't read them (something
//   selected, nothing told, no answer in time). Read with Accessibility off the main thread, as the password-field read
//   (`readPasswordField`) is answered today, after the key: no key waits for it. Never in a secure field. An answer counts
//   only before the field's next key (the session drops a later one, or one for another field or read).
//   (1) The request is answered for the right field: the same id and focus as asked, and the characters before the
//       caret, at most two. (2) Not answered with text for a secure field (nil, or no read). (3) No read on the main
//       thread.
//
// What shows the answer arrived: the keys, as the core's own acceptance tests have it ("100" there, "0 ⌫" then the magic
// key: "100@" where what is before the run is known, the list opening as in 0.7.9 where it isn't). After "0", ⌫ takes it
// out again; the field then tells "0" before the caret, a character ⌫ took out, which the session doesn't believe
// (Microsoft Teams's web view tells its caret where it was before the ⌫): what was before the run decides. Answered in
// time with two characters ("00"), it is "0": the magic key types itself ("100~"). Unanswered, answered for another id or
// focus, or with one character only ("0": the run's first at the field's start), the list opens. Each step is the
// session's (the pinned core's), not the shell's; the shell's part is that the answer comes, with the asking id and focus
// and the two characters, before the next key.
//
// Decisions where the spec leaves room (nobody could be asked):
//   - "The right field" is the one the request was asked for: its id and focus, and the field of the app being typed in,
//     as the password check reads it. The stand-ins tell the same element as the app's focused one and the system-wide
//     one, so either way of finding it (`FocusedField.element(in:)`, `systemWideElement(of:)`) reads the right field.
//   - "At most two" is checked where it can be seen: a read of a range (`AXStringForRange`, `AXAttributedStringForRange`)
//     asks two characters at most. A read of the field's whole value (`AXValue`) isn't refused here, though reading two
//     characters is what the spec asks for; what goes to the session can't be seen from outside but through the keys.
//   - "A secure field" is both: secure input on (the session wouldn't ask then, so the request is made directly, as it
//     would come had secure input started between the key and its read), and a focused element that Accessibility tells
//     is a password field (`AXSecureTextField`) while the session was told none as the field took the focus (a page's
//     password field, the focus moved inside the page). Neither has its text read (no `AXValue`, `AXSelectedText`, range
//     read, nor IMK text read after the key); the session gets no characters (the list opens, as in 0.7.9). Where the
//     password state can't be told, refusing as well is recommended (as `FrontContextReader.isNoPassword` does) but not
//     tested here.
//   - "No read on the main thread": no Accessibility call on the main thread from the run's first key until its read is
//     answered, and no IMK text read (`attributedSubstring`, `string(from:)`) after the key either: the late read isn't
//     done through the text input protocol on the main thread (as autocomplete's after a pause is). "Nothing waits on
//     the key's path": the field's first text read takes 2.5 s in the stand-ins, and the key is answered well before.
//   - Tests (2) and (3) would pass today on their own (nothing is read at all yet): each also asserts its premise, that
//     the same request in a field that may be read is read; that premise is what fails today.
//
// Reproductions (rule 20): on 0.7.9/shell-core-round at 30d1878a (the request is left unanswered, `case .readBeforeRun:
// break`), every test but the rig's control fails by assertion, for that reason: no Accessibility call at all follows
// the run's first key ("textReads" 0), so (1)'s magic key after "0 ⌫" opens the list; (2) and (3) fail on their premise
// (a read follows the key), their own assertions holding today. A prototype answer (Accessibility off the main thread
// once the key is done: the focused element of the app, refused unless told no password field, its selected range, the
// string for the two characters before it; not part of this change) passes every test here.
//
// Seams: none new. The child runs the input method's controller as shipped (ShellCoreRound079Child.swift's header), with
// Accessibility answered by C stand-ins: whichever Accessibility calls the implementation makes to read the two
// characters are answered from the field's text as these support them: the focused element of the app
// (`AXFocusedUIElement`, of the application element and the system-wide one), its role and subrole, `AXValue`,
// `AXSelectedTextRange`, `AXNumberOfCharacters`, `AXStringForRange` and `AXAttributedStringForRange` (a CFRange
// parameter). Several attributes at once (`AXUIElementCopyMultipleAttributeValues`) aren't answered.
@Suite(.serialized)
struct ShellCoreRound079BeforeRunReadTests {
    typealias Child = ShellCoreRound079Child
    typealias Report = ShellCoreRound079Child.Report

    /// The app typed in is of no special kind (its bundle the Dock's own), told no password field as its field took the
    /// focus: the run's premise.
    static func premise(_ report: Report, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(report["kind"] == "browser=false chromium=false electron=false webViewHost=false",
                "premise: the app is told as a special kind: \(report["kind"] ?? "?")", sourceLocation: sourceLocation)
        #expect((report.int("passwordAsked") ?? -1) >= 0 && (report.int("subroleReadsAtFocus") ?? 0) >= 1,
                "premise: the field's password check wasn't asked of Accessibility as it took the focus: \(report)",
                sourceLocation: sourceLocation)
    }

    // MARK: - The rig (passes today)

    /// The magic key ("~" here) goes by what the field tells before the caret, as in 0.7.9: after "100" it types itself;
    /// in an empty field it opens the list. So "the list opens" below says what is before the run wasn't known.
    @Test func theRigsMagicKeyGoesByWhatTheFieldTells() throws {
        let control = try Child.run("before:control")
        Self.premise(control)
        #expect(control["composing"] == "false" && control["text"] == "100~",
                "\"100\" there, the magic key: it didn't type itself: \(control)")
        let start = try Child.run("before:start")
        Self.premise(start)
        #expect(start["composing"] == "true" && start["text"] == "",
                "an empty field, the magic key: the list didn't open: \(start)")
    }

    // MARK: - (1) Answered for the right field, with the two characters before the caret

    /// "100" there, "0" typed (the app types it: the run's first key, nothing told before it), its read answered before
    /// the next key; ⌫ (the app takes it out), the magic key: it types itself, as the core gives it with the answer in
    /// time ("100~"). So the answer came, with the id and focus asked and the two characters before the caret ("00").
    @Test func theReadIsAnsweredWithTheTwoCharactersBeforeTheCaretForTheFieldThatAsked() throws {
        let report = try Child.run("before:answered")
        Self.premise(report)
        #expect(report["zeroHandled"] == "false" && report["backHandled"] == "false",
                "premise: \"0\" or ⌫ wasn't left to the app (no run typed straight in): \(report)")
        #expect((report.int("textReads") ?? 0) >= 1,
                "the characters before the run were never read: no Accessibility read of the field's text followed the run's first key: \(report)")
        let ranges = (report["ranges"] ?? "").split(separator: " ").map { $0.split(separator: ",").compactMap { Int($0) } }
        #expect(ranges.allSatisfy { $0.count == 2 && $0[1] <= 2 },
                "more than the two characters before the caret were asked for (location,length): \(report["ranges"] ?? "")")
        #expect(report["composing"] == "false" && report["text"] == "100~",
                "\"100\", 0 ⌫, the magic key: the list opened (or the key did something else), so the session never took what is before the run: no answer in time, one with another id or focus, or not the two characters before the caret: \(report)")
    }

    // MARK: - (2) Never in a secure field

    /// Secure input on as the request is done: nothing of the field is read (no Accessibility read of its text, no IMK
    /// read). The same request with secure input off is read (the premise, which fails today).
    @Test func noCharactersAreReadWhileSecureInputIsOn() throws {
        let report = try Child.run("before:direct")
        Self.premise(report)
        #expect(report["secure.textReads"] == "0" && report["secure.imkTextReads"] == "0",
                "the field's text was read while secure input was on: \(report)")
        #expect((report.int("plain.textReads") ?? 0) >= 1,
                "premise: the request, secure input off, isn't read either (nothing would show the secure field's refusal): \(report)")
    }

    /// The focused element told a password field by Accessibility (`AXSecureTextField`) when the run's first key is
    /// answered, though the session was told none as the field took the focus: its text isn't read, and the session gets
    /// no characters (after ⌫, the magic key opens the list, as in 0.7.9). The premise, that the same key in a field that
    /// is none is read, fails today.
    @Test func noCharactersAreReadOfAPasswordField() throws {
        let report = try Child.run("before:password")
        Self.premise(report)
        #expect(report["zeroHandled"] == "false", "premise: \"0\" wasn't left to the app: \(report)")
        #expect(report["textReads"] == "0" && report["imkTextReads"] == "0",
                "the text of a password field was read after the run's first key: \(report)")
        #expect(report["composing"] == "true",
                "the session was told the characters before the run in a password field (the magic key didn't open the list): \(report)")
        let plain = try Child.run("before:answered")
        #expect((plain.int("textReads") ?? 0) >= 1,
                "premise: in a field that is no password field the run's first key isn't followed by a read either: \(plain)")
    }

    // MARK: - (3) Off the main thread, and no key waits for it

    /// The field's first text read takes 2.5 s (an app slow to answer): the run's first key is answered well before it
    /// (under 2 s); no Accessibility call is made on the main thread from that key until the read is done, and nothing of
    /// the field's text is read through IMK from that key on. The premise, that a read follows, fails today.
    @Test func theReadIsOffTheMainThreadAndNoKeyWaitsForIt() throws {
        let report = try Child.run("before:slow")
        Self.premise(report)
        #expect(report["zeroHandled"] == "false", "premise: \"0\" wasn't left to the app: \(report)")
        #expect((report.int("textReads") ?? 0) >= 1,
                "premise: no Accessibility read of the field's text followed the run's first key: \(report)")
        #expect(report["textReadsOnMain"] == "0" && report["axCallsOnMain"] == "",
                "Accessibility was asked on the main thread for the characters before the run: \(report["axCallsOnMain"] ?? "")")
        #expect(report["imkTextReads"] == "0", "the field's text was read through IMK from the run's first key on: \(report)")
        let seconds = Double(report["keySeconds"] ?? "") ?? .infinity
        #expect(seconds < 2.0, "the run's first key waited for the read of what is before the run (\(seconds) s): \(report)")
    }
}
