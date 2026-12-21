import AppKit
import Foundation
import Testing

@testable import AllInOneIMEMac

struct MagicKeyLayoutAcceptanceTests {
    static let constants: [(name: String, value: CGFloat, wanted: CGFloat)] = [
        ("cardKeyArea", MagicKeyLayout.cardKeyArea, 180),
        ("cardKeyHeight", MagicKeyLayout.cardKeyHeight, 52),
        ("cardExampleKeyHeight", MagicKeyLayout.cardExampleKeyHeight, 22),
        ("popoverWidth", MagicKeyLayout.popoverWidth, 440),
        ("popoverPadding", MagicKeyLayout.popoverPadding, 14),
        ("popoverBottomPadding", MagicKeyLayout.popoverBottomPadding, 16),
        ("characterKeySize", MagicKeyLayout.characterKeySize, 34),
        ("tileGap", MagicKeyLayout.tileGap, 10),
        ("noneTileMinWidth", MagicKeyLayout.noneTileMinWidth, 58),
        ("tileSidePadding", MagicKeyLayout.tileSidePadding, 12),
        ("recorderWidth", MagicKeyLayout.recorderWidth, 240),
        ("recorderHeight", MagicKeyLayout.recorderHeight, 40),
        ("recorderKeyHeight", MagicKeyLayout.recorderKeyHeight, 26),
        ("recommendedKeyHeight", MagicKeyLayout.recommendedKeyHeight, 20),
        ("buttonHeight", MagicKeyLayout.buttonHeight, 24),
        ("buttonFontSize", MagicKeyLayout.buttonFontSize, 13),
        ("buttonSidePadding", MagicKeyLayout.buttonSidePadding, 12),
        ("buttonGap", MagicKeyLayout.buttonGap, 8),
        ("problemFontSize", MagicKeyLayout.problemFontSize, 12),
        ("footerFontSize", MagicKeyLayout.footerFontSize, 11),
        ("caretWidth", MagicKeyLayout.caretWidth, 1.5),
        ("caretHeight", MagicKeyLayout.caretHeight, 16),
    ]

    @Test func everyConstantHasItsValue() {
        for constant in Self.constants {
            #expect(constant.value == constant.wanted, "\(constant.name) is \(constant.value), wanted \(constant.wanted)")
        }
    }

    @Test func theSpaceKeyIsTwiceAsWideAsItIsHigh() {
        for (height, width) in [(52, 104), (22, 44), (26, 52), (20, 40)] as [(CGFloat, CGFloat)] {
            #expect(MagicKeyLayout.keyWidth(height: height, isSpace: true) == width, "Space at \(height)")
            #expect(MagicKeyLayout.keyWidth(height: height, isSpace: false) == height, "other key at \(height)")
        }
        #expect(MagicKeyLayout.keyWidth(height: MagicKeyLayout.cardKeyHeight, isSpace: true) == 104)
        #expect(MagicKeyLayout.keyWidth(height: MagicKeyLayout.cardExampleKeyHeight, isSpace: true) == 44)
        #expect(MagicKeyLayout.keyWidth(height: MagicKeyLayout.recorderKeyHeight, isSpace: true) == 52)
        #expect(MagicKeyLayout.keyWidth(height: MagicKeyLayout.recommendedKeyHeight, isSpace: true) == 40)
    }
}
