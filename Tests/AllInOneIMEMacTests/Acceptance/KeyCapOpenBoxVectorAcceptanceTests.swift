import AllInOneIMETestSupport
import Foundation
import Testing

struct KeyCapOpenBoxVectorAcceptanceTests {
    @Test func theKeycapLegendIsTheVectorBoxOneAndAHalfTimesAsWideAsOptionAndSitsOnItsBottom() throws {
        _ = try KeyCapSpaceLegendAcceptanceTests.run(Self.geometryProgram, pass: "GEOMETRY PASS")
    }

    @Test func theKeycapLegendIsFilledOnItsBarsAndOpenAtTheTop() throws {
        _ = try KeyCapSpaceLegendAcceptanceTests.run(Self.fillProgram, pass: "FILL PASS")
    }

    @Test func theOtherLegendsAreDrawnAsBefore() throws {
        _ = try KeyCapSpaceLegendAcceptanceTests.run(Self.unchangedProgram, pass: "UNCHANGED PASS")
    }

    @Test func theGlyphScalingIsGoneFromTheSource() throws {
        let source = try String(contentsOf: KeyCapSpaceLegendAcceptanceTests.repository.appendingPathComponent("Sources/AllInOneIME/KeyCap.swift"), encoding: .utf8)
        #expect(!source.contains("openBox("), "KeyCap.swift still has openBox(")
        #expect(source.contains("OpenBoxGlyph.path(") && source.contains("OpenBoxGlyph.metrics("), "KeyCap.swift does not build the legend from OpenBoxGlyph")
        #expect(source.contains("MagicKeyPalette.keyFaces"), "the keycap face does not come from MagicKeyPalette.keyFaces")
    }

    static let cases = #"""
    import AllInOneIMEMac

    let cases: [(CGFloat, NSFont.Weight)] = [(11, .regular), (12, .regular), (13, .regular), (13.2, .regular), (15.6, .regular), (31.2, .light), (31.2, .regular)]

    """#

    static let geometryProgram = cases + #"""
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        for (size, weight) in cases {
            let what = "at \(size) pt, weight \(weight.rawValue)"
            let option = KeyLegend.outline("\u{2325}", size: size, weight: weight).boundingRect
            let box = KeyLegend.outline("\u{2423}", size: size, weight: weight).boundingRect
            let metrics = OpenBoxGlyph.metrics(size: size, weight: weight)
            expect(option.width > 0 && option.height > 0, "no ⌥ outline \(what)")
            expect(abs(box.width - 1.5 * option.width) <= 0.1, "the box is \(box.width) wide, 1.5 × ⌥'s \(option.width) \(what)")
            expect(abs(box.height - 0.45 * option.height) <= 0.1, "the box is \(box.height) high, 0.45 of ⌥'s \(option.height) \(what)")
            expect(abs(box.maxY - option.maxY) <= 0.05, "the box's bottom is \(box.maxY), ⌥'s \(option.maxY) \(what)")
            expect(abs(box.midX) <= 0.05, "the box is not centred in x: \(box.midX) \(what)")
            expect(abs(box.width - OpenBoxGlyph.keycapWidthFactor * metrics.width) <= 0.01 && abs(box.height - metrics.height) <= 0.01, "the box \(box.size) is not OpenBoxGlyph's \(OpenBoxGlyph.keycapWidthFactor * metrics.width) × \(metrics.height) \(what)")
        }
    }
    print(failures == 0 ? "GEOMETRY PASS" : "GEOMETRY FAIL \(failures)")
    exit(failures == 0 ? 0 : 1)
    """#

    static let fillProgram = cases + #"""
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        for (size, weight) in cases {
            let what = "at \(size) pt, weight \(weight.rawValue)"
            let path = KeyLegend.outline("\u{2423}", size: size, weight: weight)
            let box = path.boundingRect
            let stroke = OpenBoxGlyph.metrics(size: size, weight: weight).stroke
            expect(path.contains(CGPoint(x: box.midX, y: box.maxY - stroke / 2)), "the bottom bar is not filled \(what)")
            expect(path.contains(CGPoint(x: box.minX + stroke / 2, y: box.midY)), "the left side is not filled \(what)")
            expect(path.contains(CGPoint(x: box.maxX - stroke / 2, y: box.midY)), "the right side is not filled \(what)")
            expect(path.contains(CGPoint(x: box.maxX - stroke / 2, y: box.minY + 0.05)), "the right side's top is not filled \(what)")
            expect(!path.contains(CGPoint(x: box.midX, y: box.maxY - stroke - (box.height - stroke) / 2)), "the open middle is filled \(what)")
            expect(!path.contains(CGPoint(x: box.midX, y: box.minY + 0.05)), "the top of the open middle is filled \(what)")
            expect(!path.contains(CGPoint(x: box.midX, y: box.minY - 0.5)), "something is above the box \(what)")
            var left = 0.0, right = 0.0
            var step = 0.0025
            while step < box.width, path.contains(CGPoint(x: box.minX + step, y: box.midY)) { step += 0.005 }
            left = step - 0.0025
            step = 0.0025
            while step < box.width, path.contains(CGPoint(x: box.maxX - step, y: box.midY)) { step += 0.005 }
            right = step - 0.0025
            expect(abs(left - stroke) <= 0.05, "the left side is \(left) thick at half height, the stroke \(stroke) \(what)")
            expect(abs(right - stroke) <= 0.05, "the right side is \(right) thick at half height, the stroke \(stroke) \(what)")
        }
    }
    print(failures == 0 ? "FILL PASS" : "FILL FAIL \(failures)")
    exit(failures == 0 ? 0 : 1)
    """#

    static let unchangedProgram = #"""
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
        for weight in [NSFont.Weight.regular, .light] {
            for text in ["\u{2325}", "~", "J"] {
                for size in [6, 12, 31.2] as [CGFloat] {
                    expect(KeyLegend.outline(text, size: size, weight: weight) == reference(text, size: size, weight: weight), "\(text) at \(size) isn't drawn as before")
                }
            }
        }
    }
    print(failures == 0 ? "UNCHANGED PASS" : "UNCHANGED FAIL \(failures)")
    exit(failures == 0 ? 0 : 1)
    """#
}
