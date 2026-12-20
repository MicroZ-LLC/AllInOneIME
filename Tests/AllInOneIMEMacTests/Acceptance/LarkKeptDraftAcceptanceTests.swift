import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized)
struct LarkKeptDraftAcceptanceTests {
    static func run(_ way: String) throws -> ObsidianChild.Report { try ObsidianChild.run("lark-kept:" + way) }

    @Test func aChromiumAppThatTellsNoElementGetsItsKeptDraftBack() throws {
        let report = try Self.run("back")
        #expect(report["keptOnLeave"] == "true" && report["panelOnLeave"] == "false", "premise: \(report)")
        #expect(report["keptAfterSettle"] == "true", "premise, the draft stayed kept while another app's controller was active: \(report)")
        #expect(report["restored"] == "true" && report["kept"] == "false" && report["composing"] == "true" && report["panel"] == "true",
                "the draft and the panel did not show again in a Chromium app that told no element: \(report)")
        #expect(report["input"] == report["inputBefore"] && report["input"]?.isEmpty == false, "not the draft as it was typed: \(report)")
        #expect(report["typed"] == "", "something of the draft went into a field: \(report)")
    }

    @Test(arguments: ["browser", "caret", "caret-saved-unknown", "caret-now-unknown", "secure", "key-elsewhere"])
    func theDraftStillGoesWhereItGoesToday(way: String) throws {
        let report = try Self.run(way)
        #expect(report["keptOnLeave"] == "true", "premise: \(report)")
        #expect(report["restored"] == "false" && report["composing"] == "false" && report["kept"] == "false" && report["panel"] == "false",
                "\(way): the draft came back: \(report)")
        let typed = ["caret": "zz", "key-elsewhere": "s"][way] ?? ""
        #expect(report["typed"] == typed, "\(way): something of the draft went into a field: \(report)")
        if way == "key-elsewhere" { #expect(report["keptAfterKey"] == "false", "the key typed in another controller did not drop the draft: \(report)") }
    }
}
