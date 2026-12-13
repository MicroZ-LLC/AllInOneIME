import Foundation
import Testing

/// What the second review of `@reportissue`'s draft (PR #307) found in the input method's own code, run in the child of
/// Review076SecondPassChild.swift with this suite's ways (ReportDraftReviewChild.swift): Settings' sheet started from the
/// input menu where no text field is being typed in is the app in front's (its No AI, its name in the report), and a
/// report's new-issue page waits for its own front window, not opened by an earlier report's wait. The third review:
/// the menu drafts in the panel only on the controller typed in last with a client, Settings' sheet otherwise. The fourth:
/// an earlier report's front window, taken late, isn't put over the picture of a later report started from Settings' sheet.
@Suite("Report an Issue: the sheet's app and the pages' waits", .serialized)
struct ReportDraftReviewControllerTests {
    /// The sheet started for an app with No AI asks no AI, and names that app as the one the report was started in, not
    /// the input method; an app without No AI is asked for (the gate is the app's, not secure input's).
    @Test func theSheetsDraftIsTheAppsItWasStartedFor() throws {
        let report = try Review076SecondPassChild.run("report-sheet-for-app")
        #expect(report["noAIAsked"] == "false", "the AI was asked for an app with No AI: \(report)")
        #expect(report["noAIFacts"]?.hasPrefix("Front app: com.example.bank") == true, "\(report)")
        #expect(report["allowedAsked"] == "true" || report["secureInput"] == "true", "\(report)")
        #expect(report["allowedFacts"]?.hasPrefix("Front app: com.example.notes") == true, "\(report)")
    }

    /// The first report's page opened, its 2 s wait still running when a second report starts taking its window: the
    /// second's page opens once its own window is on the clipboard, not when the first's wait ends.
    @Test func anEarlierReportsWaitOpensNoLaterPage() throws {
        let report = try Review076SecondPassChild.run("report-pages-wait-ends")
        #expect(report["opened"] == "first,second", "a page opened before its window was taken: \(report)")
    }

    /// The first report's page opened by its 2 s wait, its window taken only after a second report started: the first's
    /// window coming in opens nothing of the second's.
    @Test func anEarlierReportsLateWindowOpensNoLaterPage() throws {
        let report = try Review076SecondPassChild.run("report-pages-taken-late")
        #expect(report["opened"] == "first,second", "a page opened before its window was taken: \(report)")
    }

    /// The input menu's "Report an Issue…" on the controller typed in last, a field its client: the draft in its panel.
    @Test func theMenusReportInAFieldIsThePanels() throws {
        let report = try Review076SecondPassChild.run("report-menu-in-field")
        #expect(report["active"] == "true" && report["panelDraft"] == "true", "\(report)")
        #expect(report["sheetDraft"] == "false", "Settings' sheet with a field typed in: \(report)")
    }

    /// The third review: the controller typed in last with no client now (activated with none, or the focus gone from
    /// its field with no deactivation): Settings' sheet, not a draft asked for with no panel to show it in.
    @Test func theMenusReportWithNoClientGoesToSettingsSheet() throws {
        let report = try Review076SecondPassChild.run("report-menu-no-client")
        #expect(report["active"] == "true", "not the premise: \(report)")
        #expect(report["panelDraft"] == "false", "a draft started with no field to show it in: \(report)")
        #expect(report["sheetDraft"] == "true", "\(report)")
    }

    /// A controller no longer typed in (another one activated since), its client stale: Settings' sheet.
    @Test func theMenusReportOnAControllerNoLongerTypedInGoesToSettingsSheet() throws {
        let report = try Review076SecondPassChild.run("report-menu-not-active")
        #expect(report["active"] == "false", "not the premise: \(report)")
        #expect(report["panelDraft"] == "false" && report["sheetDraft"] == "true", "\(report)")
    }

    /// The fourth review: `@reportissue`'s report whose front window is still being taken when Settings' sheet's report
    /// puts its window's picture on the clipboard: the first's window, taken after, isn't put over the sheet's picture.
    /// A report alone still gets its window (the way can tell one picture from the other).
    @Test func anEarlierReportsLateWindowIsNotPutOverSettingsSheets() throws {
        let report = try Review076SecondPassChild.run("report-window-then-sheet")
        #expect(report["alone"] == "window", "not the premise (a report alone, its window): \(report)")
        #expect(report["sheet"] == "sheet", "Settings' sheet's picture isn't on the clipboard: \(report)")
        #expect(report["taken"] == "2", "not the premise (the first report's window taken late): \(report)")
        #expect(report["afterLateWindow"] == "sheet", "an earlier report's window put over Settings' sheet's picture: \(report)")
    }
}
