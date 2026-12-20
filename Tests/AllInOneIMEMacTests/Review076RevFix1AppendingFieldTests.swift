import Foundation
import Testing

@Suite(.serialized)
struct Review076RevFix1AppendingFieldTests {
    @Test func aFieldThatAppendsKeepsItsOwnTextAndIsLearned() throws {
        let report = try Review076RevAChild.run("fix1b:appends-electron:plain:noax:hello")
        let original = Review076RevAAcceptanceTests.selected
        #expect(report["selectionRead"] == original, "the command wasn't written on the selection: \(report)")
        let document = report["document"] ?? ""
        #expect(document.hasPrefix(original), "the field's own text was changed: \(report)")
        #expect(document == original + "Hello, world." && report["marked"] == "",
                "not the selected text kept and the result after it: \(report)")
        #expect(report["selectionOff"] == "true", "the app didn't take the result in the selection's place, but wasn't learned: \(report)")
        Review076RevAAcceptanceTests.expectNoReturnReachedTheApp(report, app: "appends-electron")
    }
}
