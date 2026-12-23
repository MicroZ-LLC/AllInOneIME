import AllInOneIMETestSupport
import Foundation
import Testing

struct LightIconsTests {
    @Test func aCommandsIconInThePanelIsItsLightGroundWithItsDarkerGlyph() throws {
        let repository = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let scratch = TestScratch.temporary("light-icons-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("Main.swift")
        try Self.program.write(to: main, atomically: true, encoding: .utf8)
        let sources = ["CandidatePanel.swift", "CandidatePanel+Cells.swift", "CommandIcons.swift", "LiveSettings.swift"]
            .map { repository.appendingPathComponent("Sources/AllInOneIME/" + $0).path }
        let executable = scratch.appendingPathComponent("light-icons")
        let built = try SourceCompiler.compile(repository: repository, sources: sources + [main.path], executable: executable,
                                               parseAsLibrary: true, timeout: 300)
        try #require(built.status == 0, "\(built.output)")
        let process = Process(), pipe = Pipe()
        process.executableURL = executable
        (process.standardOutput, process.standardError) = (pipe, pipe)
        try process.run()
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        #expect(process.terminationStatus == 0 && output.contains("LIGHT ICONS PASS"), "\(output)")
    }

    private static let program = #"""
        import AllInOneIMECore
        import AppKit

        @main
        struct Main {
            @MainActor static func main() {
                var failures: [String] = []
                let named = IconToken.Color.names.compactMap { IconToken.Color.named($0) }
                let written = ["#000000", "#FFFFFF", "#FFEB3B", "#0A84FF", "black"].compactMap { IconToken.Color.named($0) }
                for color in named + written {
                    for dark in [false, true] {
                        let tone = color.tone(dark: dark)
                        let drawn = pixels(CandidateView.Icon(IconToken(.agent, color: color)), dark: dark)
                        if !close(drawn.corner, tone.ground) { failures.append("\(color) dark=\(dark): ground \(drawn.corner), not \(tone.ground)") }
                        let asked = contrast(parts(tone.ink), parts(tone.ground))
                        if drawn.farthest < asked * 0.9 { failures.append("\(color) dark=\(dark): the glyph's contrast is \(drawn.farthest), not \(asked)") }
                    }
                }
                let plain = CandidateView.Icon(symbol: "translate", color: .systemBlue).lightTone(dark: false)
                if plain != IconToken.Color.blue.tone(dark: false) { failures.append("systemBlue isn't the blue tone: \(plain)") }
                print(failures.isEmpty ? "LIGHT ICONS PASS" : failures.joined(separator: "\n"))
                exit(failures.isEmpty ? 0 : 1)
            }

            @MainActor static func pixels(_ icon: CandidateView.Icon, dark: Bool) -> (corner: [Double], farthest: Double) {
                let side = 40
                guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                                                 hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)?
                    .retagging(with: .sRGB), let context = NSGraphicsContext(bitmapImageRep: rep) else { return ([], 0) }
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = context
                CandidateView.draw(icon, in: NSRect(x: 0, y: 0, width: side, height: side), dark: dark)
                NSGraphicsContext.restoreGraphicsState()
                func at(_ x: Int, _ y: Int) -> [Double] {
                    guard let color = rep.colorAt(x: x, y: y) else { return [0, 0, 0] }
                    return [color.redComponent, color.greenComponent, color.blueComponent].map(Double.init)
                }
                let corner = at(side / 2, 2)
                var farthest = 1.0
                for x in 6..<(side - 6) { for y in 6..<(side - 6) { farthest = max(farthest, contrast(at(x, y), corner)) } }
                return (corner, farthest)
            }

            static func parts(_ color: IconTone.RGB) -> [Double] { [color.red, color.green, color.blue].map { Double($0) / 255 } }

            static func close(_ drawn: [Double], _ ground: IconTone.RGB) -> Bool {
                zip(drawn, [ground.red, ground.green, ground.blue]).allSatisfy { abs($0 * 255 - Double($1)) <= 3 }
            }

            static func contrast(_ a: [Double], _ b: [Double]) -> Double {
                func light(_ c: [Double]) -> Double {
                    let linear = c.map { $0 <= 0.03928 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
                    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
                }
                let (one, two) = (light(a), light(b))
                return (max(one, two) + 0.05) / (min(one, two) + 0.05)
            }
        }
        """#
}
