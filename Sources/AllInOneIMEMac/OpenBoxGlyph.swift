import AllInOneIMECore
import AppKit
import CoreText

public enum OpenBoxGlyph {
    public struct Metrics: Equatable, Sendable {
        public var width: CGFloat
        public var height: CGFloat
        public var stroke: CGFloat
        public var optionHeight: CGFloat
        public var optionBottom: CGFloat
        public var optionRightBearing: CGFloat
        public var optionAdvance: CGFloat

        public static let empty = Metrics(
            width: 0, height: 0, stroke: 0, optionHeight: 0, optionBottom: 0, optionRightBearing: 0,
            optionAdvance: 0)
    }

    public static let heightRatio: CGFloat = 0.45

    private static let stemSample: CGFloat = 0.88
    private static let stemStep: CGFloat = 0.004

    private struct Option {
        var path: CGPath
        var box: CGRect
        var advance: CGFloat
    }

    private struct Request: Hashable, Sendable {
        var size: CGFloat
        var weight: CGFloat
    }

    private static let remembered = Locked<[Request: Metrics]>(initialState: [:])

    public static let minimumStroke: CGFloat = 1.5
    public static let keycapWidthFactor: CGFloat = 1.5

    public static func optionStem(size: CGFloat, weight: NSFont.Weight) -> CGFloat {
        option(size: size, weight: weight).map(stem) ?? 0
    }

    public static func metrics(size: CGFloat, weight: NSFont.Weight) -> Metrics {
        let request = Request(size: size, weight: weight.rawValue)
        if let known = remembered.withLock({ $0[request] }) { return known }
        let built = build(size: size, weight: weight)
        remembered.withLock { $0[request] = built }
        return built
    }

    public static func path(_ metrics: Metrics) -> CGPath {
        let (width, height, stroke) = (metrics.width, metrics.height, metrics.stroke)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: height))
        for (x, y) in [
            (0, 0), (width, 0), (width, height), (width - stroke, height), (width - stroke, stroke), (stroke, stroke), (stroke, height),
        ] {
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.closeSubpath()
        return path
    }

    private static func build(size: CGFloat, weight: NSFont.Weight) -> Metrics {
        guard let option = option(size: size, weight: weight), option.box.width > 0, option.box.height > 0 else { return .empty }
        return Metrics(
            width: option.box.width, height: heightRatio * option.box.height,
            stroke: max(stem(option), minimumStroke), optionHeight: option.box.height,
            optionBottom: option.box.minY, optionRightBearing: option.advance - option.box.maxX,
            optionAdvance: option.advance)
    }

    private static func option(size: CGFloat, weight: NSFont.Weight) -> Option? {
        let font = NSFont.systemFont(ofSize: size, weight: weight) as CTFont
        var characters: [UniChar] = [0x2325]
        var glyphs = [CGGlyph](repeating: 0, count: 1)
        guard CTFontGetGlyphsForCharacters(font, &characters, &glyphs, 1), let path = CTFontCreatePathForGlyph(font, glyphs[0], nil) else {
            return nil
        }
        var advances = [CGSize](repeating: .zero, count: 1)
        CTFontGetAdvancesForGlyphs(font, .horizontal, glyphs, &advances, 1)
        return Option(path: path, box: path.boundingBoxOfPath, advance: advances[0].width)
    }

    private static func stem(_ option: Option) -> CGFloat {
        let x = option.box.minX + stemSample * option.box.width
        var longest: CGFloat = 0
        var run: CGFloat = 0
        var y = option.box.minY
        while y <= option.box.maxY {
            run = option.path.contains(CGPoint(x: x, y: y)) ? run + stemStep : 0
            longest = max(longest, run)
            y += stemStep
        }
        return longest
    }
}
