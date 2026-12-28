import AllInOneIMETestSupport
import Foundation
import Testing

struct KeyCapLegendFitTests {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    @Test func everyLocalizedSpaceFitsItsSquareKey() throws {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("keycap-fit-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: scratch) }
        let main = scratch.appendingPathComponent("main.swift")
        try Self.program.write(to: main, atomically: true, encoding: .utf8)
        let keyCap = Self.repository.appendingPathComponent("Sources/AllInOneIME/KeyCap.swift").path
        let executable = scratch.appendingPathComponent("keycap-fit")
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
        #expect(process.terminationStatus == 0 && output.contains("KEYCAP FIT PASS"), "\(output)")
    }

    static let program = #"""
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

    MainActor.assumeIsolated {
        _ = NSApplication.shared
        let names = ["Space", "空格", "空白鍵", "Leertaste", "Espace", "Espacio", "Espaço", "スペース", "Space"]
        for keySize in [18, 20, 22, 26, 52, 72] as [CGFloat] {
            let inset = KeyCap.legendInset(keySize: keySize)
            for name in names {
                let size = KeyCap.legendPointSize(name, keySize: keySize)
                expect(size > 0, "\(name) at \(keySize): point size \(size) isn't positive")
                expect(size <= keySize * 0.3 + 0.0001, "\(name) at \(keySize): point size \(size) is above \(keySize * 0.3)")
                let width = (name as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size)]).width
                expect(width <= keySize - 2 * inset + 0.5,
                       "\(name) at \(keySize): \(width) wide at \(size) pt, room \(keySize - 2 * inset)")
            }
        }
        expect(KeyCap.legendInset(keySize: 52) == 52 * 0.08, "the inset at 52 is \(KeyCap.legendInset(keySize: 52))")
        expect(KeyCap.legendInset(keySize: 10) == 1.5, "the inset at 10 is \(KeyCap.legendInset(keySize: 10))")
    }
    print(failures == 0 ? "KEYCAP FIT PASS" : "KEYCAP FIT FAIL \(failures)")
    exit(failures == 0 ? 0 : 1)
    """#
}
