import AppKit
import CoreText
import Foundation
import Testing

@testable import AllInOneIMEMac

@MainActor
struct OpenBoxGlyphGeometryAcceptanceTests {
    typealias Case = (size: CGFloat, weight: NSFont.Weight)

    nonisolated static let cases: [Case] = [(11, .regular), (12, .regular), (13, .regular), (13.2, .regular), (15.6, .regular), (31.2, .light)]

    struct Option {
        var path: CGPath
        var box: CGRect
        var advance: CGFloat
    }

    static func option(_ size: CGFloat, _ weight: NSFont.Weight) -> Option? {
        let font = NSFont.systemFont(ofSize: size, weight: weight) as CTFont
        var characters: [UniChar] = [0x2325]
        var glyphs = [CGGlyph](repeating: 0, count: 1)
        guard CTFontGetGlyphsForCharacters(font, &characters, &glyphs, 1), let path = CTFontCreatePathForGlyph(font, glyphs[0], nil) else { return nil }
        var advances = [CGSize](repeating: .zero, count: 1)
        CTFontGetAdvancesForGlyphs(font, .horizontal, glyphs, &advances, 1)
        return Option(path: path, box: path.boundingBoxOfPath, advance: advances[0].width)
    }

    static func stem(_ option: Option) -> Double {
        let x = option.box.minX + 0.88 * option.box.width
        var longest = 0.0, run = 0.0
        var y = option.box.minY
        while y <= option.box.maxY {
            if option.path.contains(CGPoint(x: x, y: y)) { run += 0.005 } else { run = 0 }
            longest = max(longest, run)
            y += 0.005
        }
        return longest
    }

    @Test func theConstantsAreTheSpecs() {
        #expect(OpenBoxGlyph.heightRatio == 0.45)
        #expect(abs(OpenBoxGlyph.minimumStroke(size: 13) - 1.5) <= 1e-9, "\(OpenBoxGlyph.minimumStroke(size: 13))")
        #expect(abs(OpenBoxGlyph.minimumStroke(size: 12) - 1.5 * 12 / 13) <= 1e-9)
        #expect(abs(OpenBoxGlyph.minimumStroke(size: 31.2) - 3.6) <= 1e-9)
    }

    @Test(arguments: OpenBoxGlyphGeometryAcceptanceTests.cases.indices)
    func theBoxIsAsWideAsOptionAndOfTheRatioOfItsHeight(_ index: Int) throws {
        let (size, weight) = Self.cases[index]
        let option = try #require(Self.option(size, weight), "no ⌥ glyph at \(size)")
        let metrics = OpenBoxGlyph.metrics(size: size, weight: weight)
        let what = "at \(size) pt, weight \(weight.rawValue)"
        #expect(abs(metrics.width - option.box.width) <= 0.1, "width \(metrics.width), ⌥'s ink width \(option.box.width) \(what)")
        #expect(abs(metrics.height - 0.45 * option.box.height) <= 0.1, "height \(metrics.height), 0.45 × ⌥'s ink height \(option.box.height) \(what)")
        #expect(abs(metrics.optionHeight - option.box.height) <= 0.01, "optionHeight \(metrics.optionHeight), ⌥'s ink height \(option.box.height) \(what)")
        #expect(abs(metrics.optionBottom - option.box.minY) <= 0.01, "optionBottom \(metrics.optionBottom), ⌥'s ink minY \(option.box.minY) \(what)")
        #expect(abs(metrics.optionRightBearing - (option.advance - option.box.maxX)) <= 0.01,
                "optionRightBearing \(metrics.optionRightBearing), wanted \(option.advance - option.box.maxX) \(what)")
    }

    @Test(arguments: OpenBoxGlyphGeometryAcceptanceTests.cases.indices)
    func theStemIsMeasuredFromOptionsOutlineAndTheStrokeIsTheLargerOfItAndTheFloor(_ index: Int) throws {
        let (size, weight) = Self.cases[index]
        let option = try #require(Self.option(size, weight))
        let measured = Self.stem(option)
        let stem = OpenBoxGlyph.optionStem(size: size, weight: weight)
        let what = "at \(size) pt, weight \(weight.rawValue)"
        #expect(abs(stem - measured) <= 0.05, "optionStem \(stem), measured from ⌥'s outline \(measured) \(what)")
        let stroke = OpenBoxGlyph.metrics(size: size, weight: weight).stroke
        let wanted = max(measured, 1.5 * size / 13)
        #expect(abs(stroke - wanted) <= 0.01, "stroke \(stroke), wanted max(\(measured), \(1.5 * size / 13)) = \(wanted) \(what)")
    }

    @Test func theStrokeIsAtLeastOneAndAHalfPointsAtThirteenPoints() {
        let stroke = OpenBoxGlyph.metrics(size: 13, weight: .regular).stroke
        #expect(stroke >= 1.5 - 0.01, "stroke \(stroke) at 13 pt")
    }

    @Test func theStemMatchesTheSpecsMeasurements() {
        let known: [(CGFloat, NSFont.Weight, Double)] = [(11, .regular, 0.876), (12, .regular, 0.956), (13, .regular, 1.035),
                                                         (15.6, .regular, 1.24), (31.2, .light, 1.88), (31.2, .regular, 2.48)]
        for (size, weight, wanted) in known {
            let stem = OpenBoxGlyph.optionStem(size: size, weight: weight)
            #expect(abs(stem - wanted) <= 0.05, "optionStem \(stem) at \(size) pt, weight \(weight.rawValue), the spec measured \(wanted)")
        }
    }

    @Test(arguments: OpenBoxGlyphGeometryAcceptanceTests.cases.indices)
    func theMetricsAreEquatableAndStable(_ index: Int) {
        let (size, weight) = Self.cases[index]
        #expect(OpenBoxGlyph.metrics(size: size, weight: weight) == OpenBoxGlyph.metrics(size: size, weight: weight))
    }

    @Test(arguments: OpenBoxGlyphGeometryAcceptanceTests.cases.indices)
    func thePathIsFilledOnTheBottomBarAndTheSidesAndEmptyInTheOpenMiddleAndAbove(_ index: Int) {
        let (size, weight) = Self.cases[index]
        let metrics = OpenBoxGlyph.metrics(size: size, weight: weight)
        let path = OpenBoxGlyph.path(metrics)
        let (width, height, stroke) = (metrics.width, metrics.height, metrics.stroke)
        let what = "at \(size) pt, weight \(weight.rawValue): \(metrics)"
        let box = path.boundingBoxOfPath
        #expect(abs(box.minX) <= 1e-6 && abs(box.minY) <= 1e-6 && abs(box.width - width) <= 1e-6 && abs(box.height - height) <= 1e-6,
                "the path's bounding box is \(box), wanted (0, 0, \(width), \(height)) \(what)")
        let filled: [(String, CGPoint)] = [
            ("bottom bar", CGPoint(x: width / 2, y: stroke / 2)), ("bottom bar, left end", CGPoint(x: stroke * 1.2, y: stroke / 2)),
            ("left side", CGPoint(x: stroke / 2, y: height / 2)), ("left side, top", CGPoint(x: stroke / 2, y: height - 0.05)),
            ("right side", CGPoint(x: width - stroke / 2, y: height / 2)), ("right side, top", CGPoint(x: width - stroke / 2, y: height - 0.05)),
        ]
        for (name, point) in filled { #expect(path.contains(point), "the \(name) \(point) is not filled \(what)") }
        let empty: [(String, CGPoint)] = [
            ("open middle", CGPoint(x: width / 2, y: stroke + (height - stroke) / 2)), ("open middle, top", CGPoint(x: width / 2, y: height - 0.05)),
            ("above the left side", CGPoint(x: stroke / 2, y: height + 0.5)), ("above the middle", CGPoint(x: width / 2, y: height + 0.5)),
            ("below", CGPoint(x: width / 2, y: -0.5)), ("left of it", CGPoint(x: -0.5, y: height / 2)), ("right of it", CGPoint(x: width + 0.5, y: height / 2)),
        ]
        for (name, point) in empty { #expect(!path.contains(point), "the \(name) \(point) is filled \(what)") }
    }

    @Test func thePathIsOneClosedPolygonOfEightCorners() {
        let path = OpenBoxGlyph.path(OpenBoxGlyph.metrics(size: 13, weight: .regular))
        var moves = 0, lines = 0, closes = 0, curves = 0
        var points: [CGPoint] = []
        path.applyWithBlock { pointer in
            let element = pointer.pointee
            switch element.type {
            case .moveToPoint: moves += 1; points.append(element.points[0])
            case .addLineToPoint: lines += 1; points.append(element.points[0])
            case .closeSubpath: closes += 1
            default: curves += 1
            }
        }
        #expect(moves == 1 && closes == 1 && curves == 0 && lines == 7, "moves \(moves), lines \(lines), closes \(closes), curves \(curves)")
        let metrics = OpenBoxGlyph.metrics(size: 13, weight: .regular)
        let wanted: [CGPoint] = [CGPoint(x: 0, y: metrics.height), CGPoint(x: 0, y: 0), CGPoint(x: metrics.width, y: 0),
                                 CGPoint(x: metrics.width, y: metrics.height), CGPoint(x: metrics.width - metrics.stroke, y: metrics.height),
                                 CGPoint(x: metrics.width - metrics.stroke, y: metrics.stroke), CGPoint(x: metrics.stroke, y: metrics.stroke),
                                 CGPoint(x: metrics.stroke, y: metrics.height)]
        #expect(points.count == 8 && zip(points, wanted).allSatisfy { abs($0.x - $1.x) <= 1e-6 && abs($0.y - $1.y) <= 1e-6 }, "\(points), wanted \(wanted)")
    }
}
