import AllInOneIMETestSupport
import Foundation
import Testing

/// The candidate panel's pinyin line drawn to PNGs, light and dark, to look at (owner, 2026-12-03: the line like Apple's
/// Pinyin): `zhe shi xi| tong pin yin`, the caret at a syllable boundary, and `zhe shi xi t|o n g pin yin`, inside `tong`,
/// each with the candidates in a row as librime with rime-ice shows them for the letters before the caret. The line is
/// the core's (`PinyinLine`, as `Composer.markedText` and `markedCursor` give it to `PanelModel.Input`); the panel is the
/// app's own view (`CandidateView`), drawn offscreen with its own background, nothing shown on screen. The view is in the
/// app's executable, which this target can't import: its source is compiled here with the core into a small program, as
/// CandidatePanelLayoutTests does. Off unless ALLINONEIME_RENDER_PINYIN_LINE names the folder for the images:
///
///     swift build --build-tests && ALLINONEIME_RENDER_PINYIN_LINE=/tmp/pinyin-line \
///         swift test --skip-build --filter PinyinLineRenderTests
///
/// writes pinyin-line-boundary-light.png, pinyin-line-boundary-dark.png, pinyin-line-inside-light.png and
/// pinyin-line-inside-dark.png there.
@Suite(.serialized, .enabled(if: PinyinLineRender.output != nil, "set ALLINONEIME_RENDER_PINYIN_LINE to a folder"))
struct PinyinLineRenderTests {
    @Test func rendersTheLineAtABoundaryAndInsideASyllable() throws {
        let output = try #require(PinyinLineRender.output)
        let result = try PinyinLineRender.command(try PinyinLineRender.compile(), [output], timeout: 60)
        #expect(result.status == 0 && result.output.components(separatedBy: "RENDERED ").count == 5, "\(result.output)")
        print(result.output)
    }
}

enum PinyinLineRender {
    static let output = ProcessInfo.processInfo.environment["ALLINONEIME_RENDER_PINYIN_LINE"].flatMap { $0.isEmpty ? nil : $0 }
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// The panel's own sources (CandidatePanel.swift, and the two it uses: CommandIcons.swift, LiveSettings.swift) and
    /// `program`, against the core as `swift build` built it (.build/debug).
    static func compile() throws -> URL {
        let scratch = TestScratch.temporary("pinyin-line-render-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("Main.swift")
        try program.write(to: main, atomically: true, encoding: .utf8)
        let sources = ["CandidatePanel.swift", "CandidatePanel+Cells.swift", "CommandIcons.swift", "LiveSettings.swift"]
            .map { repository.appendingPathComponent("Sources/AllInOneIME/" + $0).path }
        let executable = scratch.appendingPathComponent("render")
        let swiftc = try SourceCompiler.compile(repository: repository, sources: sources + [main.path], executable: executable,
                                                parseAsLibrary: true, timeout: 300)
        try #require(swiftc.status == 0, "\(swiftc.output)")
        return executable
    }

    static func command(_ executable: URL, _ arguments: [String], timeout: TimeInterval) throws -> (status: Int32, output: String) {
        // A file, not a pipe: what the program prints can fill a pipe's buffer.
        let log = TestScratch.temporary("pinyin-line-render-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close(); try? FileManager.default.removeItem(at: log) }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = repository
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
        }
        try handle.synchronize()
        return (process.terminationStatus, (try? String(contentsOf: log, encoding: .utf8)) ?? "")
    }

    static let program = #"""
    import AllInOneIMECore
    import AppKit
    import Foundation

    @main struct RenderMain {
        @MainActor static func main() {
            let output = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "/tmp/pinyin-line")
            _ = NSApplication.shared
            NSApp.setActivationPolicy(.accessory)
            try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
            // zheshixitongpinyin typed, the caret after 8 letters (a boundary) and after 9 (inside tong); the first
            // candidates librime with rime-ice shows there (seen on the Mac mini, 2026-12-03).
            let whole = PinyinLine.Whole("zhe shi xi tong pin yin")
            let states: [(name: String, letters: Int, rows: [String])] = [
                ("pinyin-line-boundary", 8, ["这实习", "这是", "这时", "这事", "这使"]),
                ("pinyin-line-inside", 9, ["这是系统", "综合实习", "这是", "这时", "这事"]),
            ]
            var failed = false
            for state in states {
                let line = whole.line(caretAfter: state.letters)
                var model = PanelModel(rows: state.rows.enumerated().map {
                    PanelModel.Row(label: "\($0.offset + 1)", text: $0.element, kind: .candidate)
                }, highlighted: 0, footer: "")
                model.horizontal = true
                model.input = PanelModel.Input(text: line.text, caret: line.caret)
                for (suffix, name) in [("light", NSAppearance.Name.aqua), ("dark", NSAppearance.Name.darkAqua)] {
                    guard let appearance = NSAppearance(named: name) else { failed = true; continue }
                    let view = CandidateView()
                    view.appearance = appearance
                    view.model = model
                    view.frame = NSRect(origin: .zero, size: view.contentSize)
                    view.layoutSubtreeIfNeeded()
                    let url = output.appendingPathComponent("\(state.name)-\(suffix).png")
                    var written = false
                    appearance.performAsCurrentDrawingAppearance {
                        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
                        view.cacheDisplay(in: view.bounds, to: rep)
                        if let png = rep.representation(using: .png, properties: [:]) { written = (try? png.write(to: url)) != nil }
                    }
                    if written {
                        print("RENDERED \(url.path): \"\(line.text.prefix(line.caret))|\(line.text.dropFirst(line.caret))\"")
                    } else {
                        failed = true
                        print("FAILED \(url.path)")
                    }
                }
            }
            exit(failed ? 1 : 0)
        }
    }
    """#
}
