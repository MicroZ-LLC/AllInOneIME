import AllInOneIMETestSupport
import Foundation
import Testing

struct KeyCapOpenBoxWidthAcceptanceTests {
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
