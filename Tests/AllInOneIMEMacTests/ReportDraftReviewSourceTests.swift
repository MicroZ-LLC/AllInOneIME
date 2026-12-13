import Foundation
import Testing

/// What the review of `@reportissue`'s draft (PR #307) found in the input method's own code, each test one finding: Settings'
/// draft asked of the AI during secure input, the input menu's report with no field being typed in, the front window's
/// screenshot taken after the page opened (and encoded on the main thread), Settings' sheet not saying the event trace
/// goes with it. Read from the sources, as the executable target can't be linked into a test (InputMenuWritesTests).
struct ReportDraftReviewSourceTests {
    static func source(_ name: String) throws -> String { try InputMenuWritesTests.source(name) }

    static func body(_ function: String, in file: String) throws -> String {
        String(try #require(InputMenuWritesTests.body(of: function, in: try source(file)), "\(file): \(function)"))
    }

    /// Settings → About's draft asks the AI only where the panel's would: not while secure input is on (nothing is ever
    /// sent to a model then: SecureInput.swift), the template then.
    @Test func settingsDraftAsksNoAIDuringSecureInput() throws {
        let start = try Self.body("start", in: "ReportIssueSheet.swift")
        let gate = try #require(start.range(of: "SecureInput.isOn"), "no secure input gate in SettingsReportDraft.start")
        let ask = try #require(start.range(of: "sharedConverter.generate"))
        #expect(gate.lowerBound < ask.lowerBound)
    }

    /// The input menu's "Report an Issue…" with no text field being typed in here (no panel to show at a caret, no keys to
    /// confirm it with): Settings' sheet, as Settings → About's button opens it, never a draft asked for out of sight.
    @Test func theMenusReportWithNoFieldGoesToSettingsSheet() throws {
        let menu = try Self.body("reportIssue", in: "InputMenu.swift")
        let check = try #require(menu.range(of: "Self.activeController === self"), "no check of the field being typed in")
        let sheet = try #require(menu.range(of: "SettingsReportDraft.shared.start"), "no Settings sheet for no field")
        let panel = try #require(menu.range(of: "composer.reportIssue()"))
        #expect(check.lowerBound < panel.lowerBound && check.lowerBound < sheet.lowerBound)
        #expect(try Self.source("ReportIssueSheet.swift").contains("SettingsReportDraft.shared"), "the button's draft isn't the menu's")
    }

    /// The front window is on the clipboard before the page opens (a browser typed in would show its new tab instead),
    /// and its PNG is made off the main thread (a full window at the screen's scale).
    @Test func theFrontWindowIsTakenBeforeThePageOpensAndEncodedOffTheMainThread() throws {
        let pictures = try Self.source("ReportPictures.swift")
        let window = try Self.body("frontWindow", in: "ReportPictures.swift")
        #expect(window.contains("Task.detached"), "the front window's PNG is encoded on the main actor")
        #expect(pictures.contains("static func whenTaken("), "nothing waits for the front window")
        let controller = try Self.source("InputController.swift")
        let openItem = try #require(controller.range(of: "var openItem: (String) -> Void = {"))
        let rest = controller[openItem.upperBound...].prefix(200)
        #expect(rest.contains("ReportPictures.whenTaken"), "the page opens before the front window is taken")
    }

    /// Settings' sheet lists what goes with the issue as the panel does, the event trace's line too (`IssueReport.filledIn`).
    @Test func settingsSheetListsWhatThePanelLists() throws {
        #expect(try Self.source("ReportIssueSheet.swift").contains(".filledIn("), "the sheet's list isn't the panel's")
    }
}
