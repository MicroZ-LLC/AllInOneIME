import Foundation
import Testing

// Acceptance tests for the auto-drafted issue report (0.7.8, PR #307), written from its spec, not from the code: the
// Mac's own part of S5 (Screenshot). The core's part (when the picture is asked for, what the panel says) is the core's
// ReportDraftScreenshotAcceptanceTests.
//
// S5: "When screen recording permission is missing, skip the screenshot, say so in that line, and never prompt for it."
// A prompt is the window server's, which a test can't see; what makes one is in the code: asking for the permission
// (`CGRequestScreenCaptureAccess`), or capturing the screen with ScreenCaptureKit or CoreGraphics' window and display
// images while it is missing. So: the app never asks, and wherever it captures the screen it looks first, without asking
// (`CGPreflightScreenCaptureAccess`).
//
// Not covered by an automated test (they need the window server and the user's own clipboard): that the picture is the
// panel's or the front window's, and that the previous clipboard item stays in clipboard history (⌃V).
struct ReportDraftMacAcceptanceTests {
    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    /// The shipped Swift files (Sources/, and Sources/ in the core's checkout), each its path and its code without `//`
    /// comments.
    static func shippedCode() throws -> [(path: String, code: String)] {
        var files: [(String, String)] = []
        for root in [repository.appendingPathComponent("Sources"), try CoreCheckout.file("Sources")] {
            guard let walk = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in walk where url.pathExtension == "swift" {
                let text = try String(contentsOf: url, encoding: .utf8)
                let code = text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> Substring in
                    guard let comment = line.range(of: "//") else { return line }
                    return line[..<comment.lowerBound]
                }.joined(separator: "\n")
                let shown = url.path.replacingOccurrences(of: CoreCheckout.root.path + "/", with: "core: ")
                files.append((shown.replacingOccurrences(of: repository.path + "/", with: ""), code))
            }
        }
        return files
    }

    /// The calls that capture the screen, and ask for screen recording when it's missing.
    static let captures = ["SCShareableContent", "SCScreenshotManager", "SCStream(", "CGWindowListCreateImage",
                           "CGDisplayCreateImage", "CGWindowListCreateImageFromArray"]

    @Test func s5_theScreenshotNeverAsksForScreenRecording() throws {
        let files = try Self.shippedCode()
        #expect(files.count > 100, "the sources weren't found at \(Self.repository.path)")
        // The report's picture is taken somewhere in the app (else this test checks nothing).
        #expect(files.contains { $0.code.contains("reportPicture") || $0.code.contains("ReportPicture") })
        // Never asked for.
        let asking = files.filter { $0.code.contains("CGRequestScreenCaptureAccess") }.map(\.path)
        #expect(asking.isEmpty, "these ask for screen recording: \(asking)")
        // Wherever the screen is captured, the permission is looked at first, without asking.
        for file in files {
            let used = Self.captures.compactMap { file.code.range(of: $0)?.lowerBound }.min()
            guard let used else { continue }
            let looked = file.code.range(of: "CGPreflightScreenCaptureAccess()")?.lowerBound
            #expect(looked.map { $0 < used } == true,
                    "\(file.path) captures the screen without looking at the permission first (which asks when it's missing)")
        }
    }
}
