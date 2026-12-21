import AllInOneIMECore
import AppKit
import SwiftUI

public enum ChordInlineText {
    public enum Run: Equatable, Sendable {
        case text(String)
        case openBox
        case gap
    }

    public static let openBoxWeight = NSFont.Weight.medium

    private static let openBox: Character = "\u{2423}"
    private static let modifierSymbols: Set<Character> = ["⌃", "⌥", "⇧", "⌘"]

    public static func runs(_ sentence: String) -> [Run] {
        let characters = Array(sentence)
        var runs: [Run] = []
        var cursor = 0
        func add(_ run: Run) {
            if case let .text(text) = run, text.isEmpty { return }
            if run == .gap, runs.last == .gap { return }
            runs.append(run)
        }
        for index in characters.indices where characters[index] == openBox {
            var start = index
            while start > cursor, modifierSymbols.contains(characters[start - 1]) { start -= 1 }
            let gapBefore = start > 0 && !characters[start - 1].isWhitespace
            let modifiers = String(characters[start..<index])
            if gapBefore {
                add(.text(String(characters[cursor..<start])))
                add(.gap)
                add(.text(modifiers))
            } else {
                add(.text(String(characters[cursor..<start]) + modifiers))
            }
            add(.openBox)
            if index + 1 < characters.count, !characters[index + 1].isWhitespace { add(.gap) }
            cursor = index + 1
        }
        add(.text(String(characters[cursor...])))
        return runs
    }

    public static func openBoxSize(fontSize: CGFloat) -> CGSize {
        openBoxMetrics(fontSize: fontSize).size
    }

    public static func openBoxBaselineOffset(fontSize: CGFloat) -> CGFloat {
        openBoxMetrics(fontSize: fontSize).offset
    }

    public static func gapWidth(fontSize: CGFloat) -> CGFloat { 2 }

    public static func spoken(_ sentence: String, language: String) -> String {
        let space = KeyShortcut(keyCode: 0x31, modifiers: [], name: "")
        return sentence.replacingOccurrences(of: String(openBox), with: MagicChord.spokenName(space, language: language))
    }

    public static func text(_ sentence: String, fontSize: CGFloat) -> Text {
        let metrics = openBoxMetrics(fontSize: fontSize)
        return runs(sentence).reduce(Text(verbatim: "")) { text, run in
            switch run {
            case let .text(string): return text + Text(verbatim: string)
            case .openBox where metrics.size == .zero: return text + Text(verbatim: String(openBox))
            case .openBox: return text + Text(Image(nsImage: metrics.image)).font(.system(size: fontSize)).baselineOffset(metrics.offset)
            case .gap: return text + Text(Image(nsImage: gapImage(fontSize: fontSize))).font(.system(size: fontSize))
            }
        }
    }

    private static func gapImage(fontSize: CGFloat) -> NSImage {
        NSImage(size: CGSize(width: gapWidth(fontSize: fontSize), height: 1), flipped: false) { _ in true }
    }

    private struct OpenBox {
        var image: NSImage
        var size: CGSize
        var offset: CGFloat
    }

    private static func inkPath(_ text: String, font base: NSFont) -> CGPath? {
        let utf16 = Array(text.utf16)
        let font = CTFontCreateForString(base as CTFont, text as CFString, CFRange(location: 0, length: utf16.count))
        var glyphs = [CGGlyph](repeating: 0, count: utf16.count)
        guard CTFontGetGlyphsForCharacters(font, utf16, &glyphs, utf16.count), let glyph = glyphs.first else { return nil }
        return CTFontCreatePathForGlyph(font, glyph, nil)
    }

    private static func openBoxMetrics(fontSize: CGFloat) -> OpenBox {
        let option = inkPath("\u{2325}", font: NSFont.systemFont(ofSize: fontSize))?.boundingBoxOfPath ?? .zero
        let glyph = inkPath(String(openBox), font: NSFont.systemFont(ofSize: fontSize, weight: openBoxWeight))
        let box = glyph?.boundingBoxOfPath ?? .zero
        guard let glyph, box.width > 0, box.height > 0, option.width > 0 else {
            return OpenBox(image: NSImage(size: .zero), size: .zero, offset: 0)
        }
        let factor = option.width / box.width
        let size = CGSize(width: option.width, height: box.height * factor)
        let image = NSImage(size: size, flipped: false) { _ in
            var transform = CGAffineTransform(scaleX: factor, y: factor).translatedBy(x: -box.minX, y: -box.minY)
            guard let scaled = glyph.copy(using: &transform), let context = NSGraphicsContext.current?.cgContext else { return false }
            context.addPath(scaled)
            context.setFillColor(NSColor.black.cgColor)
            context.fillPath()
            return true
        }
        image.isTemplate = true
        return OpenBox(image: image, size: size, offset: (option.minY * 4).rounded() / 4)
    }
}
