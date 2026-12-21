import AppKit
import CoreText
import SwiftUI

@MainActor
enum ChordInlineRenderSupport {
    nonisolated static let scale = 4.0

    struct Ink {
        var minX = Double.infinity, maxX = -Double.infinity, minY = Double.infinity, maxY = -Double.infinity
        var isEmpty: Bool { minX > maxX }
        var width: Double { maxX - minX }
        var height: Double { maxY - minY }
        mutating func add(_ x: Int, _ y: Int) {
            minX = min(minX, Double(x) / scale)
            maxX = max(maxX, Double(x + 1) / scale)
            minY = min(minY, Double(y) / scale)
            maxY = max(maxY, Double(y + 1) / scale)
        }
    }

    static func coverage(_ rep: NSBitmapImageRep, _ x: Int, _ y: Int, dark: Bool) -> Double {
        guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return 0 }
        let channels = [color.redComponent, color.greenComponent, color.blueComponent].map { Double($0) }
        return dark ? (channels.max() ?? 0) : 1 - (channels.min() ?? 1)
    }

    static func bitmap(_ text: Text, size: CGFloat, dark: Bool, foreground: Color? = nil, width: CGFloat = 260, height: CGFloat = 30) -> NSBitmapImageRep? {
        let ink = foreground ?? (dark ? Color.white : Color.black)
        let view = text.font(.system(size: size)).foregroundStyle(ink).fixedSize()
            .frame(width: width, height: height, alignment: .topLeading).background(dark ? Color.black : Color.white)
            .environment(\.colorScheme, dark ? .dark : .light)
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        return renderer.cgImage.map { NSBitmapImageRep(cgImage: $0) }
    }

    static func attributedBitmap(_ text: NSAttributedString, dark: Bool, appearance: NSAppearance.Name? = nil, size: NSSize = NSSize(width: 260, height: 30)) -> NSBitmapImageRep? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = size
        guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        let draw = {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            (dark ? NSColor.black : NSColor.white).setFill()
            NSRect(origin: .zero, size: size).fill()
            text.draw(at: NSPoint(x: 4, y: 8))
            NSGraphicsContext.restoreGraphicsState()
        }
        if let appearance, let named = NSAppearance(named: appearance) { named.performAsCurrentDrawingAppearance(draw) } else { draw() }
        return rep
    }

    static func inks(_ rep: NSBitmapImageRep, dark: Bool, split: Double?) -> (left: Ink, right: Ink) {
        var left = Ink(), right = Ink()
        for y in 0..<rep.pixelsHigh {
            for x in 0..<rep.pixelsWide where coverage(rep, x, y, dark: dark) >= 0.5 {
                if let split, Double(x) / scale > split { right.add(x, y) } else { left.add(x, y) }
            }
        }
        return (left, right)
    }

    static func clusters(_ rep: NSBitmapImageRep, dark: Bool) -> [(minX: Double, maxX: Double)] {
        var inked = [Bool](repeating: false, count: rep.pixelsWide)
        for x in 0..<rep.pixelsWide {
            inked[x] = (0..<rep.pixelsHigh).contains { coverage(rep, x, $0, dark: dark) >= 0.5 }
        }
        var found: [(minX: Double, maxX: Double)] = []
        var start: Int?
        for x in 0...rep.pixelsWide {
            let on = x < rep.pixelsWide && inked[x]
            if on, start == nil { start = x }
            if !on, let begin = start {
                found.append((Double(begin) / scale, Double(x) / scale))
                start = nil
            }
        }
        return found
    }

    static func optionInk(size: CGFloat, dark: Bool) -> Ink? {
        guard let alone = bitmap(Text("⌥"), size: size, dark: dark) else { return nil }
        return inks(alone, dark: dark, split: nil).left
    }

    static func ink(_ text: String, size: CGFloat) -> CGRect {
        let base = NSFont.systemFont(ofSize: size)
        let font = CTFontCreateForString(base as CTFont, text as CFString, CFRange(location: 0, length: text.utf16.count))
        var characters = Array(text.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        guard CTFontGetGlyphsForCharacters(font, &characters, &glyphs, characters.count),
              let outline = CTFontCreatePathForGlyph(font, glyphs[0], nil) else { return .zero }
        return outline.boundingBoxOfPath
    }

    static func idealWidth(_ sentence: String, fontSize: CGFloat) -> CGFloat {
        let view = ChordInlineText.text(sentence, fontSize: fontSize).font(.system(size: fontSize)).fixedSize()
        return NSHostingView(rootView: view).fittingSize.width
    }
}
