import Foundation
import Testing

@Suite(.serialized)
struct SuggestionGrayAcceptanceTests {
    private struct Ink {
        var parts: [Double]

        init(_ told: String?) throws {
            parts = (told ?? "").split(separator: " ").compactMap { Double($0) }
            try #require(parts.count == 4, "no colour: \(told ?? "nothing told")")
        }

        init(page: String) throws {
            let value = try #require(Int(page, radix: 16))
            parts = [value >> 16, value >> 8 & 0xFF, value & 0xFF].map { Double($0) / 255 } + [1]
        }

        private var luminance: Double {
            let linear = parts.map { $0 <= 0.03928 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
        }

        func contrast(with other: Ink) -> Double {
            (max(luminance, other.luminance) + 0.05) / (min(luminance, other.luminance) + 0.05)
        }

        func isClose(to other: Ink) -> Bool { zip(parts, other.parts).allSatisfy { abs($0 - $1) < 0.006 } }
    }

    private static let white = "FFFFFF", darkPage = "1E1E1E"
    private static let followsTheAppearance = [
        "labelColor", "secondaryLabelColor", "tertiaryLabelColor", "quaternaryLabelColor", "quinaryLabelColor", "textColor", "placeholderTextColor",
        "selectedTextColor", "textBackgroundColor", "selectedTextBackgroundColor", "unemphasizedSelectedTextColor", "linkColor", "separatorColor",
        "selectedMenuItemTextColor", "gridColor", "headerTextColor", "controlAccentColor", "controlColor", "controlBackgroundColor", "controlTextColor",
        "disabledControlTextColor", "selectedControlColor", "selectedControlTextColor", "alternateSelectedControlTextColor", "windowBackgroundColor",
        "windowFrameTextColor", "underPageBackgroundColor", "highlightColor", "shadowColor", "selectedContentBackgroundColor", "dynamicProvider",
        "systemGray", "systemBlue", "systemBrown", "systemCyan", "systemGreen", "systemIndigo", "systemMint", "systemOrange", "systemPink",
        "systemPurple", "systemRed", "systemTeal", "systemYellow",
    ]

    private static func coloursOfTheAppearance(in code: String) -> [String] {
        followsTheAppearance.filter { code.range(of: #"\b\#($0)\b"#, options: .regularExpression) != nil }
    }

    @Test func b1_theGrayIsTheSameInTheLightAndInTheDarkAppearance() throws {
        let report = try WebViewApps079SelectionChild.run("gray:colour")
        let light = try Ink(report["light"]), dark = try Ink(report["dark"])
        #expect(light.isClose(to: dark), "light \(light.parts), dark \(dark.parts)")
        #expect(light.parts[3] == 1 && dark.parts[3] == 1, "not opaque: light \(light.parts[3]), dark \(dark.parts[3])")
    }

    @Test(arguments: [("FFFFFF", 3), ("F8F8F8", 3), ("1E1E1E", 4.5), ("1A1D21", 4.5), ("000000", 4.5)])
    func b2_theGrayStandsOutOnThePage(page: String, least: Double) throws {
        let report = try WebViewApps079SelectionChild.run("gray:colour")
        for appearance in ["light", "dark"] {
            let contrast = try Ink(report[appearance]).contrast(with: Ink(page: page))
            #expect(contrast >= least, "\(contrast):1 on #\(page) in the \(appearance) appearance, at least \(least):1 is needed")
        }
    }

    @Test(arguments: [("dark", white), ("light", white), ("light", darkPage), ("dark", darkPage)])
    func b3_theSuggestionIsReadableOnThePageWhateverTheAppearance(appearance: String, page: String) throws {
        let report = try WebViewApps079SelectionChild.run("gray:ghost:\(appearance):\(page)")
        let ground = try Ink(page: page), least = page == Self.white ? 3 : 4.5
        try #require(try Ink(report["page"]).isClose(to: ground), "premise: the page isn't #\(page): \(report)")
        for part in ["text", "tab"] {
            let ink = try Ink(report[part]), contrast = ink.contrast(with: ground)
            #expect(contrast >= least, "\(part): \(contrast):1 on #\(page) in the \(appearance) appearance, its strongest pixel \(ink.parts)")
        }
        let cap = try Ink(report["cap"]).contrast(with: ground)
        #expect(cap >= 1.5, "the edge of the Tab cap: \(cap):1 on #\(page) in the \(appearance) appearance")
    }

    @Test func b3_theGhostDrawsWithNoColourOfTheAppearance() throws {
        let code = try AuditCSource.code("Sources/AllInOneIME/AutocompleteOverlay.swift")
        let view = try AuditCSource.block(code, "final class GhostView")
        #expect(view.contains("suggestionGray"))
        #expect(Self.coloursOfTheAppearance(in: view).isEmpty, "\(Self.coloursOfTheAppearance(in: view))")
    }

    @Test func b3_theOffersTextAndTabCapUseNoColourOfTheAppearance() throws {
        let label = try AuditCSource.block(try AuditCSource.code("Sources/AllInOneIME/OfferLabel.swift"), "struct OfferLabel")
        let itsOwnGround = ["controlBackgroundColor", "separatorColor"]
        let used = Self.coloursOfTheAppearance(in: label).filter { !itsOwnGround.contains($0) }
        #expect(used.isEmpty, "the offer's text and Tab cap are drawn with \(used)")
    }

    @Test(arguments: [("light", "light"), ("dark", "dark"), ("light", "dark"), ("dark", "light")])
    func b3_theOfferIsReadableOnItsGroundAfterTheAppearanceChanges(first: String, then: String) throws {
        let report = try WebViewApps079SelectionChild.run("gray:offer:\(first):\(then)")
        let ground = try Ink(report["ground"])
        for part in ["text", "tab"] {
            let ink = try Ink(report[part]), contrast = ink.contrast(with: ground)
            #expect(contrast >= 3, "\(part): \(contrast):1 in the \(then) appearance, first drawn in the \(first) one: \(ink.parts) on \(ground.parts)")
        }
    }
}
