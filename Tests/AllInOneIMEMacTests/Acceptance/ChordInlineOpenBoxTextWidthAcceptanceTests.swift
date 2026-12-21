import AppKit
import Foundation
import Testing

@testable import AllInOneIMEMac

@MainActor
struct ChordInlineOpenBoxTextWidthAcceptanceTests {
    nonisolated static let sizes: [CGFloat] = [11, 12, 13, 13.2, 15.6]

    @Test(arguments: ChordInlineOpenBoxTextWidthAcceptanceTests.sizes)
    func theOpenBoxInsideTextIsExactlyAsWideAsOptionsInk(_ size: CGFloat) throws {
        let option = try #require(OpenBoxGlyphGeometryAcceptanceTests.option(size, .regular), "no ⌥ glyph at \(size)")
        let box = ChordInlineText.openBoxSize(fontSize: size)
        #expect(abs(box.width - option.box.width) <= 0.1, "the box in text is \(box.width) wide, ⌥'s ink \(option.box.width) at \(size) pt")
        #expect(abs(box.height - 0.45 * option.box.height) <= 0.1, "the box in text is \(box.height) high at \(size) pt")
    }

    @Test(arguments: ChordInlineOpenBoxTextWidthAcceptanceTests.sizes)
    func theAttachmentOfTheAttributedTextIsAsWideAsTheBoxPlusItsGapStripAndNotWider(_ size: CGFloat) throws {
        let metrics = OpenBoxGlyph.metrics(size: size, weight: .regular)
        let text = ChordInlineText.attributed("⌥␣", font: .systemFont(ofSize: size), color: .black)
        var attachment: NSTextAttachment?
        text.enumerateAttribute(.attachment, in: NSRange(location: 0, length: text.length)) { value, _, _ in
            if let found = value as? NSTextAttachment { attachment = found }
        }
        let bounds = try #require(attachment?.bounds, "no attachment for the open box at \(size) pt")
        let strip = max(0, ChordInlineText.keyGap - metrics.optionRightBearing)
        #expect(bounds.width <= metrics.width + strip + 0.01, "the attachment is \(bounds.width) wide, the box \(metrics.width) and the strip \(strip) at \(size) pt")
        #expect(abs(metrics.stroke - max(OpenBoxGlyph.optionStem(size: size, weight: .regular), 1.5)) <= 0.01, "stroke \(metrics.stroke) at \(size) pt")
    }
}
