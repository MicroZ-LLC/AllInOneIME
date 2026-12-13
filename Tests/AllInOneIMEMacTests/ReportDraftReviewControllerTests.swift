import Foundation
import Testing

/// What the second review of `@reportissue`'s draft (PR #307) found in the input method's own code, run in the child of
/// Review076SecondPassChild.swift with this suite's ways (ReportDraftReviewChild.swift): Settings' sheet started from the
/// input menu where no text field is being typed in is the app in front's (its No AI, its name in the report), and a
/// report's new-issue page waits for its own front window, not opened by an earlier report's wait.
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
}
