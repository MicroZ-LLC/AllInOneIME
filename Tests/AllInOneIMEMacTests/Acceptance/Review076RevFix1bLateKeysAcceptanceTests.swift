import AllInOneIMETestSupport
import Foundation
import Testing

// 0.7.6 revFix1, hole 2: in WeChat with Accessibility, a result in place of a long selection waits for the field to
// select the text again (up to 5 s) after the input method posted a Shift+← per character. WeChat hands those keys back
// to `handle(_:client:)` possibly later than `PostedKeys.window` (2 s), when they aren't known as the input method's
// own: a Shift+← (shift only, Left arrow) then must not give up the waiting result (`cancelPendingReplace`); only a real
// user key, a click, Esc or the focus moving may. The keys are delivered as handed over (no marker) while the result
// waits, through the child of Review076RevAAcceptanceTests (`late`, Review076RevFix1bHarness): the field follows the
// posted keys late (from 300 ms on, a key every 5 ms), so 300 characters are selected again about 1.8 s in.
//
// The keys here are delivered at 100 ms intervals, not 2 s late: the controller can't tell a Shift+← handed over late
// from one handed over at once without the marker (the child posts none: `CGEventPost` is stubbed and nothing is
// recorded in `PostedKeys`), so a delivery inside the waiting is the same input as one after the window.

@Suite(.serialized)
struct Review076RevFix1bLateKeysAcceptanceTests {
    static let shiftLeft = ["11", "300"].flatMap { count in ["plain", "typeout"].map { "late:shiftleft:\(count):\($0)" } }

    /// Shift+← handed over while the result waits: the waiting result still goes in place of the selection.
    @Test(arguments: Self.shiftLeft)
    func lateShiftLeftKeysDoNotCancelTheWaitingResult(_ way: String) throws {
        let report = try Review076RevAChild.run(way)
        #expect(report["beforeKeys"]?.hasSuffix("waiting true") == true, "no result was waiting: \(report)")
        let text = String(String(repeating: "hello wrold ", count: 30).prefix(Int(report["textLength"] ?? "") ?? 0))
        #expect(report["document"] == "**\(text)**" && report["marked"] == "",
                "a late Shift+← gave up the waiting result (the text was kept, the result never went in): \(report)")
    }

    /// Guard that holds now: with no key at all the waiting result goes in (the child's field follows the keys).
    @Test(arguments: ["late:none:11:plain", "late:none:300:plain"])
    func withNoKeyTheWaitingResultGoesIn(_ way: String) throws {
        let report = try Review076RevAChild.run(way)
        let text = String(String(repeating: "hello wrold ", count: 30).prefix(Int(report["textLength"] ?? "") ?? 0))
        #expect(report["document"] == "**\(text)**" && report["marked"] == "", "\(report)")
    }

    /// Guard: a plain letter during the wait still gives the result up; the letter is typed after the text.
    @Test(arguments: ["late:letter:11:plain", "late:letter:300:plain"])
    func aLetterDuringTheWaitStillGivesTheResultUp(_ way: String) throws {
        let report = try Review076RevAChild.run(way)
        let length = Int(report["textLength"] ?? "") ?? 0
        let text = String(String(repeating: "hello wrold ", count: 30).prefix(length))
        #expect(report["beforeKeys"]?.hasSuffix("waiting true") == true, "no result was waiting: \(report)")
        #expect(report["document"] == text + "a" && report["typingOut"] == "false",
                "the result went in after a letter: \(report)")
    }
}
