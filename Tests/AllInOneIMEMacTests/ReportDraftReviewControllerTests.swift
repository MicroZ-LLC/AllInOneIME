import Foundation
import Testing

@Suite("Report an Issue: the sheet's app and the pages' waits", .serialized)
struct ReportDraftReviewControllerTests {
    @Test func theSheetsDraftIsTheAppsItWasStartedFor() throws {
        let report = try Review076SecondPassChild.run("report-sheet-for-app")
        #expect(report["noAIAsked"] == "false", "the AI was asked for an app with No AI: \(report)")
        #expect(report["noAIFacts"]?.hasPrefix("Front app: com.example.bank") == true, "\(report)")
        #expect(report["allowedAsked"] == "true" || report["secureInput"] == "true", "\(report)")
        #expect(report["allowedFacts"]?.hasPrefix("Front app: com.example.notes") == true, "\(report)")
    }

    @Test func theSheetSendsOnceAFailureKeepsItAndSecureInputHoldsIt() throws {
        let report = try Review076SecondPassChild.run("report-sheet-sends")
        #expect(report["secure"] == "ready|true|0", "sent during secure input: \(report)")
        #expect(report["states"] == "failed,tooManyToday,sent", "\(report)")
        #expect(report["sent"] == "3|1|the panel is stuck", "\(report)")
        #expect(report["cancelled"] == "true", "\(report)")
    }

    @Test func theSheetKeepsTheReportUntilGitHubsPageOpens() throws {
        let report = try Review076SecondPassChild.run("report-sheet-opens-github")
        #expect(report["failed"] == "notOpened|the panel is stuck|true", "\(report)")
        #expect(report["copiedInSecureInput"] == "nothing", "copied during secure input: \(report)")
        #expect(report["copied"] == "true|true", "\(report)")
        #expect(report["startedAgain"] == "notOpened|the panel is stuck", "the menu's item replaced an unsent report: \(report)")
        #expect(report["opened"] == "true|true", "\(report)")
        #expect(report["asked"] == "2|1", "\(report)")
        #expect(report["late"] == "opening|the second report", "an earlier page's answer closed a later report: \(report)")
    }

    @Test func anEarlierReportsWaitOpensNoLaterPage() throws {
        let report = try Review076SecondPassChild.run("report-pages-wait-ends")
        #expect(report["opened"] == "first,second", "a page opened before its window was taken: \(report)")
    }

    @Test func anEarlierReportsLateWindowOpensNoLaterPage() throws {
        let report = try Review076SecondPassChild.run("report-pages-taken-late")
        #expect(report["opened"] == "first,second", "a page opened before its window was taken: \(report)")
    }

    @Test func theMenusReportInAFieldIsThePanels() throws {
        let report = try Review076SecondPassChild.run("report-menu-in-field")
        #expect(report["active"] == "true" && report["panelDraft"] == "true", "\(report)")
        #expect(report["sheetDraft"] == "false", "Settings' sheet with a field typed in: \(report)")
    }

    @Test func theMenusReportWithNoClientGoesToSettingsSheet() throws {
        let report = try Review076SecondPassChild.run("report-menu-no-client")
        #expect(report["active"] == "true", "not the premise: \(report)")
        #expect(report["panelDraft"] == "false", "a draft started with no field to show it in: \(report)")
        #expect(report["sheetDraft"] == "true", "\(report)")
    }

    @Test func theMenusReportOnAControllerNoLongerTypedInGoesToSettingsSheet() throws {
        let report = try Review076SecondPassChild.run("report-menu-not-active")
        #expect(report["active"] == "false", "not the premise: \(report)")
        #expect(report["panelDraft"] == "false" && report["sheetDraft"] == "true", "\(report)")
    }

    @Test func anEarlierReportsLateWindowIsNotPutOverSettingsSheets() throws {
        let report = try Review076SecondPassChild.run("report-window-then-sheet")
        #expect(report["alone"] == "window", "not the premise (a report alone, its window): \(report)")
        #expect(report["sheet"] == "sheet", "Settings' sheet's picture isn't on the clipboard: \(report)")
        #expect(report["taken"] == "2", "not the premise (the first report's window taken late): \(report)")
        #expect(report["afterLateWindow"] == "sheet", "an earlier report's window put over Settings' sheet's picture: \(report)")
    }
}
