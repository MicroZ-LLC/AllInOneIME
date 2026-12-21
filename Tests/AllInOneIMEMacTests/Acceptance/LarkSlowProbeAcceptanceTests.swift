import Foundation
import Testing

@Suite(.serialized)
struct LarkSlowProbeAcceptanceTests {
    typealias Single = LarkSecondReadAcceptanceTests.Single

    @Test func aBrandedProbeStillPendingWhenTheReadStartsNeverLetsTheLegacyWalkReadTheRestOfThePage() throws {
        let page = Single(LarkParts())
        let control = try LarkRun.run(kind: "lark", page.nodes, script: [page.focusing])
        LarkRun.expectRead(control, LarkConversation.transcript, "control: the probe is not held")
        let report = try LarkRun.run(kind: "lark-held", page.nodes, script: [page.focusing])
        #expect(report["probeHeld"] == "true", "premise: the probe was not pending when the read started: \(report)")
        LarkRun.expectNone(report, of: LarkConversation.outside, "the probe finished one and a half seconds into the read")
        #expect(report["front"] != "read" || (report["frontText"] ?? "").contains(LarkConversation.messages[3]),
                "the read gave \(report["frontText"] ?? "")")
    }
}
