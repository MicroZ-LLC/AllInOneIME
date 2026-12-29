import AllInOneIMETestSupport
import Foundation
import Testing

struct MagicKeyCapWidthAcceptanceTests {
    @Test func aWideSpaceKeyDrawsTheOpenBoxCentredAndOneAndAHalfTimesAsWideAsTheOptionSign() throws {
        _ = try KeyCapSpaceLegendAcceptanceTests.run(Self.spaceProgram, pass: "WIDE SPACE PASS")
    }

    @Test func theFaceOfAWideKeyFillsItsWholeWidthAndOtherLegendsAreCentredInIt() throws {
        _ = try KeyCapSpaceLegendAcceptanceTests.run(Self.faceProgram, pass: "WIDE FACE PASS")
    }

    @Test func aKeyWithNoWidthIsAsSquareAsBefore() throws {
        _ = try KeyCapSpaceLegendAcceptanceTests.run(Self.squareProgram, pass: "SQUARE PASS")
    }

    static let helpers = #"""
    struct Ink {
        var minX: Double
        var maxX: Double
        var width: Double { maxX - minX }
        var midX: Double { (minX + maxX) / 2 }
    }

    @MainActor func bitmap(_ view: some View, width: CGFloat, height: CGFloat, scale: CGFloat = 4) -> NSBitmapImageRep? {
        let renderer = ImageRenderer(content: view.frame(width: width, height: height).environment(\.colorScheme, .light))
        renderer.scale = scale
        guard let image = renderer.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: image)
    }

    func luminance(_ rep: NSBitmapImageRep, _ x: Int, _ y: Int) -> (alpha: Double, value: Double)? {
        guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return nil }
        return (color.alphaComponent, 0.299 * color.redComponent + 0.587 * color.greenComponent + 0.114 * color.blueComponent)
    }

    func ink(_ rep: NSBitmapImageRep, height: CGFloat, scale: CGFloat = 4) -> Ink? {
        let inset = Int(Double(height) * 0.12 * Double(scale))
        var found: Ink?
        for y in inset..<(rep.pixelsHigh - inset) {
            for x in inset..<(rep.pixelsWide - inset) {
                guard let pixel = luminance(rep, x, y), pixel.alpha > 0.5, pixel.value < 0.5 else { continue }
                let left = Double(x) / Double(scale), right = Double(x + 1) / Double(scale)
                if let box = found {
                    found = Ink(minX: min(box.minX, left), maxX: max(box.maxX, right))
                } else {
                    found = Ink(minX: left, maxX: right)
                }
            }
        }
        return found
    }

    @MainActor func inkOf(_ symbol: String, height: CGFloat, width: CGFloat) -> Ink? {
        guard let rep = bitmap(KeyCap(symbol: symbol, size: height, width: width, alone: 1), width: width, height: height) else { return nil }
        return ink(rep, height: height)
    }

    @MainActor func faceCovers(_ symbol: String, height: CGFloat, width: CGFloat) -> Bool {
        guard let rep = bitmap(KeyCap(symbol: symbol, size: height, width: width, alone: 1), width: width, height: height) else { return false }
        let y = rep.pixelsHigh / 2
        for x in [Int(4 * 4), rep.pixelsWide - 1 - Int(4 * 4)] {
            guard let pixel = luminance(rep, x, y), pixel.alpha > 0.9, pixel.value > 0.8 else { return false }
        }
        return true
    }

    let wideKeys: [(height: CGFloat, width: CGFloat)] = [(72, 216), (22, 66), (26, 78), (20, 60)]

    """#

    static let spaceProgram = helpers + #"""
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        for (height, width) in wideKeys {
            let what = "\(width) x \(height)"
            guard let space = inkOf("\u{2423}", height: height, width: width),
                  let option = inkOf("\u{2325}", height: height, width: height) else {
                expect(false, "no ink \(what)")
                continue
            }
            expect(abs(space.midX - width / 2) <= 1, "the open box is centred at \(space.midX), not \(width / 2) \(what)")
            expect(option.width > 0 && space.width > 0, "no width \(what)")
            let ratio = space.width / option.width
            expect(ratio >= 1.4 && ratio <= 1.6, "the open box is \(space.width) wide, the option sign \(option.width): ratio \(ratio), wanted 1.5 \(what)")
        }
        guard let big = inkOf("\u{2423}", height: 72, width: 216) else {
            expect(false, "no ink for the big key")
            print("WIDE SPACE FAIL")
            exit(1)
        }
        expect(abs(big.midX - 108) <= 1, "the big key's open box is centred at x = \(big.midX), wanted 108")
    }
    print(failures == 0 ? "WIDE SPACE PASS" : "WIDE SPACE FAIL \(failures)")
    exit(failures == 0 ? 0 : 1)
    """#

    static let faceProgram = helpers + #"""
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        for (height, width) in wideKeys {
            let what = "\(width) x \(height)"
            expect(faceCovers("\u{2423}", height: height, width: width), "the face of the Space key doesn't fill its width \(what)")
            expect(faceCovers("\u{2325}", height: height, width: width), "the face of a wide key doesn't fill its width \(what)")
            if let legend = inkOf("J", height: height, width: width) {
                expect(abs(legend.midX - width / 2) <= 1, "J is centred at \(legend.midX), not \(width / 2) \(what)")
            } else {
                expect(false, "no ink for J \(what)")
            }
        }
    }
    print(failures == 0 ? "WIDE FACE PASS" : "WIDE FACE FAIL \(failures)")
    exit(failures == 0 ? 0 : 1)
    """#

    static let squareProgram = helpers + #"""
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        for height in [72, 26, 22, 20] as [CGFloat] {
            for symbol in ["\u{2423}", "\u{2325}", "J", "~"] {
                guard let plain = bitmap(KeyCap(symbol: symbol, size: height, alone: 1), width: height, height: height),
                      let same = bitmap(KeyCap(symbol: symbol, size: height, width: height, alone: 1), width: height, height: height),
                      let a = ink(plain, height: height), let b = ink(same, height: height) else {
                    expect(false, "no ink for \(symbol) at \(height)")
                    continue
                }
                expect(abs(a.midX - b.midX) < 0.01 && abs(a.width - b.width) < 0.01, "\(symbol) at \(height) changed with width = size")
                expect(abs(a.midX - height / 2) <= 1, "\(symbol) at \(height) is centred at \(a.midX)")
            }
        }
    }
    print(failures == 0 ? "SQUARE PASS" : "SQUARE FAIL \(failures)")
    exit(failures == 0 ? 0 : 1)
    """#
}
