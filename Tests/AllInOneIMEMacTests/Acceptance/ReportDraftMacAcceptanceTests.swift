import Foundation
import Testing

struct ReportDraftMacAcceptanceTests {
    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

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

    static let captures = ["SCShareableContent", "SCScreenshotManager", "SCStream(", "CGWindowListCreateImage",
                           "CGDisplayCreateImage", "CGWindowListCreateImageFromArray"]

    @Test func s5_theScreenshotNeverAsksForScreenRecording() throws {
        let files = try Self.shippedCode()
        #expect(files.count > 100, "the sources weren't found at \(Self.repository.path)")
        #expect(files.contains { $0.code.contains("reportPicture") || $0.code.contains("ReportPicture") })
        let asking = files.filter { $0.code.contains("CGRequestScreenCaptureAccess") }.map(\.path)
        #expect(asking.isEmpty, "these ask for screen recording: \(asking)")
        for file in files {
            let used = Self.captures.compactMap { file.code.range(of: $0)?.lowerBound }.min()
            guard let used else { continue }
            let looked = file.code.range(of: "CGPreflightScreenCaptureAccess()")?.lowerBound
            #expect(looked.map { $0 < used } == true,
                    "\(file.path) captures the screen without looking at the permission first (which asks when it's missing)")
        }
    }
}
