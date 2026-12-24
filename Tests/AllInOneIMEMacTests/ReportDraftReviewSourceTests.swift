import Foundation
import Testing

struct ReportDraftReviewSourceTests {
    static func source(_ name: String) throws -> String { try InputMenuWritesTests.source(name) }

    static func body(_ function: String, in file: String) throws -> String {
        String(try #require(InputMenuWritesTests.body(of: function, in: try source(file)), "\(file): \(function)"))
    }

    @Test func settingsDraftAsksNoAIDuringSecureInput() throws {
        let start = try Self.body("start", in: "ReportIssueSheet.swift")
        let gate = try #require(start.range(of: "SecureInput.isOn"), "no secure input gate in SettingsReportDraft.start")
        let ask = try #require(start.range(of: "sharedConverter.generate"))
        #expect(gate.lowerBound < ask.lowerBound)
    }

    @Test func theMenusReportWithNoFieldGoesToSettingsSheet() throws {
        let menu = try Self.body("reportIssue", in: "InputMenu.swift")
        let check = try #require(menu.range(of: "Self.activeController === self"), "no check of the field being typed in")
        let sheet = try #require(menu.range(of: "SettingsReportDraft.shared.start"), "no Settings sheet for no field")
        let panel = try #require(menu.range(of: "composer.reportIssue()"))
        #expect(check.lowerBound < panel.lowerBound && check.lowerBound < sheet.lowerBound)
        #expect(try Self.source("ReportIssueSheet.swift").contains("SettingsReportDraft.shared"), "the button's draft isn't the menu's")
    }

    @Test func theMenusSheetIsTheAppInFronts() throws {
        let menu = try Self.body("reportIssue", in: "InputMenu.swift")
        let front = try #require(menu.range(of: "frontmostApplication"), "the menu's sheet doesn't read the app in front")
        let show = try #require(menu.range(of: "SettingsWindow.shared.show"))
        #expect(front.lowerBound < show.lowerBound, "the app in front is read once Settings is in front of it")
        #expect(menu.contains("frontApp:"), "the app in front isn't the draft's")
    }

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

    @Test func anEarlierReportsLateWindowIsNotCopiedOverALaterOnes() throws {
        let copy = try Self.body("copy", in: "ReportPictures.swift")
        let counted = try #require(copy.range(of: "copyReport += 1"), "copy doesn't count its reports")
        let firstReturn = try #require(copy.range(of: "return "))
        #expect(counted.lowerBound < firstReturn.lowerBound, "a later report's panel, or no picture, isn't counted")
        let check = try #require(copy.range(of: "report == copyReport"), "a late window is put over a later report's picture")
        let put = try #require(copy.range(of: "what: \"the front window\""))
        #expect(check.lowerBound < put.lowerBound)
    }

    @Test func settingsSheetsPictureIsCountedAsEveryReports() throws {
        let open = try Self.body("open", in: "ReportIssueSheet.swift")
        #expect(open.contains("ReportPictures.copyOwnWindow("), "Settings' sheet's picture isn't ReportPictures'")
        #expect(try !Self.source("ReportIssueSheet.swift").contains("WeekStatsShareImage.put"), "Settings' sheet puts its own picture")
        let own = try Self.body("copyOwnWindow", in: "ReportPictures.swift")
        let counted = try #require(own.range(of: "copyReport += 1"), "Settings' sheet's report isn't counted")
        let firstReturn = try #require(own.range(of: "return "))
        #expect(counted.lowerBound < firstReturn.lowerBound, "Settings' sheet's report with no picture isn't counted")
    }

    @Test func settingsSheetListsWhatThePanelLists() throws {
        #expect(try Self.source("ReportIssueSheet.swift").contains(".filledIn("), "the sheet's list isn't the panel's")
    }
}
