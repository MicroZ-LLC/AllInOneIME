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

    static func measured(_ text: String) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 10)]).width
    }

    static func labels(_ language: String) throws -> [String] {
        try ["at line start", "Type a symbol…"].map { try MagicKeyRoundSevenCatalog.text($0, in: language) }
    }

    @Test(arguments: MagicKeyRoundSevenCatalog.languages)
    func theCharacterTileFitsTheWidestLabelOfEveryLanguage(_ language: String) throws {
        let labels = try Self.labels(language)
        let width = MagicKeyLayout.characterTileWidth(labels: labels)
        for label in labels {
            #expect(width >= Self.measured(label) + 2 * MagicKeyLayout.tileSidePadding, "\(language): \(label) in \(width)")
        }
        #expect(width >= MagicKeyLayout.noneTileMinWidth, "\(language): \(width)")
        #expect(width <= (labels.map(Self.measured).max() ?? 0) + 2 * MagicKeyLayout.tileSidePadding + 2 || width == MagicKeyLayout.noneTileMinWidth,
                "\(language): \(width) is wider than its widest label needs")
        #expect(width == width.rounded(), "\(language): \(width) is not whole")
    }

    @Test func theCharacterTileWidthIsTheWidestLabelPlusItsPaddingAtLeastTheNoneTile() {
        #expect(MagicKeyLayout.characterTileWidth(labels: []) == MagicKeyLayout.noneTileMinWidth)
        #expect(MagicKeyLayout.characterTileWidth(labels: ["a"]) == MagicKeyLayout.noneTileMinWidth)
        let long = "a much longer label than any tile needs, for sure"
        let width = MagicKeyLayout.characterTileWidth(labels: ["a", long])
        #expect(width == (Self.measured(long)).rounded(.up) + 2 * MagicKeyLayout.tileSidePadding, "\(width)")
        #expect(MagicKeyLayout.characterTileWidth(labels: [long, "a"]) == width)
        #expect(MagicKeyLayout.characterTileWidth(labels: [long]) == width)
        #expect(MagicKeyLayout.characterTileWidth(labels: [long + " and more"]) > width)
    }

    @Test func theCharacterTileKeepsOneWidthForBothOfItsLabels() throws {
        for language in MagicKeyRoundSevenCatalog.languages {
            let labels = try Self.labels(language)
            let both = MagicKeyLayout.characterTileWidth(labels: labels)
            #expect(both >= MagicKeyLayout.characterTileWidth(labels: [labels[0]]), "\(language)")
            #expect(both >= MagicKeyLayout.characterTileWidth(labels: [labels[1]]), "\(language)")
        }
    }
}
