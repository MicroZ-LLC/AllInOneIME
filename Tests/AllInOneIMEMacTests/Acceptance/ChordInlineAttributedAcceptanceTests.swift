import AppKit
import Foundation
import SwiftUI
import Testing

@testable import AllInOneIMEMac

@MainActor
struct ChordInlineAttributedAcceptanceTests {
    typealias Support = ChordInlineRenderSupport

    static let font = NSFont.systemFont(ofSize: 12)

    static func attachments(_ text: NSAttributedString) -> [(index: Int, attachment: NSTextAttachment)] {
        var found: [(Int, NSTextAttachment)] = []
        text.enumerateAttribute(.attachment, in: NSRange(location: 0, length: text.length)) { value, range, _ in
            if let attachment = value as? NSTextAttachment { found.append((range.location, attachment)) }
        }
        return found
    }

    @Test func eachOpenBoxIsOneAttachmentCharacterAndEveryOtherCharacterIsKept() {
        let sentences = ["Press ⌥␣ anywhere", "⌥␣ or ⌘␣", "在任意位置按 ⌥␣，打开命令面板。", "Space picks · ⌥␣ for commands", "no box here", ""]
        for sentence in sentences {
            let text = ChordInlineText.attributed(sentence, font: Self.font, color: .black)
            let wanted = sentence.replacingOccurrences(of: "\u{2423}", with: "\u{FFFC}")
            #expect(text.string == wanted, "\"\(text.string)\" against \"\(wanted)\"")
            #expect(!text.string.contains("\u{2423}"), "a ␣ is left in \"\(text.string)\"")
            let boxes = sentence.filter { $0 == "\u{2423}" }.count
            #expect(Self.attachments(text).count == boxes, "\(Self.attachments(text).count) attachments for \(boxes) boxes in \"\(sentence)\"")
        }
    }

    @Test(arguments: [11, 12, 13] as [CGFloat])
    func theAttachmentBoundsAreTheStripPlusTheBoxAtTheBaselineOffset(_ size: CGFloat) throws {
        let font = NSFont.systemFont(ofSize: size)
        let text = ChordInlineText.attributed("Press ⌥␣ now", font: font, color: .black)
        let attachment = try #require(Self.attachments(text).first?.attachment)
        let metrics = OpenBoxGlyph.metrics(size: size, weight: .regular)
        let strip = max(0, ChordInlineText.keyGap - metrics.optionRightBearing)
        let wanted = CGRect(x: 0, y: ChordInlineText.openBoxBaselineOffset(fontSize: size), width: strip + metrics.width, height: metrics.height)
        let found = attachment.bounds
        #expect(abs(found.minX - wanted.minX) <= 1e-6 && abs(found.minY - wanted.minY) <= 1e-6, "bounds origin \(found.origin), wanted \(wanted.origin) at \(size)")
        #expect(abs(found.width - wanted.width) <= 1e-6 && abs(found.height - wanted.height) <= 1e-6, "bounds size \(found.size), wanted \(wanted.size) at \(size)")
    }

    @Test func textRunsCarryTheFontAndTheColour() throws {
        let color = NSColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1)
        let text = ChordInlineText.attributed("Press ⌥␣ now", font: Self.font, color: color)
        #expect(text.attribute(.font, at: 0, effectiveRange: nil) as? NSFont == Self.font)
        #expect(text.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == color)
        let last = text.length - 1
        #expect(text.attribute(.font, at: last, effectiveRange: nil) as? NSFont == Self.font)
        #expect(text.attribute(.foregroundColor, at: last, effectiveRange: nil) as? NSColor == color)
    }

    @Test func aGapIsAKernOnTheCharacterBeforeIt() throws {
        let gap = ChordInlineText.gapWidth(fontSize: 12)
        let after = ChordInlineText.attributed("⌥␣，", font: Self.font, color: .black)
        #expect(after.string == "⌥\u{FFFC}，", "\(after.string)")
        #expect(after.attribute(.kern, at: 1, effectiveRange: nil) as? CGFloat == gap, "no kern on the box before the full stop")
        let before = ChordInlineText.attributed("按⌥␣", font: Self.font, color: .black)
        #expect(before.attribute(.kern, at: 0, effectiveRange: nil) as? CGFloat == gap, "no kern on the character before the modifier")
        let both = ChordInlineText.attributed("x⌘␣y", font: Self.font, color: .black)
        #expect(both.attribute(.kern, at: 0, effectiveRange: nil) as? CGFloat == gap)
        #expect(both.attribute(.kern, at: 2, effectiveRange: nil) as? CGFloat == gap)
        #expect(both.attribute(.kern, at: 3, effectiveRange: nil) == nil, "the last character got a kern")
    }

    @Test func noGapGoesBeforeAChordThatFollowsFullWidthPunctuationOfAClause() {
        let japanese = ChordInlineText.attributed("使います。⌥␣ を", font: Self.font, color: .black)
        #expect(japanese.string == "使います。⌥\u{FFFC} を", "\(japanese.string)")
        #expect(japanese.attribute(.kern, at: 3, effectiveRange: nil) == nil, "a kern sits on the 。")
    }

    @Test(arguments: [12, 13] as [CGFloat], [false, true])
    func theDrawnBoxIsAsWideAsOptionAndSitsOnItsBottom(_ size: CGFloat, _ dark: Bool) throws {
        let font = NSFont.systemFont(ofSize: size)
        let color: NSColor = dark ? .white : .black
        let aloneText = ChordInlineText.attributed("⌥", font: font, color: color)
        let alone = try #require(Support.attributedBitmap(aloneText, dark: dark))
        let option = Support.inks(alone, dark: dark, split: nil).left
        let both = try #require(Support.attributedBitmap(ChordInlineText.attributed("⌥␣", font: font, color: color), dark: dark))
        let (left, right) = Support.inks(both, dark: dark, split: option.maxX + 0.05)
        let what = "at \(size) pt, dark: \(dark)"
        #expect(!option.isEmpty && !right.isEmpty, "no ink: ⌥ \(option), box \(right) \(what)")
        #expect(abs(right.width - option.width) <= 0.1 * option.width, "the box is \(right.width) pt wide, ⌥ \(option.width) \(what)")
        #expect(abs(right.maxY - left.maxY) <= 0.5, "the box's ink bottom is \(right.maxY), ⌥'s \(left.maxY) \(what)")
        let gap = right.minX - option.maxX
        #expect(gap >= 1.75 && gap <= 2.5, "the ink gap is \(gap) pt \(what)")
    }

    @Test func theTextIsDrawnAtTheScaleItIsMeasuredAt() throws {
        let rep = try #require(Support.attributedBitmap(ChordInlineText.attributed("⌥", font: NSFont.systemFont(ofSize: 13), color: .black), dark: false))
        let ink = Support.inks(rep, dark: false, split: nil).left
        let wanted = Support.ink("⌥", size: 13)
        #expect(abs(ink.height - wanted.height) <= 1, "⌥ is \(ink.height) pt high in the bitmap, its outline \(wanted.height) pt at 13 pt")
        #expect(abs(ink.width - wanted.width) <= 1, "⌥ is \(ink.width) pt wide in the bitmap, its outline \(wanted.width) pt at 13 pt")
    }

    @Test func aDynamicColourIsResolvedWhenTheBoxIsDrawn() throws {
        let dynamic = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor.white : NSColor.black
        }
        let text = ChordInlineText.attributed("⌥␣", font: NSFont.systemFont(ofSize: 13), color: dynamic)
        for (dark, name) in [(false, NSAppearance.Name.aqua), (true, .darkAqua)] {
            let rep = try #require(Support.attributedBitmap(text, dark: dark, appearance: name))
            let ink = Support.inks(rep, dark: dark, split: nil).left
            try #require(!ink.isEmpty, "nothing is drawn under \(name.rawValue)")
            let x = Int(((ink.maxX - 0.3) * Support.scale).rounded(.down))
            let y = Int(((ink.maxY - 0.3) * Support.scale).rounded(.down))
            let coverage = Support.coverage(rep, x, y, dark: dark)
            #expect(coverage >= 0.8, "the bottom bar of the box is not drawn in the resolved colour under \(name.rawValue): coverage \(coverage)")
        }
    }

    @Test(arguments: [
        "Space picks · ⌥␣ for commands", "Press ⌥␣ to see every command", "Press ⌥␣ anywhere to open the command panel.",
        "按 ⌥␣，可以看到全部命令", "Raycast uses ⌥␣. At line start, ~ still works.", "⌥␣ は Raycast が使用中。", "Klicke „Ändern“ jetzt", "no chord here",
    ])
    func theWidthIsTheSwiftUIIdealWidthWithinTwoPoints(_ sentence: String) {
        let found = ChordInlineText.width(sentence, fontSize: 12)
        let wanted = Support.idealWidth(sentence, fontSize: 12)
        #expect(abs(found - wanted) <= 2, "\"\(sentence)\": width(_:fontSize:) is \(found) pt, the SwiftUI drawing \(wanted) pt")
        #expect(found == found.rounded(.up), "the width \(found) is not rounded up")
    }

    @Test func aSentenceWithABoxIsWiderThanOneWithoutItAndWidthGrowsWithTheFontSize() {
        let with = ChordInlineText.width("Press ⌥␣", fontSize: 12)
        let without = ChordInlineText.width("Press ⌥", fontSize: 12)
        #expect(with > without, "\(with) against \(without)")
        #expect(ChordInlineText.width("Press ⌥␣", fontSize: 13) > with)
    }
}
