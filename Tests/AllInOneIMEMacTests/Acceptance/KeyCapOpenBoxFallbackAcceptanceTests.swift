import AllInOneIMETestSupport
import Foundation
import Testing

struct KeyCapOpenBoxFallbackAcceptanceTests {
    @Test func theOpenBoxNeverDisappearsWhenTheOptionSignHasNoWidth() throws {
        _ = try KeyCapSpaceLegendAcceptanceTests.run(Self.fallbackProgram, pass: "FALLBACK PASS")
    }

    @Test func theOpenBoxIsScaledToTheOptionWidthAboutTheCentre() throws {
        _ = try KeyCapSpaceLegendAcceptanceTests.run(Self.scaleProgram, pass: "SCALE PASS")
    }

    @Test func theDrawnOpenBoxIsTheCentredFallbackScaledToTheOptionWidth() throws {
        _ = try KeyCapSpaceLegendAcceptanceTests.run(Self.outlineProgram, pass: "OUTLINE PASS")
    }

    static let helpers = #"""
    func roundFour(size: CGFloat, weight: NSFont.Weight) -> Path {
        let system = NSFont.systemFont(ofSize: size, weight: weight) as CTFont
        let font = CTFontCreateForString(system, "\u{2423}" as CFString, CFRange(location: 0, length: 1))
        var glyph = CGGlyph(0)
        var character = UniChar(0x2423)
        guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1),
              let outline = CTFontCreatePathForGlyph(font, glyph, nil) else { return Path() }
        let flipped = CGMutablePath()
        flipped.addPath(outline, transform: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: 0))
        let box = flipped.boundingBoxOfPath
        return Path(flipped).offsetBy(dx: -box.midX, dy: -box.midY)
    }

    let sizes: [CGFloat] = [6, 12, 13.2, 15.6, 31.2]
    let weights: [NSFont.Weight] = [.regular, .light]

    """#

    static let fallbackProgram = helpers + #"""
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        for weight in weights {
            for size in sizes {
                let what = "at \(size) weight \(weight.rawValue)"
                let round4 = roundFour(size: size, weight: weight)
                expect(!round4.isEmpty && round4.boundingRect.width > 0, "no fallback glyph \(what)")
                for width in [0, -1, CGFloat.nan, CGFloat.infinity] as [CGFloat] {
                    let path = KeyLegend.openBox(round4, optionWidth: width)
                    expect(path == round4, "openBox with width \(width) changed the glyph \(what)")
                    expect(!path.isEmpty, "openBox with width \(width) is empty \(what)")
                    expect(path.boundingRect.width > 0 && path.boundingRect.height > 0,
                           "openBox with width \(width) has no size \(what): \(path.boundingRect)")
                }
            }
        }
    }
    print(failures == 0 ? "FALLBACK PASS" : "FALLBACK FAIL \(failures)")
    exit(failures == 0 ? 0 : 1)
    """#

    static let scaleProgram = helpers + #"""
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        for weight in weights {
            for size in sizes {
                let what = "at \(size) weight \(weight.rawValue)"
                let round4 = roundFour(size: size, weight: weight)
                let box = KeyLegend.openBox(round4, optionWidth: 10).boundingRect
                expect(abs(box.width - 10) < 0.001, "the width is \(box.width) \(what)")
                expect(abs(box.midX) < 0.01 && abs(box.midY) < 0.01, "centred at (\(box.midX), \(box.midY)) \(what)")
                let source = round4.boundingRect
                if source.width > 0, box.width > 0, source.height > 0 {
                    let aspect = (box.height / box.width) / (source.height / source.width)
                    expect(abs(aspect - 1) <= 0.005, "the aspect changed by \(aspect) \(what)")
                } else {
                    expect(false, "no size \(what)")
                }
            }
        }
    }
    print(failures == 0 ? "SCALE PASS" : "SCALE FAIL \(failures)")
    exit(failures == 0 ? 0 : 1)
    """#

    static let outlineProgram = helpers + #"""
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        for weight in weights {
            for size in sizes {
                let what = "at \(size) weight \(weight.rawValue)"
                let optionWidth = KeyLegend.outline("\u{2325}", size: size, weight: weight).boundingRect.width
                let drawn = KeyLegend.outline("\u{2423}", size: size, weight: weight).boundingRect
                let wanted = KeyLegend.openBox(roundFour(size: size, weight: weight), optionWidth: optionWidth).boundingRect
                expect(optionWidth > 0, "the option sign has no width \(what)")
                expect(abs(drawn.minX - wanted.minX) <= 1e-6, "minX \(drawn.minX), wanted \(wanted.minX) \(what)")
                expect(abs(drawn.minY - wanted.minY) <= 1e-6, "minY \(drawn.minY), wanted \(wanted.minY) \(what)")
                expect(abs(drawn.width - wanted.width) <= 1e-6, "width \(drawn.width), wanted \(wanted.width) \(what)")
                expect(abs(drawn.height - wanted.height) <= 1e-6, "height \(drawn.height), wanted \(wanted.height) \(what)")
            }
        }
    }
    print(failures == 0 ? "OUTLINE PASS" : "OUTLINE FAIL \(failures)")
    exit(failures == 0 ? 0 : 1)
    """#
}
