import AppKit
import Foundation
import Testing

@testable import AllInOneIMEMac

@MainActor
struct MagicKeyNonTextContrastAcceptanceTests {
    typealias RGB = MagicKeyPalette.RGB
    typealias Contrast = MagicKeyContrastAcceptanceTests

    static func hex(_ value: Int) -> RGB { Contrast.hex(value) }

    static func failures(_ label: String, _ color: RGB, on list: [Contrast.Background], minimum: Double, dark: Bool) -> [String] {
        list.compactMap { background in
            let ratio = MagicKeyPalette.contrast(color, background.color)
            return ratio >= minimum ? nil : "\(label) (dark: \(dark)) on \(background.group) \(background.name) is \(ratio):1, wanted \(minimum):1"
        }
    }

    @Test func theWarningAndBorderColoursAreTheSpecsAndKeyFacesAreTheKeycapsGradient() {
        #expect(MagicKeyPalette.warning(dark: false) == Self.hex(0xC25E00), "\(MagicKeyPalette.warning(dark: false))")
        #expect(MagicKeyPalette.warning(dark: true) == Self.hex(0xFF9F0A), "\(MagicKeyPalette.warning(dark: true))")
        #expect(MagicKeyPalette.border(dark: false) == Self.hex(0x7A7A7A), "\(MagicKeyPalette.border(dark: false))")
        #expect(MagicKeyPalette.border(dark: true) == Self.hex(0x8C8C8C), "\(MagicKeyPalette.border(dark: true))")
        #expect(MagicKeyPalette.keyFaces(dark: false) == [Self.hex(0xFFFFFF), Self.hex(0xF4F4F5)], "\(MagicKeyPalette.keyFaces(dark: false))")
        #expect(MagicKeyPalette.keyFaces(dark: true) == [Self.hex(0x28282B), Self.hex(0x1F1F22)], "\(MagicKeyPalette.keyFaces(dark: true))")
    }

    @Test(arguments: [false, true])
    func theWarningTriangleIsAtLeastThreeToOneOnEveryCardBackground(_ dark: Bool) throws {
        let cards = try Contrast.backgrounds(dark: dark).filter { $0.group == "card" }
        #expect(cards.count == 3, "\(cards.count) card backgrounds")
        let found = Self.failures("warning triangle", MagicKeyPalette.warning(dark: dark), on: cards, minimum: 3, dark: dark)
        #expect(found.isEmpty, "\(found.joined(separator: "; "))")
        let ratio = cards.map { MagicKeyPalette.contrast(MagicKeyPalette.warning(dark: dark), $0.color) }.min() ?? 0
        #expect(ratio >= (dark ? 6.2 : 3.83) - 0.01, "the lowest ratio is \(ratio), the spec computed \(dark ? 6.2 : 3.83)")
    }

    @Test(arguments: [false, true])
    func theWarningTriangleOfThePopoverIsAtLeastThreeToOneOnThePopoverBackgrounds(_ dark: Bool) throws {
        let popovers = try Contrast.backgrounds(dark: dark).filter { $0.group == "popover" }
        #expect(popovers.count == 2, "\(popovers.count) popover backgrounds")
        let expected = Self.hex(dark ? 0x323232 : 0xECECEC)
        #expect(popovers.contains { $0.color == expected }, "no \(dark ? "#323232" : "#ECECEC") in the popover backgrounds")
        let found = Self.failures("warning triangle", MagicKeyPalette.warning(dark: dark), on: popovers, minimum: 3, dark: dark)
        #expect(found.isEmpty, "\(found.joined(separator: "; "))")
    }

    @Test(arguments: [false, true])
    func theBorderIsAtLeastThreeToOneOnEveryPopoverAndFieldBackground(_ dark: Bool) throws {
        let all = try Contrast.backgrounds(dark: dark).filter { $0.group == "popover" || $0.group == "field" }
        #expect(all.count == 4, "\(all.count) backgrounds")
        let found = Self.failures("border", MagicKeyPalette.border(dark: dark), on: all, minimum: 3, dark: dark)
        #expect(found.isEmpty, "\(found.joined(separator: "; "))")
        let ratio = all.map { MagicKeyPalette.contrast(MagicKeyPalette.border(dark: dark), $0.color) }.min() ?? 0
        #expect(ratio >= (dark ? 3.38 : 3.47) - 0.01, "the lowest ratio is \(ratio), the spec computed \(dark ? 3.38 : 3.47)")
    }

    static func accents(dark: Bool) throws -> [(name: String, color: RGB)] {
        var list = Contrast.accents(dark: dark).map { (name: $0.0, color: Self.hex($0.1)) }
        let (accent, _) = try Contrast.resolved(.controlAccentColor, dark: dark)
        list.append((name: "controlAccentColor", color: accent))
        return list
    }

    @Test(arguments: [false, true])
    func theCaretIsAtLeastThreeToOneOnBothKeyFacesForEveryAccent(_ dark: Bool) throws {
        let faces = MagicKeyPalette.keyFaces(dark: dark).enumerated().map { Contrast.Background(group: "key face", name: "face \($0.offset)", color: $0.element) }
        #expect(faces.count == 2)
        for (name, accent) in try Self.accents(dark: dark) {
            let caret = MagicKeyPalette.caret(accent: accent, dark: dark)
            let found = Self.failures("caret for accent \(name)", caret, on: faces, minimum: 3, dark: dark)
            #expect(found.isEmpty, "\(found.joined(separator: "; "))")
            #expect([caret.red, caret.green, caret.blue].allSatisfy { $0 >= 0 && $0 <= 1 }, "\(caret)")
        }
    }

    @Test func anAccentThatAlreadyPassesIsUnchanged() throws {
        let blue = Self.hex(0x007AFF)
        let faces = MagicKeyPalette.keyFaces(dark: false)
        try #require(faces.count == 2, "keyFaces has \(faces.count) colours")
        let ratios = faces.map { MagicKeyPalette.contrast(blue, $0) }.sorted()
        #expect(abs(ratios[0] - 3.65) <= 0.02 && abs(ratios[1] - 4.02) <= 0.02, "#007AFF on the light faces is \(ratios), the spec says 3.65 / 4.02")
        #expect(MagicKeyPalette.caret(accent: blue, dark: false) == blue, "\(MagicKeyPalette.caret(accent: blue, dark: false))")
        let dark = Self.hex(0x0A84FF)
        if MagicKeyPalette.keyFaces(dark: true).allSatisfy({ MagicKeyPalette.contrast(dark, $0) >= 3 }) {
            #expect(MagicKeyPalette.caret(accent: dark, dark: true) == dark)
        }
    }

    @Test func aFailingAccentIsMixedTowardBlackInLightAndWhiteInDarkNoFurtherThanNeeded() {
        for (dark, hexValue) in [(false, 0xFFC600), (false, 0xF7821B), (false, 0x989898), (true, 0x8C8C8C)] {
            let accent = Self.hex(hexValue)
            let faces = MagicKeyPalette.keyFaces(dark: dark)
            let caret = MagicKeyPalette.caret(accent: accent, dark: dark)
            let reference = Self.reference(accent, on: faces, minimum: 3, dark: dark)
            #expect(Self.same(caret, reference), "caret for #\(String(hexValue, radix: 16)) (dark: \(dark)) is \(caret), the first passing step is \(reference)")
            #expect(faces.allSatisfy { MagicKeyPalette.contrast(caret, $0) >= 3 }, "caret \(caret) fails on a face (dark: \(dark))")
        }
    }

    static func mix(_ color: RGB, toward target: Double, _ t: Double) -> RGB {
        RGB(red: color.red * (1 - t) + target * t, green: color.green * (1 - t) + target * t, blue: color.blue * (1 - t) + target * t)
    }

    static func reference(_ color: RGB, on backgrounds: [RGB], minimum: Double, dark: Bool) -> RGB {
        if backgrounds.allSatisfy({ MagicKeyPalette.contrast(color, $0) >= minimum }) { return color }
        var result = color
        for step in 1...20 {
            result = mix(color, toward: dark ? 1 : 0, Double(step) * 0.05)
            if backgrounds.allSatisfy({ MagicKeyPalette.contrast(result, $0) >= minimum }) { return result }
        }
        return result
    }

    static func same(_ first: RGB, _ second: RGB) -> Bool {
        abs(first.red - second.red) <= 1e-9 && abs(first.green - second.green) <= 1e-9 && abs(first.blue - second.blue) <= 1e-9
    }

    @Test func legibleKeepsAColourThatPassesOnEveryBackground() {
        let black = RGB(red: 0, green: 0, blue: 0), white = RGB(red: 1, green: 1, blue: 1)
        #expect(MagicKeyPalette.legible(black, on: [white, Self.hex(0xF4F4F5)], minimum: 3, dark: false) == black)
        #expect(MagicKeyPalette.legible(white, on: [black, Self.hex(0x28282B)], minimum: 3, dark: true) == white)
        #expect(MagicKeyPalette.legible(black, on: [], minimum: 3, dark: false) == black)
    }

    @Test(arguments: [false, true])
    func legibleStopsAtTheFirstPassingStepOfPointOhFive(_ dark: Bool) {
        let color = Self.hex(0xF7821B)
        let backgrounds = dark ? [Self.hex(0x28282B), Self.hex(0x1F1F22)] : [Self.hex(0xFFFFFF), Self.hex(0xF4F4F5)]
        for minimum in [3.0, 4.5, 7.0] {
            let found = MagicKeyPalette.legible(color, on: backgrounds, minimum: minimum, dark: dark)
            let wanted = Self.reference(color, on: backgrounds, minimum: minimum, dark: dark)
            #expect(Self.same(found, wanted), "minimum \(minimum), dark: \(dark): found \(found), wanted \(wanted)")
            let steps = (0...20).map { Self.mix(color, toward: dark ? 1 : 0, Double($0) * 0.05) }
            let index = steps.firstIndex { Self.same($0, found) }
            #expect(index != nil, "\(found) is not on the 0.05 mixing grid")
            if let index, index > 0 {
                #expect(!backgrounds.allSatisfy { MagicKeyPalette.contrast(steps[index - 1], $0) >= minimum }, "the step before \(index) already passed")
            }
        }
    }

    @Test func legibleEndsAtThePureTargetWhenNothingPasses() {
        let color = Self.hex(0x808080)
        let impossible = MagicKeyPalette.legible(color, on: [Self.hex(0x7F7F7F)], minimum: 30, dark: false)
        #expect(Self.same(impossible, RGB(red: 0, green: 0, blue: 0)), "\(impossible)")
        let darkOne = MagicKeyPalette.legible(color, on: [Self.hex(0x818181)], minimum: 30, dark: true)
        #expect(Self.same(darkOne, RGB(red: 1, green: 1, blue: 1)), "\(darkOne)")
    }

    @Test(arguments: [false, true])
    func theCaretIsLegibleOnTheKeyFacesWithMinimumThree(_ dark: Bool) {
        let accent = Self.hex(0xFFC600)
        let wanted = MagicKeyPalette.legible(accent, on: MagicKeyPalette.keyFaces(dark: dark), minimum: 3, dark: dark)
        #expect(MagicKeyPalette.caret(accent: accent, dark: dark) == wanted)
    }

    @Test func theTextColoursStayAtFourAndAHalfToOne() throws {
        for dark in [false, true] {
            let found = Self.failures("secondary text", MagicKeyPalette.secondaryText(dark: dark), on: try Contrast.backgrounds(dark: dark), minimum: 4.5, dark: dark)
            #expect(found.isEmpty, "\(found.joined(separator: "; "))")
        }
    }
}
