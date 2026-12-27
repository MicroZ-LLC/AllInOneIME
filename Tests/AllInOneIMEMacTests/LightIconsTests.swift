import AllInOneIMETestSupport
import Foundation
import Testing

struct LightIconsTests {
    @Test func aCommandsIconInThePanelIsOneGlassTileWithALineInItsOwnColor() throws {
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
        import AllInOneIMEMac
        import AppKit

        @main
        struct Main {
            @MainActor static func main() {
                var failures: [String] = []
                let named = IconToken.Color.names.compactMap { IconToken.Color.named($0) }
                let written = ["#000000", "#FFFFFF", "#FFEB3B", "#0A84FF", "black"].compactMap { IconToken.Color.named($0) }
                for color in named + written {
                    for (dark, chosen) in [(false, false), (true, false), (false, true), (true, true)] {
                        let strong = CandidateView.increasesContrast
                        let ground = chosen ? PanelLight.chosenFill(dark: dark, strong: strong) : PanelGround.solid(dark: dark)
                        let look = IconLook.inPanel(color, dark: dark, chosen: chosen, seesThrough: CandidateView.seesThrough,
                                                    strong: strong)
                        guard let tile = PanelGround.layer(look.ground.color, look.ground.alpha, over: [ground]).first else { continue }
                        let drawn = pixels(CandidateView.Icon(IconToken(.agent, color: color)), dark: dark, chosen: chosen, on: ground)
                        if !close(drawn.tile, tile) { failures.append("\(color) dark=\(dark) chosen=\(chosen): tile \(drawn.tile), not \(tile)") }
                        let asked = contrast(parts(look.ink), parts(tile))
                        if drawn.farthest < asked * 0.8 { failures.append("\(color) dark=\(dark) chosen=\(chosen): the glyph's contrast is \(drawn.farthest), not \(asked)") }
                    }
                }
                let pages: [(NSColor, IconToken.Color)] = [(.systemBlue, .blue), (.systemTeal, .teal), (.systemIndigo, .indigo), (.systemGray, .gray)]
                for (system, color) in pages where CandidateView.Icon(symbol: "keyboard.fill", color: system).token != color {
                    failures.append("\(system) isn't \(color)")
                }
                print(failures.isEmpty ? "LIGHT ICONS PASS" : failures.joined(separator: "\n"))
                exit(failures.isEmpty ? 0 : 1)
            }

            @MainActor static func pixels(_ icon: CandidateView.Icon, dark: Bool, chosen: Bool, on ground: PanelGround.RGB) -> (tile: [Double], farthest: Double) {
                let side = 40
                guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                                                 hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)?
                    .retagging(with: .sRGB), let context = NSGraphicsContext(bitmapImageRep: rep) else { return ([], 0) }
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = context
                NSColor(ground).setFill()
                NSRect(x: 0, y: 0, width: side, height: side).fill()
                CandidateView.draw(icon, in: NSRect(x: 0, y: 0, width: side, height: side), dark: dark, chosen: chosen)
                NSGraphicsContext.restoreGraphicsState()
                func at(_ x: Int, _ y: Int) -> [Double] {
                    guard let color = rep.colorAt(x: x, y: y) else { return [0, 0, 0] }
                    return [color.redComponent, color.greenComponent, color.blueComponent].map(Double.init)
                }
                let tile = at(side / 2, 4)
                var farthest = 1.0
                for x in 6..<(side - 6) { for y in 6..<(side - 6) { farthest = max(farthest, contrast(at(x, y), tile)) } }
                return (tile, farthest)
            }

            static func parts(_ color: PanelGround.RGB) -> [Double] { [color.red, color.green, color.blue] }

            static func close(_ drawn: [Double], _ ground: PanelGround.RGB) -> Bool {
                zip(drawn, parts(ground)).allSatisfy { abs($0 - $1) * 255 <= 3 }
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
