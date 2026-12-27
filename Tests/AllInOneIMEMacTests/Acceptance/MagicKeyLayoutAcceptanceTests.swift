import AppKit
import Foundation
import Testing

@testable import AllInOneIMEMac

struct MagicKeyLayoutAcceptanceTests {
    static let constants: [(name: String, value: CGFloat, wanted: CGFloat)] = [
        ("cardGap", MagicKeyLayout.cardGap, 16),
        ("cardKeyHeight", MagicKeyLayout.cardKeyHeight, 72),
        ("cardExampleKeyHeight", MagicKeyLayout.cardExampleKeyHeight, 22),
        ("popoverWidth", MagicKeyLayout.popoverWidth, 440),
        ("popoverPadding", MagicKeyLayout.popoverPadding, 14),
        ("popoverBottomPadding", MagicKeyLayout.popoverBottomPadding, 16),
        ("recorderHeight", MagicKeyLayout.recorderHeight, 40),
        ("recorderKeyHeight", MagicKeyLayout.recorderKeyHeight, 26),
        ("recommendedKeyHeight", MagicKeyLayout.recommendedKeyHeight, 20),
        ("buttonHeight", MagicKeyLayout.buttonHeight, 24),
        ("buttonFontSize", MagicKeyLayout.buttonFontSize, 13),
        ("buttonSidePadding", MagicKeyLayout.buttonSidePadding, 12),
        ("buttonGap", MagicKeyLayout.buttonGap, 8),
        ("problemFontSize", MagicKeyLayout.problemFontSize, 12),
        ("footerFontSize", MagicKeyLayout.footerFontSize, 11),
        ("popoverLineWidth", MagicKeyLayout.popoverLineWidth, 412),
        ("cardLineWidth", MagicKeyLayout.cardLineWidth, 392),
        ("popoverWarningLineWidth", MagicKeyLayout.popoverWarningLineWidth, 392),
        ("slotHeight", MagicKeyLayout.slotHeight, 16),
    ]

    @Test func everyConstantHasItsValue() {
        for constant in Self.constants {
            #expect(constant.value == constant.wanted, "\(constant.name) is \(constant.value), wanted \(constant.wanted)")
        }
    }

    @Test func theSpaceKeyIsThreeTimesAsWideAsItIsHigh() {
        for (height, width) in [(72, 216), (22, 66), (26, 78), (20, 60)] as [(CGFloat, CGFloat)] {
            #expect(MagicKeyLayout.keyWidth(height: height, isSpace: true) == 3 * height, "Space at \(height)")
            #expect(MagicKeyLayout.keyWidth(height: height, isSpace: true) == width, "Space at \(height)")
            #expect(MagicKeyLayout.keyWidth(height: height, isSpace: false) == height, "other key at \(height)")
        }
        #expect(MagicKeyLayout.keyWidth(height: MagicKeyLayout.cardKeyHeight, isSpace: true) == 216)
        #expect(MagicKeyLayout.keyWidth(height: MagicKeyLayout.cardExampleKeyHeight, isSpace: true) == 66)
        #expect(MagicKeyLayout.keyWidth(height: MagicKeyLayout.recorderKeyHeight, isSpace: true) == 78)
        #expect(MagicKeyLayout.keyWidth(height: MagicKeyLayout.recommendedKeyHeight, isSpace: true) == 60)
    }

    @Test func theBigOptionSpaceKeyIs299PointsWideWithNoPlateAroundIt() {
        let height = MagicKeyLayout.cardKeyHeight
        let gap = max(2, height * 8 / 52)
        let needed = height + gap + MagicKeyLayout.keyWidth(height: height, isSpace: true)
        #expect(abs(needed - (72 + 144.0 / 13 + 216)) < 0.001, "\(needed)")
    }

    @Test func theWarningLineIsTheLineMinusTheTriangleAndItsGap() {
        #expect(MagicKeyLayout.popoverWarningLineWidth == MagicKeyLayout.popoverLineWidth - 20)
        #expect(MagicKeyLayout.popoverWarningLineWidth == 392)
    }
}
