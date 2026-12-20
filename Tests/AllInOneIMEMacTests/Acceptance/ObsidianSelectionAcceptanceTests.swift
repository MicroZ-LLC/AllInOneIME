import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized)
struct ObsidianSelectionAcceptanceTests {
    static func run(_ way: String) throws -> ObsidianChild.Report { try ObsidianChild.run("sel:" + way) }

    static func expectReplaced(_ report: ObsidianChild.Report, _ comment: String) {
        #expect(report["selectionRead"] == "hello", "\(comment): no selection read (\(report["selectionRead"] ?? "?")): \(report)")
        #expect(report["header"]?.hasPrefix("On the selection") == true, "the panel doesn't say \"On the selection\": \(report)")
        #expect(report["document"] == "**hello**" && report["marked"] == "",
                "the note holds \"\(report["document"] ?? "?")\", not **hello**: \(report)")
        #expect(report["returnReachedPage"] == "false", "the ⏎ that put the result in reached the page: \(report)")
    }

    static func expectInsertedAtTheCaret(_ report: ObsidianChild.Report) {
        #expect(report["selectionRead"] == "", "premise (no selection read): \(report)")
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

    @Test func obsidiansSelectionIsReadFromItsOwnElement() throws {
        let report = try Self.run("obsidian-ax-awake")
        Self.expectReplaced(report, "Obsidian's own element tells the selection")
        #expect(report["logSelectionReadAX"] == "true", "the log doesn't say \"selection read (AX…\": \(report)")
        #expect(report["logHasTheText"] == "false", "the selected text is in the log: \(report)")
        #expect(report["appFocusReadsOnMain"] == "0", "Obsidian's element was asked on the main thread: \(report)")
    }

    @Test func obsidiansAsleepTreeIsWokenAndWaitedForToReadTheSelection() throws {
        let report = try Self.run("obsidian-ax-wakes")
        Self.expectReplaced(report, "Obsidian's tree asleep, awake 0.2 s after it is asked for")
        #expect(report["manualSets"] == "1", "Obsidian's tree wasn't woken once (\(report["manualSets"] ?? "?") times): \(report)")
        #expect(report["manualSetsOnMain"] == "0" && report["appFocusReadsOnMain"] == "0",
                "Accessibility asked or set on the main thread: \(report)")
    }

    @Test func obsidiansAsleepTreeAsOnScreenStillGivesTheSelection() throws {
        let report = try Self.run("obsidian-ax-wakes-real")
        Self.expectReplaced(report, "Obsidian as on screen (its tree asleep), every read the input method's own")
        #expect(Int(report["manualSets"] ?? "") ?? 0 == 1, "Obsidian's tree wasn't woken once: \(report)")
    }

    @Test func withNoSelectionReadNothingSelectedIsReplaced() throws {
        let report = try Self.run("obsidian-none")
        Self.expectInsertedAtTheCaret(report)
        #expect(Double(report["settled"] ?? "") ?? 99 < 1.0, "the read after the key waited \(report["settled"] ?? "?") s: \(report)")
    }

    @Test func asOnScreenWithNoSelectionReadNothingSelectedIsReplaced() throws {
        let report = try Self.run("obsidian-none-real")
        Self.expectInsertedAtTheCaret(report)
    }

    @Test func aSelectionToldThroughIMKInObsidianIsReplacedByItsRange() throws {
        let report = try Self.run("obsidian-imk")
        Self.expectReplaced(report, "Obsidian tells the selection through IMK")
        #expect(report["logSelectionReadIMK"] == "true" && report["logSelectionReplacedByRange"] == "true",
                "not read through IMK and replaced by its range: \(report)")
    }

    @Test func whereIMKTellsNoRangeTheResultGoesInAsToday() throws {
        let report = try Self.run("obsidian-no-range")
        #expect(report["selectionRead"] == "", "premise: \(report)")
        let calls = (report["pickCalls"] ?? "").components(separatedBy: " | ")
        #expect(calls.contains("insert ****@{NotFound}"), "not the existing path (inserted with no range): \(report)")
    }

    @Test func inTextEditTheSelectionIsReplacedAsBefore() throws {
        let report = try Self.run("textedit-imk")
        Self.expectReplaced(report, "TextEdit")
        #expect(report["pickCalls"]?.contains("insert **hello**@{0, 5}") == true, "not replaced by its range: \(report)")
        #expect(report["manualSets"] == "0" && report["otherSets"] == "", "Accessibility written to in TextEdit: \(report)")
    }

    @Test func inANativeAppWithNoSelectionReadTheResultGoesInAsBefore() throws {
        let report = try Self.run("textedit-unreadable")
        #expect(report["selectionRead"] == "", "premise: \(report)")
        let calls = (report["pickCalls"] ?? "").components(separatedBy: " | ")
        #expect(calls.contains("insert ****@{NotFound}") && !calls.contains { $0.hasSuffix("@{5, 0}") },
                "a native app's result didn't go in as before: \(report)")
    }

    @Test func withNoAppElementTheSystemWideElementStillTellsTheSelection() throws {
        let report = try Self.run("native-ax-sys")
        Self.expectReplaced(report, "the system-wide element tells the selection")
        #expect(report["logSelectionReadAX"] == "true", "\(report)")
    }
}
