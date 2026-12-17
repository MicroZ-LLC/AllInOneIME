import AllInOneIMETestSupport
import Foundation
import Testing

/// A key's geometry stays finite (0.7.8's hang suspects): the outline of a legend with nothing to draw (" ", "", a
/// no-break space: `MagicKeyNames.legends` gives "" as the lower legend of a symbol the row doesn't have) is an empty
/// shape, not one moved out to infinity; every other legend is centered on what it draws, all its coordinates finite;
/// the hairline of a key and of the keyboard's frame is finite at any display scale, 0 too. KeyCap.swift is in the app's
/// executable, which this target can't import: it is compiled here alone into a small program, with a stand-in for
/// the magic key's names (MagicKeyRow.swift's), as StartFieldSettleTests does with its file.
struct KeyCapGeometryTests {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    @Test func legendsWithNothingToDrawAreEmptyAndEveryLineIsFinite() throws {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("keycap-geometry-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: scratch) }
        let main = scratch.appendingPathComponent("main.swift")
        try Self.program.write(to: main, atomically: true, encoding: .utf8)
        let keyCap = Self.repository.appendingPathComponent("Sources/AllInOneIME/KeyCap.swift").path
        let executable = scratch.appendingPathComponent("keycap-geometry")
        let swiftc = try SourceCompiler.compile(repository: Self.repository, sources: [keyCap, main.path],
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
        #expect(process.terminationStatus == 0 && output.contains("KEYCAP PASS"), "\(output)")
    }

    static let program = #"""
    import AppKit
    import SwiftUI

    /// MagicKeyRow.swift's names, as far as KeyCap.swift uses them.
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
    func finite(_ rect: CGRect) -> Bool { !rect.isNull && [rect.minX, rect.minY, rect.width, rect.height].allSatisfy(\.isFinite) }

    /// Every point of `path`, control points too.
    func points(_ path: Path) -> [CGPoint] {
        var points: [CGPoint] = []
        path.forEach { element in
            switch element {
            case let .move(to: point), let .line(to: point): points.append(point)
            case let .quadCurve(to: point, control: control): points += [point, control]
            case let .curve(to: point, control1: one, control2: two): points += [point, one, two]
            case .closeSubpath: break
            }
        }
        return points
    }

    MainActor.assumeIsolated {
        _ = NSApplication.shared
        // No outline: an empty shape (no point at all, so none at infinity; its bounding rect is CGRect.null, as any
        // empty path's is).
        for text in ["", " ", "\u{00A0}", "  "] {
            for onLine in [false, true] {
                let path = KeyLegend.outline(text, size: 15, weight: .regular, onLine: onLine)
                expect(path.isEmpty && points(path).isEmpty,
                       "\(text.debugDescription) onLine=\(onLine) has an outline: \(path.cgPath.boundingBox)")
            }
        }
        for text in ["~", "1", "@", "|", "`", "_", "\\"] {
            for onLine in [false, true] {
                let path = KeyLegend.outline(text, size: 15, weight: .light, onLine: onLine)
                let all = points(path), drawn = path.cgPath.boundingBoxOfPath
                expect(!all.isEmpty && all.allSatisfy { $0.x.isFinite && $0.y.isFinite } && finite(drawn),
                       "\(text) onLine=\(onLine): \(drawn)")
                if !onLine {
                    expect(abs(drawn.midX) < 0.01 && abs(drawn.midY) < 0.01, "\(text) isn't centered on what it draws: \(drawn)")
                }
            }
        }
        for scale in [0, 1, 2, 3, -1, CGFloat.nan, .infinity] as [CGFloat] {
            let line = KeyCap.hairline(displayScale: scale)
            expect(line.isFinite && line >= 0 && line <= 1, "the hairline at a display scale of \(scale): \(line)")
        }
        expect(KeyCap.hairline(displayScale: 2) == 0.5 && KeyCap.hairline(displayScale: 1) == 1, "a pixel wide at 1x and 2x")
        // The keyboard's frame drawn at a display scale of 0: as large as the keys and its padding, and drawn.
        let host = NSHostingView(rootView: Color.clear.frame(width: 20, height: 20).keyboardFrame(padding: 4, keySize: 20)
            .environment(\.displayScale, 0))
        let size = host.fittingSize
        expect(size == CGSize(width: 28, height: 28), "the keyboard frame at a display scale of 0 is \(size)")
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: rep)
        } else {
            expect(false, "the keyboard frame couldn't be drawn")
        }
    }
    print(failures == 0 ? "KEYCAP PASS" : "KEYCAP FAIL \(failures)")
    exit(failures == 0 ? 0 : 1)
    """#
}
