import Foundation
import Testing

struct DesktopBundledCLITests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    @Test func noTestVariableSwitchesTheLookupOff() throws {
        let folder = Self.root.appendingPathComponent("Sources")
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        let texts = try files.map { ($0.lastPathComponent, try String(contentsOf: $0, encoding: .utf8)) }
        #expect(texts.filter { $0.1.contains("ALLINONEIME_NO_DESKTOP_CLIS") }.map(\.0).isEmpty)
        let makefile = try String(contentsOf: Self.root.appendingPathComponent("Makefile"), encoding: .utf8)
        #expect(!makefile.contains("ALLINONEIME_NO_DESKTOP_CLIS"))
    }
}
