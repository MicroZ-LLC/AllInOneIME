import Foundation
import Testing

struct MagicKeyCapsWiringAcceptanceTests {
    static func source(_ name: String) throws -> String { try InputMenuWritesTests.source(name) }

    static func sources() throws -> [(name: String, text: String)] {
        let directory = StringCatalogTests.root.appendingPathComponent("Sources/AllInOneIME")
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path).filter { $0.hasSuffix(".swift") }.sorted()
        return try names.map { ($0, try source($0)) }
    }

    static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }

    @Test func noKeyCapsIsDrawnFromABareListOfKeys() throws {
        let all = try Self.sources()
        #expect(all.contains { $0.name == "MagicKeyCard.swift" })
        for (name, text) in all {
            #expect(!text.contains("MagicKeyCaps(keys:"), "\(name) still calls MagicKeyCaps(keys:")
        }
    }

    @Test func theCardDrawsItsKeysFromTheChord() throws {
        let card = try Self.source("MagicKeyCard.swift")
        #expect(Self.count(of: "MagicKeyCaps(chord:", in: card) >= 2, "\(Self.count(of: "MagicKeyCaps(chord:", in: card)) uses")
        #expect(card.contains("MagicKeyCaps(chord: chord, height: MagicKeyLayout.cardKeyHeight)"))
        #expect(card.contains("MagicKeyCaps(chord: chord, height: MagicKeyLayout.cardExampleKeyHeight)"))
    }

    @Test func theRecorderFieldDrawsItsKeysFromTheChord() throws {
        let field = try Self.source("MagicChordRecorderField.swift")
        #expect(field.contains("MagicKeyCaps(chord: chord, height: MagicKeyLayout.recorderKeyHeight)")
                || field.contains("MagicKeyCaps(chord: chord, height: 26)"))
    }

    @Test func theRecommendedChipDrawsTheRecommendedChord() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        #expect(popover.contains("MagicKeyCaps(chord: MagicChord.recommended, height: MagicKeyLayout.recommendedKeyHeight)")
                || popover.contains("MagicKeyCaps(chord: MagicChord.recommended, height: 20)"))
    }

    @Test func theKeyCapsViewNoLongerChoosesAWordForTheSpaceKey() throws {
        let card = try Self.source("MagicKeyCard.swift")
        let body = try #require(MagicChordWiringAcceptanceTests.braced(after: "struct MagicKeyCaps", in: card))
        #expect(!body.contains("spaceLegend"))
        #expect(body.contains("MagicChord.keys("))
    }

    @Test func theKeyCapsViewMakesTheLastSpaceKeyThreeTimesAsWide() throws {
        let card = try Self.source("MagicKeyCard.swift")
        let body = try #require(MagicChordWiringAcceptanceTests.braced(after: "struct MagicKeyCaps", in: card))
        #expect(body.contains("MagicKeyLayout.keyWidth(height: height, isSpace:"))
        #expect(body.contains("0x2C"))
        #expect(body.contains("width:"))
    }

    @Test func theKeyCapsViewKeepsTheLocalizedNameForVoiceOver() throws {
        let card = try Self.source("MagicKeyCard.swift")
        let body = try #require(MagicChordWiringAcceptanceTests.braced(after: "struct MagicKeyCaps", in: card))
        #expect(body.contains(".accessibilityElement(children: .ignore)"))
        #expect(body.contains(".accessibilityLabel(MagicChord.spokenName(chord, language: UIText.language))"))
        #expect(!body.contains(".accessibilityLabel(MagicChord.name("))
    }

    @Test func everyAccessibilityTextThatNamesTheChordUsesTheSpokenName() throws {
        for name in ["MagicKeyCard.swift", "MagicKeyPopover.swift", "MagicChordRecorderField.swift"] {
            let text = try Self.source(name)
            for line in text.components(separatedBy: "\n") where line.contains("accessibility") && line.contains("MagicChord.name(") {
                Issue.record("\(name) names the chord to VoiceOver with name(): \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        let card = try Self.source("MagicKeyCard.swift")
        #expect(card.contains("MagicChord.spokenName("))
        let field = try Self.source("MagicChordRecorderField.swift")
        #expect(field.contains("MagicChord.spokenName("))
        let popover = try Self.source("MagicKeyPopover.swift")
        #expect(popover.contains("MagicChord.spokenName("))
    }

    @Test func theKeyCapTakesAWidthAndCentresItsLegendInIt() throws {
        let keyCap = try Self.source("KeyCap.swift")
        #expect(keyCap.contains("width"))
        #expect(keyCap.contains("width / 2"))
        #expect(!keyCap.contains("openBox("), "KeyCap.swift still scales a glyph with openBox(")
        #expect(keyCap.contains("OpenBoxGlyph"), "KeyCap.swift does not draw the open box from OpenBoxGlyph")
        #expect(!keyCap.contains(".offsetBy(dx: keySize / 2"))
    }
}
