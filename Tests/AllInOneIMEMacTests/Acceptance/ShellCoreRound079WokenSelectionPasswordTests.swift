import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized)
struct ShellCoreRound079WokenSelectionPasswordTests {
    typealias Report = ShellCoreRound079Child.Report

    enum Kind: String, CaseIterable, Sendable, CustomTestStringConvertible {
        case electron, webview
        var testDescription: String { self == .electron ? "an Electron app (Slack alike)" : "a web view host (Microsoft Teams)" }
        var told: String {
            self == .electron ? "browser=false chromium=true electron=true webViewHost=false"
                : "browser=false chromium=true electron=false webViewHost=true"
        }
    }

    static func select(_ kind: Kind, _ password: String) throws -> Report {
        let report = try ShellCoreRound079Child.run("select:\(kind.rawValue):\(password)")
        premise(report, kind: kind)
        return report
    }

    static func premise(_ report: Report, kind: Kind, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(report["kind"] == kind.told, "premise: the app isn't told as \(kind): \(report["kind"] ?? "?")",
                sourceLocation: sourceLocation)
        #expect((report.int("passwordAsked") ?? -1) >= 0 && (report.int("subroleReadsAtFocus") ?? 0) >= 1,
                "premise: the field's password check wasn't asked of Accessibility as it took the focus: \(report)",
                sourceLocation: sourceLocation)
        #expect(report["handled"] == "true" && report["composing"] == "true",
                "premise: the trigger started no draft: \(report)", sourceLocation: sourceLocation)
        #expect(report["pendingAfterKey"] == "true",
                "premise: no selection read follows the key (the field tells IMK no range): \(report)", sourceLocation: sourceLocation)
        #expect(report["frontAsked"] == "0", "premise: the window in front was asked for: \(report)", sourceLocation: sourceLocation)
        #expect(report["pendingAtEnd"] == "false", "premise: the draft still waits for the selection at the end: \(report)",
                sourceLocation: sourceLocation)
    }

    @Test(arguments: Kind.allCases)
    func aWokenAppsFieldWhosePasswordStateIsUnknownGivesNoSelection(kind: Kind) throws {
        let report = try Self.select(kind, "unknown")
        #expect(report["selectedTextReadsAfterKey"] == "0",
                "\(kind): the selected text of a field whose password state is unknown was read after the key: \(report)")
        #expect(report["selection"] == "",
                "\(kind): the draft took the selection of a field whose password state is unknown: \(report["selection"] ?? "?")")
    }

    @Test(arguments: Kind.allCases)
    func aWokenAppsFieldKnownToBeNoPasswordFieldStillGivesItsSelection(kind: Kind) throws {
        let report = try Self.select(kind, "known")
        #expect(report["selection"] == "hello",
                "\(kind): the selection of a field known to be no password field wasn't taken after the key: \(report)")
    }
}
