import AllInOneIMECore
import AppKit
import CoreText
import Foundation
import SwiftUI
import Testing

@testable import AllInOneIMEMac

struct ChordInlineTextRunsAcceptanceTests {
    typealias Run = ChordInlineText.Run

    @Test func aSpaceChordIsDrawnAsAnOpenBoxAndTheRestStaysText() {
        #expect(ChordInlineText.runs("Press ⌥␣ anywhere to open the command panel.")
                == [.text("Press ⌥"), .openBox, .text(" anywhere to open the command panel.")])
        #expect(ChordInlineText.runs("在任意位置按 ⌥␣，打开命令面板。") == [.text("在任意位置按 ⌥"), .openBox, .gap, .text("，打开命令面板。")])
        #expect(ChordInlineText.runs("试试 ⌥␣。") == [.text("试试 ⌥"), .openBox, .gap, .text("。")])
        #expect(ChordInlineText.runs("⌥␣ は Raycast が使用中。") == [.text("⌥"), .openBox, .text(" は Raycast が使用中。")])
        #expect(ChordInlineText.runs("x⌘␣y") == [.text("x"), .gap, .text("⌘"), .openBox, .gap, .text("y")])
    }

    @Test func textWithoutAnOpenBoxIsOneRunAndNothingIsNothing() {
        #expect(ChordInlineText.runs("⌘J is a menu shortcut.") == [.text("⌘J is a menu shortcut.")])
        #expect(ChordInlineText.runs("") == [])
    }

    @Test func aBareOpenBoxAtTheEdgesHasNoGap() {
        #expect(ChordInlineText.runs("␣") == [.openBox])
        #expect(ChordInlineText.runs("⌥␣") == [.text("⌥"), .openBox])
        #expect(ChordInlineText.runs("⌘␣。") == [.text("⌘"), .openBox, .gap, .text("。")])
        #expect(ChordInlineText.runs("按⌥␣") == [.text("按"), .gap, .text("⌥"), .openBox])
    }

    @Test func aGapGoesNextToACharacterThatIsNotWhitespaceAndNeverNextToASpace() {
        #expect(ChordInlineText.runs("a ⌃␣ b") == [.text("a ⌃"), .openBox, .text(" b")])
        #expect(ChordInlineText.runs("Pick ⌘␣.") == [.text("Pick ⌘"), .openBox, .gap, .text(".")])
    }

    @Test func eachOpenBoxOfSeveralChordsIsItsOwnRun() {
        let runs = ChordInlineText.runs("⌥␣ or ⌘␣")
        #expect(runs.filter { $0 == .openBox }.count == 2, "\(runs)")
        #expect(runs == [.text("⌥"), .openBox, .text(" or ⌘"), .openBox], "\(runs)")
    }

    @Test func theRunsKeepEveryCharacterOfTheSentence() {
        let sentences = ["Raycast uses ⌥␣. At line start, ~ still works.", "聚焦占用了 ⌘␣，魔法键现在不能用。请点「更换」。", "⌃⌥␣x"]
        for sentence in sentences {
            let rebuilt = ChordInlineText.runs(sentence).map { run -> String in
                switch run {
                case let .text(text): return text
                case .openBox: return "␣"
                case .gap: return ""
                }
            }.joined()
            #expect(rebuilt == sentence, "\(sentence) -> \(rebuilt)")
        }
    }
}

@MainActor
struct ChordInlineTextAcceptanceTests {
    static func ink(_ text: String, size: CGFloat) -> CGRect {
        let base = NSFont.systemFont(ofSize: size)
        let font = CTFontCreateForString(base as CTFont, text as CFString, CFRange(location: 0, length: text.utf16.count))
        var characters = Array(text.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        guard CTFontGetGlyphsForCharacters(font, &characters, &glyphs, characters.count), let outline = CTFontCreatePathForGlyph(font, glyphs[0], nil) else {
            return .zero
        }
        return outline.boundingBoxOfPath
    }

    @Test func theOpenBoxIsDrawnInTheMediumWeight() {
        #expect(ChordInlineText.openBoxWeight == .medium)
    }

    @Test(arguments: [11, 12, 13] as [CGFloat])
    func theOpenBoxIsAsWideAsTheOptionSignWhateverTheFontSize(_ size: CGFloat) {
        let option = Self.ink("⌥", size: size)
        let box = ChordInlineText.openBoxSize(fontSize: size)
        #expect(option.width > 0, "no ⌥ glyph at \(size)")
        #expect(abs(box.width - option.width) <= 0.5, "the box is \(box.width) wide, ⌥ \(option.width) at \(size)")
        #expect(box.height > 0 && box.height < box.width, "\(box)")
    }

    @Test(arguments: [11, 12, 13] as [CGFloat])
    func theBoxIsNoTallerThanTheTextAndSitsOnTheLine(_ size: CGFloat) {
        let box = ChordInlineText.openBoxSize(fontSize: size)
        let offset = ChordInlineText.openBoxBaselineOffset(fontSize: size)
        #expect(box.height <= size, "the box is \(box.height) high at \(size)")
        #expect(offset.isFinite && abs(offset) <= size, "offset \(offset)")
    }

    @Test(arguments: [11, 12, 13] as [CGFloat])
    func theGapIsAboutTwoPoints(_ size: CGFloat) {
        let gap = ChordInlineText.gapWidth(fontSize: size)
        #expect(gap >= 1.5 && gap <= 2.5, "the gap is \(gap) at \(size)")
    }

    static func bitmap(_ text: Text, size: CGFloat, width: CGFloat = 80, height: CGFloat = 30) -> NSBitmapImageRep? {
        let view = text.font(.system(size: size)).foregroundStyle(Color.black).fixedSize()
            .frame(width: width, height: height, alignment: .topLeading).background(Color.white).environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 4
        return renderer.cgImage.map { NSBitmapImageRep(cgImage: $0) }
    }

    struct Ink {
        var minX = Double.infinity, maxX = -Double.infinity, minY = Double.infinity, maxY = -Double.infinity
        var isEmpty: Bool { minX > maxX }
        var width: Double { maxX - minX }
        mutating func add(_ x: Int, _ y: Int, scale: Double) {
            minX = min(minX, Double(x) / scale)
            maxX = max(maxX, Double(x + 1) / scale)
            minY = min(minY, Double(y) / scale)
            maxY = max(maxY, Double(y + 1) / scale)
        }
    }

    static func inks(_ rep: NSBitmapImageRep, split: Double?) -> (left: Ink, right: Ink) {
        var left = Ink(), right = Ink()
        for y in 0..<rep.pixelsHigh {
            for x in 0..<rep.pixelsWide {
                guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), color.redComponent < 0.5 else { continue }
                if let split, Double(x) / 4 > split { right.add(x, y, scale: 4) } else { left.add(x, y, scale: 4) }
            }
        }
        return (left, right)
    }

    @Test func theRenderedOpenBoxIsAsWideAsTheOptionSignAndSitsOnItsBottom() throws {
        let alone = try #require(Self.bitmap(Text("⌥"), size: 12))
        let option = Self.inks(alone, split: nil).left
        let both = try #require(Self.bitmap(ChordInlineText.text("⌥␣", fontSize: 12), size: 12))
        let (left, right) = Self.inks(both, split: option.maxX + 0.05)
        #expect(!option.isEmpty && !right.isEmpty, "no ink: ⌥ \(option), box \(right)")
        #expect(abs(right.width - option.width) <= 0.1 * option.width, "the box is \(right.width) wide, ⌥ \(option.width)")
        #expect(abs(right.maxY - left.maxY) <= 0.75, "the box's ink bottom is \(right.maxY), ⌥'s \(left.maxY)")
    }

    @Test func aSentenceWithAnOpenBoxIsNotTallerThanPlainText() throws {
        let boxed = NSHostingView(rootView: ChordInlineText.text("Raycast uses ⌥␣.", fontSize: 12).font(.system(size: 12)).fixedSize())
        let plain = NSHostingView(rootView: Text("Raycast uses ⌥.").font(.system(size: 12)).fixedSize())
        let (first, second) = (boxed.fittingSize.height, plain.fittingSize.height)
        #expect(second > 0 && abs(first - second) <= 0.5, "\(first) against \(second)")
    }

    @Test(arguments: [11, 12, 13] as [CGFloat])
    func theDrawnGapIsTheGapWidth(_ size: CGFloat) throws {
        let withGap = try #require(Self.bitmap(ChordInlineText.text("⌥␣。", fontSize: size), size: size))
        let without = try #require(Self.bitmap(ChordInlineText.text("⌥␣", fontSize: size) + Text("。"), size: size))
        let (_, first) = Self.inks(withGap, split: 0)
        let (_, second) = Self.inks(without, split: 0)
        let drawn = first.maxX - second.maxX
        let wanted = ChordInlineText.gapWidth(fontSize: size)
        #expect(abs(drawn - wanted) <= 0.75, "the gap is drawn \(drawn) wide, gapWidth is \(wanted) at \(size)")
    }

    @Test func theSpokenSentenceSaysTheSpaceWordOfTheLanguage() {
        MagicKeyCoreCatalogSupport.withCatalog {
            #expect(ChordInlineText.spoken("Press ⌥␣ anywhere to open the command panel.", language: "en") == "Press ⌥Space anywhere to open the command panel.")
            #expect(ChordInlineText.spoken("在任意位置按 ⌥␣，打开命令面板。", language: "zh-Hans") == "在任意位置按 ⌥空格，打开命令面板。")
            #expect(ChordInlineText.spoken("Drücke ⌥␣ überall.", language: "de") == "Drücke ⌥Leertaste überall.")
            #expect(ChordInlineText.spoken("⌥␣ は Raycast が使用中。", language: "ja") == "⌥スペース は Raycast が使用中。")
            #expect(ChordInlineText.spoken("⌘J is a menu shortcut.", language: "en") == "⌘J is a menu shortcut.")
            #expect(ChordInlineText.spoken("", language: "en") == "")
        }
    }

    @Test func everyOpenBoxOfASentenceIsSpoken() {
        let spoken = ChordInlineText.spoken("⌥␣ or ⌘␣", language: "en")
        #expect(spoken == "⌥Space or ⌘Space", "\(spoken)")
        #expect(!spoken.contains("␣"))
    }
}
