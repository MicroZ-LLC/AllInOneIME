import Testing

@Suite(.serialized)
struct LarkFrontContextReadAcceptanceTests {
    typealias Report = LarkRun.Report

    static let larkKind = "browser=false chromium=true electron=false webViewHost=false"

    static let once: Result<Report, Error> = Result { try LarkRun.run(LarkConversation.window()) }

    static func read() throws -> Report {
        let report = try once.get()
        #expect(report["kind"] == larkKind, "premise: Lark's bundle isn't told as a Chromium app alone: \(report["kind"] ?? "?")")
        #expect(report["front"]?.hasPrefix("not done") == false, "premise: the read didn't end: \(report)")
        return report
    }

    @Test func theFrontContextReadWakesLarkWithEnhancedUserInterfaceAndNeverTheElectronWake() throws {
        let report = try Self.read()
        let sets = (report["enhancedSets"] ?? "").split(separator: ",")
        #expect(sets.first == "true", "the read didn't set AXEnhancedUserInterface on Lark: \(report)")
        #expect(report["manualSets"] == "0", "the read set AXManualAccessibility on Lark: \(report)")
    }

    @Test func theFrontContextReadTakesEveryMessageOfTheListInTheMessageBoxsColumnAndNothingElse() throws {
        let report = try Self.read()
        LarkRun.expectRead(report, LarkConversation.transcript, "the real shape")
        let text = report["frontText"] ?? ""
        let positions = LarkConversation.transcript.compactMap { text.range(of: $0)?.lowerBound }
        #expect(positions == positions.sorted(), "the messages are not in screen order: \(text)")
    }

    @Test func theFrontContextReadLetsAXEnhancedUserInterfaceGoAgain() throws {
        let report = try Self.read()
        let sets = (report["enhancedSets"] ?? "").split(separator: ",")
        #expect(sets.first == "true", "premise: the read didn't set AXEnhancedUserInterface on Lark: \(report)")
        #expect(sets.last == "false", "the read left AXEnhancedUserInterface on Lark: \(report)")
    }

    @Test func theFrontContextReadSettlesAndChecksTwiceButDoesNotWaitOutTheWholeWakeBudget() throws {
        let report = try Self.read()
        let seconds = LarkRun.seconds(report)
        #expect(report["front"] == "read", "premise: the read gave \(report["front"] ?? "?"), not a context: \(report)")
        #expect(seconds < 4, "the read took \(seconds) s: the composer holds the focus 0.3 s after the wake, and the read waited for more")
        let newest = LarkTree().index(of: LarkConversation.messages[3]) ?? 0
        let reads = LarkRun.reads(report, of: newest, "AXValue")
        #expect(reads >= 2, "the newest message's value was read \(reads) times: the read was not made twice")
    }

    @Test func premiseTheStandInsTellTheFocusedComposerAndItsAncestors() throws {
        let report = try Self.read()
        #expect(report["stubFocusedRole"] == "AXTextArea", "premise: the stand-in's focused element is \(report["stubFocusedRole"] ?? "?")")
        #expect(report["stubFocusedHoldsFocus"] == "told(true)", "premise: the composer's AXFocused is \(report["stubFocusedHoldsFocus"] ?? "?")")
        let expected = Array(repeating: "AXGroup", count: 5) + ["AXWebArea", "AXScrollArea"]
        #expect(report["stubAncestors"]?.hasPrefix(expected.joined(separator: ",")) == true,
                "premise: the stand-in's ancestors are \(report["stubAncestors"] ?? "?")")
    }
}
