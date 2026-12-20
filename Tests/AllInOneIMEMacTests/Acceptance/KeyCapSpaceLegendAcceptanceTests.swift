import AllInOneIMETestSupport
import Foundation
import Testing

struct KeyCapSpaceLegendAcceptanceTests {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static let stub = #"""
    import AppKit
    import SwiftUI

    enum MagicKeyNames {
        static func legends(_ symbol: String) -> (top: String, bottom: String) { (symbol, "") }
        static func scale(_ legend: String, alone: Bool = false) -> CGFloat { 1 }
        static func onLine(_ legend: String) -> Bool { legend == "`" || legend == "_" }
    }

    var failures = 0
    func expect(_ ok: Bool, _ what: @autoclosure () -> String) {
        guard !ok else { return }
        failures += 1
        print("FAIL \(what())")
    }

    """#

    static func run(_ body: String, pass: String) throws -> String {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("keycap-space-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: scratch) }
        let main = scratch.appendingPathComponent("main.swift")
        try (stub + body).write(to: main, atomically: true, encoding: .utf8)
        let keyCap = repository.appendingPathComponent("Sources/AllInOneIME/KeyCap.swift").path
        let executable = scratch.appendingPathComponent("keycap-space")
        let swiftc = try SourceCompiler.compile(repository: repository, sources: [keyCap, main.path],
                                                executable: executable, timeout: 300)
        try #require(swiftc.status == 0, "compiling KeyCap.swift:\n\(swiftc.output)")

        let log = scratch.appendingPathComponent("output.log")
        fm.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = executable
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(60)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
        }
        let output = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        #expect(process.terminationStatus == 0 && output.contains(pass), "\(output)")
        return output
    }

    @Test func theSpaceKeyShowsItsWordOnlyWhileItFitsAtEightPointsOrMore() throws {
        _ = try Self.run(Self.spaceLegendProgram, pass: "SPACE LEGEND PASS")
    }

    @Test func theOpenBoxIsDrawnWithAFontThatHasIt() throws {
        _ = try Self.run(Self.outlineProgram, pass: "OUTLINE PASS")
    }

    static let spaceLegendProgram = #"""
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        let words = ["Space", "空格", "空白鍵", "Leertaste", "Espace", "Espacio", "Espaço", "スペース", "스페이스"]
        expect(KeyCap.spaceSymbol == "\u{2423}", "the symbol is \(KeyCap.spaceSymbol)")
        expect(KeyCap.spaceSymbol.unicodeScalars.map(\.value) == [0x2423], "the symbol is U+2423")
        expect(KeyCap.smallestWordSize == 8, "the smallest word size is \(KeyCap.smallestWordSize)")
        for keySize in [18, 20, 22, 26, 34, 52, 60] as [CGFloat] {
            for word in words {
                let size = KeyCap.legendPointSize(word, keySize: keySize)
                let legend = KeyCap.spaceLegend(word, keySize: keySize)
                let wanted = size >= 8 ? word : "\u{2423}"
                expect(legend == wanted, "\(word) at \(keySize) (\(size) pt): \(legend), wanted \(wanted)")
                if keySize == 52 || keySize == 60 {
                    expect(legend == word, "\(word) at \(keySize) keeps its word, got \(legend)")
                }
                if keySize <= 26 {
                    expect(legend == "\u{2423}", "\(word) at \(keySize) shows the symbol, got \(legend)")
                }
            }
        }
        let spaceAt34 = KeyCap.legendPointSize("Space", keySize: 34)
        let leertasteAt34 = KeyCap.legendPointSize("Leertaste", keySize: 34)
        expect(spaceAt34 >= 8 && spaceAt34 < 34 * 0.3, "Space at 34 is \(spaceAt34) pt, between 8 and the 0.3 cap")
        expect(leertasteAt34 < 8 && 34 * 0.3 >= 8, "Leertaste at 34 is \(leertasteAt34) pt, under 8 though the cap is 10.2")
        expect(KeyCap.spaceLegend("Space", keySize: 34) == "Space", "Space at 34 keeps its word")
        expect(KeyCap.spaceLegend("Leertaste", keySize: 34) == "\u{2423}", "Leertaste at 34 shows the symbol")
        expect(KeyCap.spaceLegend("ab", keySize: 26.7) == "ab", "8.01 pt keeps the word")
        expect(KeyCap.spaceLegend("ab", keySize: 26.6) == "\u{2423}", "7.98 pt shows the symbol")
        expect(KeyCap.spaceLegend("ab", keySize: 40) == "ab", "a short word at 40 keeps the word")
        expect(KeyCap.legendPointSize("Space", keySize: 20) <= 20 * 0.3 + 0.0001, "legendPointSize is unchanged")
    }
    print(failures == 0 ? "SPACE LEGEND PASS" : "SPACE LEGEND FAIL \(failures)")
    exit(failures == 0 ? 0 : 1)
    """#

    static let outlineProgram = #"""
    func reference(_ text: String, size: CGFloat, weight: NSFont.Weight) -> Path {
        let font = NSFont.systemFont(ofSize: size, weight: weight) as CTFont
        let characters = Array(text.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        guard CTFontGetGlyphsForCharacters(font, characters, &glyphs, characters.count) else { return Path() }
        var advances = [CGSize](repeating: .zero, count: glyphs.count)
        CTFontGetAdvancesForGlyphs(font, .horizontal, glyphs, &advances, glyphs.count)
        let path = CGMutablePath()
        var x: CGFloat = 0
        for (glyph, advance) in zip(glyphs, advances) {
            if let outline = CTFontCreatePathForGlyph(font, glyph, nil) {
                path.addPath(outline, transform: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: x, ty: 0))
            }
            x += advance.width
        }
        let box = path.boundingBoxOfPath
        return Path(path).offsetBy(dx: -box.midX, dy: -box.midY)
    }

    MainActor.assumeIsolated {
        _ = NSApplication.shared
        for size in [6, 12, 31.2] as [CGFloat] {
            let path = KeyLegend.outline("\u{2423}", size: size, weight: .regular)
            let box = path.boundingRect
            expect(!path.isEmpty, "the open box at \(size) is an empty path")
            expect([box.minX, box.minY, box.width, box.height].allSatisfy(\.isFinite), "the open box at \(size) isn't finite: \(box)")
            expect(box.width > 0.2 * size, "the open box at \(size) is \(box.width) wide")
            expect(box.height > 0, "the open box at \(size) is \(box.height) high")
        }
        for text in ["~", "J"] {
            for size in [6, 12, 31.2] as [CGFloat] {
                let path = KeyLegend.outline(text, size: size, weight: .regular)
                expect(!path.isEmpty, "\(text) at \(size) is empty")
                expect(path == reference(text, size: size, weight: .regular), "\(text) at \(size) isn't drawn as before")
            }
        }
    }
    print(failures == 0 ? "OUTLINE PASS" : "OUTLINE FAIL \(failures)")
    exit(failures == 0 ? 0 : 1)
    """#
}
