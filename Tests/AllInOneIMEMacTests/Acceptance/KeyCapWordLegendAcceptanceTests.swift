import AllInOneIMETestSupport
import Foundation
import Testing

struct KeyCapWordLegendAcceptanceTests {
    @Test func aWordLegendStartsAtElevenPointsAndShrinksOnlyToFit() throws {
        _ = try KeyCapSpaceLegendAcceptanceTests.run(Self.sizeProgram, pass: "WORD SIZE PASS")
    }

    @Test func aWordLegendIsDrawnCentredInTheKey() throws {
        _ = try KeyCapSpaceLegendAcceptanceTests.run(Self.renderProgram, pass: "WORD RENDER PASS")
    }

    static let sizeProgram = #"""
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        func medium(_ legend: String, _ size: CGFloat) -> CGFloat {
            (legend as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: .medium)]).width
        }
        expect(KeyCap.wordLegendWeight == .medium, "the weight is \(KeyCap.wordLegendWeight.rawValue)")
        let cases: [(String, CGFloat, CGFloat, CGFloat)] = [("F5", 26, 26, 11), ("F5", 22, 22, 11), ("F5", 52, 52, 15.6), ("F5", 72, 72, 21.6), ("F5", 20, 20, 11), ("F5", 34, 34, 11)]
        for (legend, keySize, width, wanted) in cases {
            let size = KeyCap.wordLegendPointSize(legend, keySize: keySize, width: width)
            expect(abs(size - wanted) <= 0.01, "\(legend) at \(keySize) is \(size) pt, wanted \(wanted)")
        }
        for (legend, keySize) in [("F12", 20), ("F12", 18), ("F12", 22), ("F11", 20)] as [(String, CGFloat)] {
            let size = KeyCap.wordLegendPointSize(legend, keySize: keySize, width: keySize)
            let room = keySize - 2 * KeyCap.legendInset(keySize: keySize)
            expect(size <= 11 + 0.0001, "\(legend) at \(keySize) starts above 11: \(size)")
            expect(medium(legend, size) <= room + 0.01, "\(legend) at \(keySize): \(medium(legend, size)) wide at \(size) pt, room \(room)")
            if medium(legend, 11) > room {
                expect(size < 11, "\(legend) at \(keySize) did not shrink: \(size)")
                expect(medium(legend, size) >= 0.85 * room, "\(legend) at \(keySize) shrank more than it had to: \(medium(legend, size)) of \(room)")
            } else {
                expect(abs(size - 11) <= 0.01, "\(legend) at \(keySize) fits at 11 but is \(size)")
            }
        }
        let wide = KeyCap.wordLegendPointSize("F12", keySize: 20, width: 40)
        expect(abs(wide - 11) <= 0.01, "F12 in a wide key is \(wide) pt, wanted 11")
        let first = KeyCap.wordLegendPointSize("F5", keySize: 26, width: 26)
        let second = KeyCap.wordLegendPointSize("F5", keySize: 26, width: 26)
        expect(first == second, "the size is not stable")
    }
    print(failures == 0 ? "WORD SIZE PASS" : "WORD SIZE FAIL \(failures)")
    exit(failures == 0 ? 0 : 1)
    """#

    static let renderProgram = #"""
    struct Box {
        var minX = Double.infinity, maxX = -Double.infinity, minY = Double.infinity, maxY = -Double.infinity
        var isEmpty: Bool { minX > maxX }
    }

    @MainActor func ink(_ symbol: String, size: CGFloat) -> Box {
        let view = KeyCap(symbol: symbol, size: size, width: size, alone: 1).frame(width: size, height: size).environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 4
        guard let image = renderer.cgImage else { return Box() }
        let rep = NSBitmapImageRep(cgImage: image)
        let inset = Int(Double(size) * 0.12 * 4)
        var box = Box()
        for y in inset..<(rep.pixelsHigh - inset) {
            for x in inset..<(rep.pixelsWide - inset) {
                guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), color.alphaComponent > 0.5 else { continue }
                guard 0.299 * color.redComponent + 0.587 * color.greenComponent + 0.114 * color.blueComponent < 0.5 else { continue }
                box.minX = min(box.minX, Double(x) / 4)
                box.maxX = max(box.maxX, Double(x + 1) / 4)
                box.minY = min(box.minY, Double(y) / 4)
                box.maxY = max(box.maxY, Double(y + 1) / 4)
            }
        }
        return box
    }

    MainActor.assumeIsolated {
        _ = NSApplication.shared
        let capHeight = Double(NSFont.systemFont(ofSize: 11, weight: .medium).capHeight)
        for size in [26, 22, 52, 72] as [CGFloat] {
            let box = ink("F5", size: size)
            guard !box.isEmpty else {
                expect(false, "no ink for F5 at \(size)")
                continue
            }
            let centre = Double(size) / 2
            expect(abs((box.minX + box.maxX) / 2 - centre) <= 1, "F5 at \(size) is centred at x = \((box.minX + box.maxX) / 2), wanted \(centre)")
            expect(abs((box.minY + box.maxY) / 2 - centre) <= 1.5, "F5 at \(size) is centred at y = \((box.minY + box.maxY) / 2), wanted \(centre)")
            let height = box.maxY - box.minY
            let smallest = size >= 52 ? Double(size) * 0.3 / 11 * capHeight * 0.9 : 0.9 * capHeight
            expect(height >= smallest, "F5 at \(size) is \(height) high, wanted at least \(smallest) (cap height of 11 pt medium is \(capHeight))")
        }
    }
    print(failures == 0 ? "WORD RENDER PASS" : "WORD RENDER FAIL \(failures)")
    exit(failures == 0 ? 0 : 1)
    """#
}
