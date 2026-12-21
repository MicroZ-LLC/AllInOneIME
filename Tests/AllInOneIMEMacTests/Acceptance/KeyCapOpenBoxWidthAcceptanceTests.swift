import AllInOneIMETestSupport
import Foundation
import Testing

struct KeyCapOpenBoxWidthAcceptanceTests {
    @Test func theOpenBoxIsAsWideAsTheOptionSign() throws {
        _ = try KeyCapSpaceLegendAcceptanceTests.run(Self.widthProgram, pass: "WIDTH PASS")
    }

    @Test func theCharactersTheSystemFontHasAreDrawnAsBefore() throws {
        _ = try KeyCapSpaceLegendAcceptanceTests.run(Self.unchangedProgram, pass: "UNCHANGED PASS")
    }

    @Test func theKeyNamesDoNotKnowTheOpenBox() throws {
        let source = try String(contentsOf: KeyCapSpaceLegendAcceptanceTests.repository
            .appendingPathComponent("Sources/AllInOneIME/MagicKeyNames.swift"), encoding: .utf8)
        for mention in ["\u{2423}", "\\u{2423}", "spaceSymbol"] {
            #expect(!source.contains(mention), "MagicKeyNames.swift mentions \(mention)")
        }
    }

    static let widthProgram = #"""
    func fallbackBox(size: CGFloat, weight: NSFont.Weight) -> CGRect {
        let system = NSFont.systemFont(ofSize: size, weight: weight) as CTFont
        let font = CTFontCreateForString(system, "\u{2423}" as CFString, CFRange(location: 0, length: 1))
        var glyph = CGGlyph(0)
        var character = UniChar(0x2423)
        guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1),
              let outline = CTFontCreatePathForGlyph(font, glyph, nil) else { return .zero }
        return outline.boundingBoxOfPath
    }

    MainActor.assumeIsolated {
        _ = NSApplication.shared
        for weight in [NSFont.Weight.regular, .light] {
            for size in [6, 12, 13.2, 15.6, 31.2] as [CGFloat] {
                let open = KeyLegend.outline("\u{2423}", size: size, weight: weight).boundingRect
                let option = KeyLegend.outline("\u{2325}", size: size, weight: weight).boundingRect
                let what = "at \(size) weight \(weight.rawValue)"
                expect(option.width > 0, "the option sign has no width \(what)")
                let ratio = open.width / option.width
                expect(ratio >= 0.85 && ratio <= 1.15, "the open box is \(open.width) wide, the option sign \(option.width): \(ratio) \(what)")
                expect(abs(open.midX) < 0.01 && abs(open.midY) < 0.01, "the open box is centred at (\(open.midX), \(open.midY)) \(what)")
                expect(open.height > 0, "the open box is \(open.height) high \(what)")
                let own = fallbackBox(size: size, weight: weight)
                if own.width > 0, open.width > 0 {
                    let aspect = open.height / open.width
                    let wanted = own.height / own.width
                    expect(abs(aspect / wanted - 1) <= 0.02, "the open box aspect is \(aspect), the font's own \(wanted) \(what)")
                } else {
                    expect(false, "no fallback glyph \(what)")
                }
            }
        }
    }
    print(failures == 0 ? "WIDTH PASS" : "WIDTH FAIL \(failures)")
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
            for text in ["\u{2325}", "~", "J", "E", "1"] {
                for size in [6, 12, 31.2] as [CGFloat] {
                    let path = KeyLegend.outline(text, size: size, weight: weight)
                    expect(!path.isEmpty, "\(text) at \(size) is empty")
                    expect(path == reference(text, size: size, weight: weight), "\(text) at \(size) weight \(weight.rawValue) isn't drawn as before")
                }
            }
        }
    }
    print(failures == 0 ? "UNCHANGED PASS" : "UNCHANGED FAIL \(failures)")
    exit(failures == 0 ? 0 : 1)
    """#
}
