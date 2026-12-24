import AppKit
import Foundation
import Testing

@testable import AllInOneIMEMac

@MainActor
struct MagicKeyContrastAcceptanceTests {
    typealias RGB = MagicKeyPalette.RGB

    struct Background {
        var group: String
        var name: String
        var color: RGB
    }

    static func hex(_ value: Int) -> RGB {
        RGB(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }

    static func over(_ top: RGB, alpha: Double, _ bottom: RGB) -> RGB {
        RGB(red: top.red * alpha + bottom.red * (1 - alpha), green: top.green * alpha + bottom.green * (1 - alpha),
            blue: top.blue * alpha + bottom.blue * (1 - alpha))
    }

    static func resolved(_ color: NSColor, dark: Bool) throws -> (rgb: RGB, alpha: Double) {
        let appearance = try #require(NSAppearance(named: dark ? .darkAqua : .aqua))
        var result: (RGB, Double)?
        appearance.performAsCurrentDrawingAppearance {
            if let converted = color.usingColorSpace(.sRGB) {
                result = (RGB(red: Double(converted.redComponent), green: Double(converted.greenComponent), blue: Double(converted.blueComponent)),
                          Double(converted.alphaComponent))
            }
        }
        return try #require(result, "\(color) did not resolve")
    }

    static func system(_ color: NSColor, dark: Bool, over popover: RGB) throws -> RGB {
        let (rgb, alpha) = try resolved(color, dark: dark)
        return over(rgb, alpha: alpha, popover)
    }

    static func popoverBackground(dark: Bool) -> RGB { hex(dark ? 0x323232 : 0xECECEC) }

    static func accents(dark: Bool) -> [(String, Int)] {
        if dark {
            return [("#5C79F5", 0x5C79F5), ("#0A84FF", 0x0A84FF), ("#A550A7", 0xA550A7), ("#F74F9E", 0xF74F9E), ("#FF5257", 0xFF5257),
                    ("#F7821B", 0xF7821B), ("#FFC600", 0xFFC600), ("#62BA46", 0x62BA46), ("#8C8C8C", 0x8C8C8C)]
        }
        return [("#5C79F5", 0x5C79F5), ("#007AFF", 0x007AFF), ("#953D96", 0x953D96), ("#F74F9E", 0xF74F9E), ("#E0383E", 0xE0383E),
                ("#F7821B", 0xF7821B), ("#FFC600", 0xFFC600), ("#62BA46", 0x62BA46), ("#989898", 0x989898)]
    }

    static func backgrounds(dark: Bool) throws -> [Background] {
        let popover = popoverBackground(dark: dark)
        var list: [Background] = []
        let fixed: [(String, String, Int)] = dark
            ? [("popover", "#323232", 0x323232), ("field", "#1E1E1E", 0x1E1E1E), ("card", "#2B2B2B", 0x2B2B2B), ("card", "#282828", 0x282828)]
            : [("popover", "#ECECEC", 0xECECEC), ("field", "#FFFFFF", 0xFFFFFF), ("card", "#F2F2F2", 0xF2F2F2), ("card", "#F6F6F6", 0xF6F6F6)]
        for (group, name, value) in fixed { list.append(Background(group: group, name: name, color: hex(value))) }
        let named: [(String, String, NSColor)] = [("popover", "windowBackgroundColor", .windowBackgroundColor),
                                                  ("field", "textBackgroundColor", .textBackgroundColor),
                                                  ("card", "controlBackgroundColor", .controlBackgroundColor)]
        for (group, name, color) in named {
            list.append(Background(group: group, name: name, color: try system(color, dark: dark, over: popover)))
        }
        for (name, value) in accents(dark: dark) {
            list.append(Background(group: "selected tile", name: "\(name) at 0.15", color: over(hex(value), alpha: 0.15, popover)))
        }
        let (accent, alpha) = try resolved(.controlAccentColor, dark: dark)
        list.append(Background(group: "selected tile", name: "controlAccentColor at 0.15", color: over(accent, alpha: 0.15 * alpha, popover)))
        return list
    }

    static func failures(_ label: String, _ color: RGB, on list: [Background], dark: Bool) -> [String] {
        list.compactMap { background in
            let ratio = MagicKeyPalette.contrast(color, background.color)
            return ratio >= 4.5 ? nil : "\(label) (dark: \(dark)) on \(background.group) \(background.name) is \(ratio):1"
        }
    }

    @Test func theBackgroundsTableHasEveryGroup() throws {
        for dark in [false, true] {
            let list = try Self.backgrounds(dark: dark)
            #expect(Set(list.map(\.group)) == ["popover", "field", "card", "selected tile"], "dark: \(dark)")
            #expect(list.filter { $0.group == "selected tile" }.count == 10, "dark: \(dark)")
            #expect(list.filter { $0.group == "card" }.count == 3 && list.filter { $0.group == "popover" }.count == 2)
        }
    }

    @Test(arguments: [false, true])
    func theSecondaryTextReadsOnEveryBackground(_ dark: Bool) throws {
        let found = Self.failures("secondary text", MagicKeyPalette.secondaryText(dark: dark), on: try Self.backgrounds(dark: dark), dark: dark)
        #expect(found.isEmpty, "\(found.joined(separator: "; "))")
    }

    @Test(arguments: [false, true])
    func thePrimaryTextOfTheSelectedNoneTileReadsOnEverySelectedBackground(_ dark: Bool) throws {
        let popover = Self.popoverBackground(dark: dark)
        let (label, alpha) = try Self.resolved(.labelColor, dark: dark)
        let tiles = try Self.backgrounds(dark: dark).filter { $0.group == "selected tile" }
        let found = tiles.compactMap { tile -> String? in
            let ink = Self.over(label, alpha: alpha, tile.color)
            let ratio = MagicKeyPalette.contrast(ink, tile.color)
            return ratio >= 4.5 ? nil : "labelColor (dark: \(dark)) on \(tile.name) is \(ratio):1"
        }
        #expect(found.isEmpty, "\(found.joined(separator: "; "))")
        #expect(MagicKeyPalette.contrast(Self.over(label, alpha: alpha, popover), popover) >= 4.5, "labelColor on the popover (dark: \(dark))")
    }

    @Test(arguments: [false, true])
    func theProblemTextReadsOnThePopoverGroupAndTheRoundSevenList(_ dark: Bool) throws {
        let popover = try Self.backgrounds(dark: dark).filter { $0.group == "popover" }
        let list = dark ? [0x1E1E1E, 0x323232, 0x404040] : [0xFFFFFF, 0xECECEC, 0xE0E0E0]
        let old = list.map { Background(group: "round 7", name: String($0, radix: 16), color: Self.hex($0)) }
        let found = Self.failures("problem text", MagicKeyPalette.problemText(dark: dark), on: popover + old, dark: dark)
        #expect(found.isEmpty, "\(found.joined(separator: "; "))")
    }

    @Test(arguments: [false, true])
    func theRecommendedTextReadsOnThePopoverGroup(_ dark: Bool) throws {
        let popover = try Self.backgrounds(dark: dark).filter { $0.group == "popover" }
        let found = Self.failures("recommended text", MagicKeyPalette.recommendedText(dark: dark), on: popover, dark: dark)
        #expect(found.isEmpty, "\(found.joined(separator: "; "))")
    }

    @Test(arguments: [false, true])
    func whiteTextReadsOnTheProminentButtonFill(_ dark: Bool) {
        let fill = MagicKeyPalette.prominentFill(dark: dark)
        let ratio = MagicKeyPalette.contrast(RGB(red: 1, green: 1, blue: 1), fill)
        #expect(ratio >= 4.5, "white on the prominent fill (dark: \(dark)) is \(ratio):1")
        #expect([fill.red, fill.green, fill.blue].allSatisfy { $0 >= 0 && $0 <= 1 }, "\(fill)")
    }

    @Test func theNewColoursAreValidAndDifferByAppearance() {
        for dark in [false, true] {
            let secondary = MagicKeyPalette.secondaryText(dark: dark)
            #expect([secondary.red, secondary.green, secondary.blue].allSatisfy { $0 >= 0 && $0 <= 1 }, "\(secondary)")
            #expect(secondary != MagicKeyPalette.problemText(dark: dark) && secondary != MagicKeyPalette.recommendedText(dark: dark))
        }
        #expect(MagicKeyPalette.secondaryText(dark: false) != MagicKeyPalette.secondaryText(dark: true))
        #expect(MagicKeyPalette.secondaryText(dark: false).luminance < 0.5 && MagicKeyPalette.secondaryText(dark: true).luminance > 0.2)
    }
}
