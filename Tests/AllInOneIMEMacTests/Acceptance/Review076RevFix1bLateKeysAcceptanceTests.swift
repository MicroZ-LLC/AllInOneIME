import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized)
struct Review076RevFix1bLateKeysAcceptanceTests {
    static let shiftLeft = ["11", "300"].flatMap { count in ["plain", "typeout"].map { "late:shiftleft:\(count):\($0)" } }

    @Test(arguments: Self.shiftLeft)
    func lateShiftLeftKeysDoNotCancelTheWaitingResult(_ way: String) throws {
        let report = try Review076RevAChild.run(way)
        #expect(report["beforeKeys"]?.hasSuffix("waiting true") == true, "no result was waiting: \(report)")
        let text = String(String(repeating: "hello wrold ", count: 30).prefix(Int(report["textLength"] ?? "") ?? 0))
        #expect(report["document"] == "**\(text)**" && report["marked"] == "",
                "a late Shift+← gave up the waiting result (the text was kept, the result never went in): \(report)")
    }

    @Test(arguments: ["late:none:11:plain", "late:none:300:plain"])
    func withNoKeyTheWaitingResultGoesIn(_ way: String) throws {
        let report = try Review076RevAChild.run(way)
        let text = String(String(repeating: "hello wrold ", count: 30).prefix(Int(report["textLength"] ?? "") ?? 0))
        #expect(report["document"] == "**\(text)**" && report["marked"] == "", "\(report)")
    }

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
