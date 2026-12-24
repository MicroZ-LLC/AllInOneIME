import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized)
struct ShellCoreRound079BeforeRunReadTests {
    typealias Child = ShellCoreRound079Child
    typealias Report = ShellCoreRound079Child.Report

    static func premise(_ report: Report, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(report["kind"] == "browser=false chromium=false electron=false webViewHost=false",
                "premise: the app is told as a special kind: \(report["kind"] ?? "?")", sourceLocation: sourceLocation)
        #expect((report.int("passwordAsked") ?? -1) >= 0 && (report.int("subroleReadsAtFocus") ?? 0) >= 1,
                "premise: the field's password check wasn't asked of Accessibility as it took the focus: \(report)",
                sourceLocation: sourceLocation)
    }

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

    @Test func noCharactersAreReadWhileSecureInputIsOn() throws {
        let report = try Child.run("before:direct")
        Self.premise(report)
        #expect(report["secure.textReads"] == "0" && report["secure.imkTextReads"] == "0",
                "the field's text was read while secure input was on: \(report)")
        #expect((report.int("plain.textReads") ?? 0) >= 1,
                "premise: the request, secure input off, isn't read either (nothing would show the secure field's refusal): \(report)")
    }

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
