import AppKit
import Foundation
import Testing

@testable import AllInOneIMEMac

@MainActor
struct MagicKeyPaletteAcceptanceTests {
    typealias RGB = MagicKeyPalette.RGB

    static func gray(_ hex: Int) -> RGB {
        RGB(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    static func resolved(_ color: NSColor, under name: NSAppearance.Name) throws -> RGB {
        let appearance = try #require(NSAppearance(named: name))
        var result: RGB?
        appearance.performAsCurrentDrawingAppearance {
            if let converted = color.usingColorSpace(.sRGB) {
                result = RGB(red: Double(converted.redComponent), green: Double(converted.greenComponent), blue: Double(converted.blueComponent))
            }
        }
        return try #require(result, "\(name.rawValue) did not resolve")
    }

    static func backgrounds(dark: Bool) throws -> [(name: String, color: RGB)] {
        if dark {
            return try [("#1E1E1E", gray(0x1E1E1E)), ("#323232", gray(0x323232)), ("#404040", gray(0x404040)),
                        ("windowBackgroundColor", resolved(.windowBackgroundColor, under: .darkAqua))]
        }
        return try [("#FFFFFF", gray(0xFFFFFF)), ("#ECECEC", gray(0xECECEC)), ("#E0E0E0", gray(0xE0E0E0)),
                    ("windowBackgroundColor", resolved(.windowBackgroundColor, under: .aqua))]
    }

    @Test func contrastMatchesTheWCAGRatio() {
        let black = RGB(red: 0, green: 0, blue: 0), white = RGB(red: 1, green: 1, blue: 1)
        #expect(abs(MagicKeyPalette.contrast(black, white) - 21) < 0.001)
        #expect(abs(MagicKeyPalette.contrast(white, black) - 21) < 0.001)
        #expect(abs(MagicKeyPalette.contrast(white, white) - 1) < 0.001)
        #expect(abs(MagicKeyPalette.contrast(Self.gray(0x767676), white) - 4.54) < 0.01)
        #expect(abs(MagicKeyPalette.contrast(Self.gray(0x777777), white) - 4.48) < 0.01)
        #expect(abs(MagicKeyPalette.contrast(RGB(red: 1, green: 0, blue: 0), white) - 4.0) < 0.01)
    }

    @Test(arguments: [false, true])
    func theProblemTextReadsOnEveryBackground(_ dark: Bool) throws {
        let color = MagicKeyPalette.problemText(dark: dark)
        for (name, background) in try Self.backgrounds(dark: dark) {
            let ratio = MagicKeyPalette.contrast(color, background)
            #expect(ratio >= 4.5, "problem text (dark: \(dark)) on \(name) is \(ratio):1")
        }
    }

    @Test(arguments: [false, true])
    func theRecommendedTextReadsOnEveryBackground(_ dark: Bool) throws {
        let color = MagicKeyPalette.recommendedText(dark: dark)
        for (name, background) in try Self.backgrounds(dark: dark) {
            let ratio = MagicKeyPalette.contrast(color, background)
            #expect(ratio >= 4.5, "recommended text (dark: \(dark)) on \(name) is \(ratio):1")
        }
    }

    @Test func theColoursDifferByAppearanceAndAreNotPlainRed() {
        #expect(MagicKeyPalette.problemText(dark: false) != MagicKeyPalette.problemText(dark: true))
        #expect(MagicKeyPalette.recommendedText(dark: false) != MagicKeyPalette.recommendedText(dark: true))
        for dark in [false, true] {
            #expect(MagicKeyPalette.problemText(dark: dark) != RGB(red: 1, green: 0, blue: 0))
            let color = MagicKeyPalette.problemText(dark: dark)
            #expect([color.red, color.green, color.blue].allSatisfy { $0 >= 0 && $0 <= 1 }, "\(color)")
        }
    }
}
