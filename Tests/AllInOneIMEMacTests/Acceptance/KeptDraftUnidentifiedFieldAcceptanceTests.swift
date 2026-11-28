import AllInOneIMETestSupport
import Foundation
import Testing

// 0.7.6, WeChat: an app whose Accessibility tells no focused text element (FocusedField.identity() is nil) still gets
// its kept draft back. The controller keeps an "unidentified field" draft on focus loss and shows it when the same
// controller is activated again with the caret where it was left, secure input off and Accessibility still telling no
// field. Another field told (a text field, a password field), a moved caret, secure input, a key typed in another
// controller, drop it; another app's controller activating with some element told (Finder) does not.
// Ways run in ControllerOffMainTests' child (KeptDraftControllerTests.harness).

@Suite(.serialized)
struct KeptDraftUnidentifiedFieldAcceptanceTests {
    static func run(_ way: String) throws -> [String: String] { try ControllerOffMainChild.run("kept-wx-" + way) }

    @Test func backInTheSameUnidentifiedFieldTheDraftShowsAgain() throws {
        let report = try Self.run("same")
        #expect(report["keptOnLeave"] == "true" && report["panelOnLeave"] == "false", "\(report)")
        #expect(report["restored"] == "true" && report["input"] == "q", "\(report)")
    }

    @Test(arguments: ["text-field", "secure-field", "secure-input", "caret"]) func anyOtherFieldOrStateDropsTheUnidentifiedDraft(_ way: String) throws {
        let report = try Self.run(way)
        #expect(report["keptOnLeave"] == "true", "kept while unidentified: \(report)")
        #expect(report["restored"] == "false" && report["composing"] == "false" && report["kept"] == "false" && report["panel"] == "false", "\(report)")
        #expect(report["typed"] == (way == "caret" ? "zzs" : "s"), "nothing of the draft in the field: \(report)")
    }

    @Test func aPasswordFieldAtTheStartKeepsNothing() throws {
        let report = try Self.run("secure-start")
        #expect(report["keptOnLeave"] == "false" && report["composing"] == "false", "\(report)")
    }

    @Test func anotherAppWithAnElementToldDoesNotDropTheUnidentifiedDraft() throws {
        let report = try Self.run("finder")
        #expect(report["keptOnLeave"] == "true" && report["keptAfterSettle"] == "true", "\(report)")
        #expect(report["firstRestored"] == "true" && report["typed"] == "", "\(report)")
    }

    @Test func aKeyTypedInAnotherControllerDropsTheUnidentifiedDraft() throws {
        let report = try Self.run("key-elsewhere")
        #expect(report["keptOnLeave"] == "true" && report["keptAfterSettle"] == "true", "\(report)")
        #expect(report["keptAfterKey"] == "false" && report["firstRestored"] == "false", "\(report)")
    }
}
