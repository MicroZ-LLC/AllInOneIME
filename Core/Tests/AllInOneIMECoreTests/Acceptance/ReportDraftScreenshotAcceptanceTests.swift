import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for the auto-drafted issue report (0.7.8, PR #307), written from its spec, not from the code.
//
// S5 Screenshot (point C):
// - On ⏎, before the page opens, a picture of the panel area goes on the clipboard: the panel as it was just before
//   `@reportissue` was typed; when there was none, the front window. Only our own panel's picture when there is one.
// - The panel's last line says "Screenshot copied: press ⌘V on the GitHub page" (in Chinese too), and that this replaces
//   the clipboard.
// - Without screen recording permission: no screenshot, the line says so, and nothing asks for the permission.
//
// The core asks the shell (`PlatformAction.reportPicture`), which takes the picture; what the shell can take is told by
// `SessionServices.reportScreenshot`. The Mac's own part (the picture, the clipboard, clipboard history keeping the
// previous item, never a permission prompt) is ReportDraftMacAcceptanceTests'.
@Suite(.serialized)
struct ReportDraftScreenshotAcceptanceTests {
    /// The panel's last line: the footer, and on the Mac the line before the keys (`note`).
    static func lastLine(_ model: PanelModel?) -> String {
        guard let model else { return "" }
        return model.footer + "\n" + (model.note ?? "")
    }

    /// Where the picture was asked for and where the page was opened, in the order the shell was told.
    private func order(_ rig: ReportDraftRig) -> (copy: Int?, open: Int?) {
        let copy = rig.host.outputs.firstIndex { if case .platform(.reportPicture(.copy)) = $0 { true } else { false } }
        let open = rig.host.outputs.firstIndex { if case let .open(page) = $0 { page.hasPrefix(IssueReport.newIssueAddress) } else { false } }
        return (copy, open)
    }

    @Test func s5_withNoPanelBeforeTheCommandTheFrontWindowGoesOnTheClipboardBeforeThePageOpens() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig(screenshot: .window)
            rig.type("ab")
            rig.press(FakeHost.escape)
            rig.report("the panel flickers")
            rig.settle()
            #expect(!rig.pictureSteps.contains { if case .copy = $0 { true } else { false } }, "a picture taken before ⏎")
            rig.open()
            let (copy, open) = order(rig)
            #expect(copy != nil && open != nil && copy! < open!, "the picture isn't put on the clipboard before the page opens")
            #expect(rig.pictureSteps.last == .copy(panel: false), "not the front window: \(rig.pictureSteps)")
        }
    }

    @Test func s5_theMenusReportTakesTheFrontWindow() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig(screenshot: .window)
            _ = rig.host.session.apply(rig.composer.reportIssue())
            rig.settle()
            rig.open()
            #expect(rig.pictureSteps.last == .copy(panel: false), "\(rig.pictureSteps)")
            let (copy, open) = order(rig)
            #expect(copy != nil && open != nil && copy! < open!)
        }
    }

    @Test func s5_thePanelsLastLineSaysTheScreenshotWasCopied() async throws {
        try await withInterfaceLanguage("en") {
            for screenshot in [ReportScreenshot.panel, .window] {
                let rig = ReportDraftRig(screenshot: screenshot)
                rig.report("the panel flickers")
                rig.settle()
                let line = Self.lastLine(rig.host.panel)
                #if os(macOS)
                #expect(line.contains("Screenshot copied: press ⌘V on the GitHub page"), "\(screenshot): \(line)")
                #else
                #expect(line.contains("Screenshot copied") && line.contains("V on the GitHub page"), "\(screenshot): \(line)")
                #endif
                #expect(line.localizedCaseInsensitiveContains("clipboard"), "it doesn't say it replaces the clipboard: \(line)")
            }
        }
    }

    @Test func s5_theScreenshotLineInChinese() async throws {
        try await withInterfaceLanguage("zh") {
            let rig = ReportDraftRig(screenshot: .window, uiLanguage: "zh")
            rig.report("候选框一直在闪")
            rig.settle()
            let line = Self.lastLine(rig.host.panel)
            #expect(line.contains("截图已复制") && line.contains("GitHub") && line.contains("V"), "\(line)")
            #expect(line.contains("剪贴板"), "it doesn't say it replaces the clipboard: \(line)")
        }
    }

    @Test func s5_withoutScreenRecordingTheLineSaysNoScreenshotAndNothingAsksForIt() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig(screenshot: .notAllowed)
            rig.report("the panel flickers")
            rig.settle()
            let line = Self.lastLine(rig.host.panel)
            #expect(!line.contains("Screenshot copied"), "\(line)")
            #expect(line.localizedCaseInsensitiveContains("screenshot") && line.localizedCaseInsensitiveContains("screen recording"),
                    "the line doesn't say the screenshot is skipped for screen recording: \(line)")
            rig.open()
            #expect(rig.issuePages.count == 1, "the page didn't open without a screenshot")
            #expect(rig.host.opened == rig.issuePages && rig.host.settingsOpened.isEmpty, "something else was opened: \(rig.host.opened)")
            #expect(!rig.pictureSteps.contains(.copy(panel: true)), "a panel picture that was never kept")
        }
    }
}
