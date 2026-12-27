import Foundation
import Testing

@Suite(.serialized)
struct LateEdgeAcceptanceTests {
    private func expectTyped(_ text: String, _ key: String, in report: [String: String], sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(report[key] == text, "\(key): \(report)", sourceLocation: sourceLocation)
        #expect(report["\(key).tries"] == "2", "\(key): the main thread was never late in the way meant: \(report)", sourceLocation: sourceLocation)
    }

    @Test func aSpaceIsTypedOnceWithTheMagicKeyOnOptionSpaceWhichIsStillKept() throws {
        let report = try ControllerOffMainChild.run("tap-late-chord")
        try #require(report["chord"] == "true", "the premise (the key tap knows ⌥Space as the magic key): \(report)")
        let slowly = try #require(report["slowly"], "\(report)")
        try #require(slowly != report["without"], "the premise (a lost Space shows): \(report)")
        for app in ["quick", "slow"] {
            expectTyped(slowly, "space.\(app)", in: report)
            #expect(report["space.\(app).passed"] == "2", "the tap kept a plain Space from the app: \(report)")
        }
        #expect(report["optionSpace"] == "kept", "⌥Space without an answer: \(report)")
    }

    @Test func bothOfTwoSameLettersComeInTheirPlacesWhenTheFirstIsRefusedLate() throws {
        for (state, text) in [("marked", "wllo|"), ("suggestion", "Say hello")] {
            let report = try ControllerOffMainChild.run("tap-late-doubled-\(state)")
            try #require(report["slowly"] == text, "the premise (\(state), typed slowly): \(report)")
            for app in ["quick", "slow"] {
                expectTyped(text, "held.\(app)", in: report)
                for wait in [0, 5, 30] { expectTyped(text, "free.\(app).\(wait)", in: report) }
            }
        }
    }

    @Test func aFunctionKeyRefusedLateThroughASuggestionPutsNothingIn() throws {
        let report = try ControllerOffMainChild.run("tap-late-function-key")
        for key in ["f5", "f5WithoutFn"] { expectTyped("Say hel", key, in: report) }
    }

    @Test func aLetterRefusedLateIsNotPutInOverWhatCommandASelectedSince() throws {
        let report = try ControllerOffMainChild.run("tap-late-select-all")
        expectTyped("Say hel", "selected", in: report)
        expectTyped("Say hell", "alone", in: report)
    }
}
