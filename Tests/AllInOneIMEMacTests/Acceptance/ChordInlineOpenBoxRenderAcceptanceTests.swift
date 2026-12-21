import AppKit
import Foundation
import SwiftUI
import Testing

@testable import AllInOneIMEMac

@MainActor
struct ChordInlineOpenBoxRenderAcceptanceTests {
    typealias Support = ChordInlineRenderSupport

    static let sizes: [CGFloat] = [12, 13]

    @Test(arguments: [12, 13] as [CGFloat], [false, true])
    func theRenderedBoxIsAsWideAsOptionAndAboutHalfAsHighAsItAndSitsOnItsBottom(_ size: CGFloat, _ dark: Bool) throws {
        let option = try #require(Support.optionInk(size: size, dark: dark))
        let both = try #require(Support.bitmap(ChordInlineText.text("⌥␣", fontSize: size), size: size, dark: dark))
        let (left, right) = Support.inks(both, dark: dark, split: option.maxX + 0.05)
        let what = "at \(size) pt, dark: \(dark)"
        #expect(!option.isEmpty && !right.isEmpty, "no ink: ⌥ \(option), box \(right) \(what)")
        #expect(abs(right.width - option.width) <= 0.1 * option.width, "the box is \(right.width) pt wide, ⌥ \(option.width) \(what)")
        let wanted = OpenBoxGlyph.heightRatio * option.height
        #expect(abs(right.height - wanted) <= 0.15 * wanted, "the box is \(right.height) pt high, wanted \(wanted) (0.45 of ⌥'s \(option.height)) \(what)")
        #expect(abs(right.maxY - left.maxY) <= 0.5, "the box's ink bottom is \(right.maxY), ⌥'s \(left.maxY) \(what)")
    }

    @Test(arguments: [12, 13] as [CGFloat], [false, true])
    func theTwoKeysAreAboutTwoPointsApart(_ size: CGFloat, _ dark: Bool) throws {
        let option = try #require(Support.optionInk(size: size, dark: dark))
        let both = try #require(Support.bitmap(ChordInlineText.text("⌥␣", fontSize: size), size: size, dark: dark))
        let (_, right) = Support.inks(both, dark: dark, split: option.maxX + 0.05)
        let gap = right.minX - option.maxX
        #expect(ChordInlineText.keyGap == 2, "keyGap is \(ChordInlineText.keyGap)")
        #expect(gap >= 1.75 && gap <= 2.5, "the ink gap between ⌥ and the box is \(gap) pt at \(size) pt, dark: \(dark), wanted 1.75 to 2.5")
    }

    @Test(arguments: [false, true])
    func theLeftSideOfTheBoxIsAtLeastOneAndAThirdPointsThickAtThirteenPoints(_ dark: Bool) throws {
        let option = try #require(Support.optionInk(size: 13, dark: dark))
        let both = try #require(Support.bitmap(ChordInlineText.text("⌥␣", fontSize: 13), size: 13, dark: dark))
        let (_, right) = Support.inks(both, dark: dark, split: option.maxX + 0.05)
        try #require(!right.isEmpty, "no ink right of ⌥")
        let row = Int(((right.minY + right.maxY) / 2 * Support.scale).rounded(.down))
        var x = Int((right.minX * Support.scale).rounded(.down))
        var sum = 0.0
        while x < both.pixelsWide, Support.coverage(both, x, row, dark: dark) > 0.02 {
            sum += Support.coverage(both, x, row, dark: dark)
            x += 1
        }
        let stroke = sum / Support.scale
        #expect(stroke >= 1.35, "the box's left side is \(stroke) pt thick at 13 pt, dark: \(dark), wanted at least 1.35")
    }

    @Test(arguments: [false, true])
    func theBoxTakesTheTextColour(_ dark: Bool) throws {
        let colour = dark ? Color(red: 0, green: 1, blue: 0) : Color(red: 1, green: 0, blue: 0)
        let option = try #require(Support.optionInk(size: 13, dark: dark))
        let both = try #require(Support.bitmap(ChordInlineText.text("⌥␣", fontSize: 13), size: 13, dark: dark, foreground: colour))
        let (_, right) = Support.inks(both, dark: dark, split: option.maxX + 0.05)
        try #require(!right.isEmpty, "no ink right of ⌥")
        let x = Int(((right.minX + 0.7) * Support.scale).rounded(.down))
        let y = Int(((right.minY + right.maxY) / 2 * Support.scale).rounded(.down))
        let pixel = try #require(both.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
        let found = [pixel.redComponent, pixel.greenComponent, pixel.blueComponent].map { Double($0) }
        let wanted: [Double] = dark ? [0, 1, 0] : [1, 0, 0]
        #expect(zip(found, wanted).allSatisfy { abs($0 - $1) <= 0.2 }, "the box's pixel is \(found), the text colour \(wanted), dark: \(dark)")
    }

    @Test func theBoxOfAThirteenPointLineIsNoTallerThanPlainText() {
        let boxed = NSHostingView(rootView: ChordInlineText.text("Raycast uses ⌥␣.", fontSize: 13).font(.system(size: 13)).fixedSize())
        let plain = NSHostingView(rootView: Text("Raycast uses ⌥.").font(.system(size: 13)).fixedSize())
        #expect(plain.fittingSize.height > 0 && abs(boxed.fittingSize.height - plain.fittingSize.height) <= 0.5,
                "\(boxed.fittingSize.height) against \(plain.fittingSize.height)")
    }

    @Test func theImageHasALeadingStripSoTheKeysAreApart() {
        for size in [11, 12, 13, 15.6] as [CGFloat] {
            let metrics = OpenBoxGlyph.metrics(size: size, weight: .regular)
            let strip = max(0, ChordInlineText.keyGap - metrics.optionRightBearing)
            #expect(strip >= 0 && strip <= ChordInlineText.keyGap, "strip \(strip) at \(size)")
            let box = ChordInlineText.openBoxSize(fontSize: size)
            #expect(abs(box.width - metrics.width) <= 1e-6 && abs(box.height - metrics.height) <= 1e-6, "\(box) against \(metrics) at \(size)")
            let offset = ChordInlineText.openBoxBaselineOffset(fontSize: size)
            #expect(abs(offset - (metrics.optionBottom * 4).rounded() / 4) <= 1e-6, "offset \(offset), option bottom \(metrics.optionBottom) at \(size)")
        }
    }

    @Test func noFontGlyphIsLeftInTheSource() throws {
        let source = try InputMenuWritesTests.source("../AllInOneIMEMac/ChordInlineText.swift")
        for gone in ["inkPath", "openBoxWeight"] {
            #expect(!source.contains(gone), "ChordInlineText.swift still has \(gone)")
        }
        #expect(source.contains("OpenBoxGlyph.metrics(") && source.contains("OpenBoxGlyph.path("), "ChordInlineText.swift does not draw OpenBoxGlyph")
        #expect(source.contains("keyGap"), "no keyGap")
    }
}
