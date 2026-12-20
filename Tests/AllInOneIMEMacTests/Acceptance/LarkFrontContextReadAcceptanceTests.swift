import Testing

@Suite(.serialized)
struct LarkFrontContextReadAcceptanceTests {
    typealias Report = WebViewApps079SelectionChild.Report

    static let larkKind = "browser=false chromium=true electron=false webViewHost=false"

    static let once: Result<Report, Error> = Result {
        try WebViewApps079SelectionChild.run("front:lark:" + LarkConversation.encoded(LarkConversation.window()))
    }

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

    @Test func theFrontContextReadTakesTheMessagesOfTheFocusedWebAreaAndNothingElse() throws {
        let report = try Self.read()
        #expect(report["front"] == "read", "the read of the open chat gave \(report["front"] ?? "?"), not a context: \(report)")
        let text = report["frontText"] ?? ""
        for message in LarkConversation.messages { #expect(text.contains(message), "the context lacks the message \(message): \(text)") }
        for outside in LarkConversation.sidebarTexts + [LarkConversation.otherWebAreaText, LarkConversation.secret] {
            #expect(!text.contains(outside), "the context holds text that is not the chat's: \(outside)")
        }
    }

    @Test func theFrontContextReadLetsAXEnhancedUserInterfaceGoAgain() throws {
        let report = try Self.read()
        let sets = (report["enhancedSets"] ?? "").split(separator: ",")
        #expect(sets.first == "true", "premise: the read didn't set AXEnhancedUserInterface on Lark: \(report)")
        #expect(sets.last == "false", "the read left AXEnhancedUserInterface on Lark: \(report)")
    }

    @Test func theFrontContextReadDoesNotWaitOutTheWholeWakeBudget() throws {
        let report = try Self.read()
        let seconds = Double(report["frontSeconds"] ?? "") ?? .infinity
        #expect(report["front"] == "read", "premise: the read gave \(report["front"] ?? "?"), not a context: \(report)")
        #expect(seconds < 4, "the read took \(seconds) s: Lark's tree is built about 2.2 s after the wake, and the read waited for more")
    }

    @Test func premiseTheStandInsTellTheFocusedWebAreaAndItsAncestors() throws {
        let report = try Self.read()
        let expected = ["AXScrollArea"] + Array(repeating: "AXGroup", count: 8) + ["AXWindow", "AXApplication"]
        #expect(report["stubFocusedRole"] == "AXWebArea", "premise: the stand-in tells no focused web area: \(report)")
        #expect(report["stubWebAreaChildren"] == "3", "premise: the stand-in's web area holds \(report["stubWebAreaChildren"] ?? "?") children")
        #expect(report["stubAncestors"]?.hasPrefix(expected.dropLast().joined(separator: ",")) == true,
                "premise: the stand-in's ancestors are \(report["stubAncestors"] ?? "?")")
    }
}
