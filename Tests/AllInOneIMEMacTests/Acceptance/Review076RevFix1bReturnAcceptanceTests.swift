import AllInOneIMETestSupport
import Foundation
import Testing

// 0.7.6 revFix1, hole 1: a ⏎ the candidate panel takes for a command's result reaches a Chromium app's page (Slack's,
// WeChat's) as itself unless, during the key, something is marked or text of two UTF-16 units or more goes in with no
// replacement range (InputController.markRow's doc comment, ElectronSelfTest's recordings). An `insertText` with a real
// range, or a single character, goes in "as it comes" and the page gets the ⏎ (Slack sends, WeChat sends). So a result in
// place of a selection, or after it (range {15, 0}), inserted with its range alone during the ⏎ is a leak. A ⏎ taken at the
// key tap (Accessibility on) never reaches any app. The child is Review076RevAAcceptanceTests', with `~hello`
// ("Hello, world." in place of "hello wrold") and `~sure` ("{selection}\nSure!") added, and its ⏎ report's "inserted"
// now means an insert with no range (Review076RevAHarness.press).

@Suite(.serialized)
struct Review076RevFix1bReturnAcceptanceTests {
    /// Slack's page: the selection replaced by a command's result, Type Out off and on, Accessibility off and on.
    static let chromium = ["plain", "typeout"].flatMap { typeOut in
        ["noax", "ax"].map { "fix1b:chromium:\(typeOut):\($0):hello" }
    }
    /// WeChat's @reply: the selection kept, the rest after it.
    static let weChat = ["plain", "typeout"].flatMap { typeOut in
        ["noax", "ax"].map { "fix1b:wechat:\(typeOut):\($0):sure" }
    }

    static func check(_ way: String) throws {
        let report = try Review076RevAChild.run(way)
        let selection = way.hasSuffix(":sure") ? "Lunch tomorrow?" : Review076RevAAcceptanceTests.selected
        #expect(report["selectionRead"] == selection, "the command wasn't written on the selection: \(report)")
        Review076RevAAcceptanceTests.expectNoReturnReachedTheApp(report, app: way.components(separatedBy: ":")[1])
    }

    /// With Accessibility off (Return handed over) a Chromium page must not get the ⏎ on a result in the selection's
    /// place: marked text, or a no-range insert of two units or more, during it. With it on, the key tap takes it.
    @Test(arguments: Self.chromium)
    func aSelectionResultReturnNeverReachesAChromiumPage(_ way: String) throws { try Self.check(way) }

    /// WeChat's @reply picked with ⏎: "\nSure!" goes in after the selection ({15, 0}); WeChat sends on an unmarked ⏎.
    @Test(arguments: Self.weChat)
    func anAfterSelectionReplyReturnNeverReachesWeChat(_ way: String) throws { try Self.check(way) }

    /// Guards that hold now: the result itself is in the field in the end, wherever the ⏎ was answered.
    @Test(arguments: Self.chromium + Self.weChat)
    func theResultIsInTheFieldInTheEnd(_ way: String) throws {
        let report = try Review076RevAChild.run(way)
        let document = report["document"] ?? ""
        // WeChat without Accessibility types a result out after the selected text, whole (as RevA's matrix has it).
        let ok = way.hasSuffix(":sure")
            ? document.hasPrefix("Lunch tomorrow?") && document.hasSuffix("\nSure!") && report["marked"] == ""
            : document == "Hello, world." && report["marked"] == ""
        #expect(ok, "\(report)")
    }
}
