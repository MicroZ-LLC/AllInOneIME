import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized)
struct Review076RevFix1bReturnAcceptanceTests {
    static let chromium = ["plain", "typeout"].flatMap { typeOut in
        ["noax", "ax"].map { "fix1b:chromium:\(typeOut):\($0):hello" }
    }
    static let weChat = ["plain", "typeout"].flatMap { typeOut in
        ["noax", "ax"].map { "fix1b:wechat:\(typeOut):\($0):sure" }
    }

    static func check(_ way: String) throws {
        let report = try Review076RevAChild.run(way)
        let selection = way.hasSuffix(":sure") ? "Lunch tomorrow?" : Review076RevAAcceptanceTests.selected
        #expect(report["selectionRead"] == selection, "the command wasn't written on the selection: \(report)")
        Review076RevAAcceptanceTests.expectNoReturnReachedTheApp(report, app: way.components(separatedBy: ":")[1])
    }

    @Test(arguments: Self.chromium)
    func aSelectionResultReturnNeverReachesAChromiumPage(_ way: String) throws { try Self.check(way) }

    @Test(arguments: Self.weChat)
    func anAfterSelectionReplyReturnNeverReachesWeChat(_ way: String) throws { try Self.check(way) }

    @Test(arguments: Self.chromium + Self.weChat)
    func theResultIsInTheFieldInTheEnd(_ way: String) throws {
        let report = try Review076RevAChild.run(way)
        let document = report["document"] ?? ""
        let ok = way.hasSuffix(":sure")
            ? document.hasPrefix("Lunch tomorrow?") && document.hasSuffix("\nSure!") && report["marked"] == ""
            : document == "Hello, world." && report["marked"] == ""
        #expect(ok, "\(report)")
    }
}
