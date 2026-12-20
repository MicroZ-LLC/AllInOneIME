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
        #expect(card.contains("MagicKeyCaps(chord:") && card.contains("height: 52)"))
    }

    @Test func theRecorderFieldDrawsItsKeysFromTheChord() throws {
        let field = try Self.source("MagicChordRecorderField.swift")
        #expect(field.contains("MagicKeyCaps(chord: chord, height: 26)"))
    }

    @Test func theRecommendedChipDrawsTheRecommendedChord() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        #expect(popover.contains("MagicKeyCaps(chord: MagicChord.recommended, height: 20)"))
    }

    @Test func theKeyCapsViewChoosesTheSpaceLegendFromItsHeight() throws {
        let card = try Self.source("MagicKeyCard.swift")
        let body = try #require(MagicChordWiringAcceptanceTests.braced(after: "struct MagicKeyCaps", in: card))
        #expect(body.contains("KeyCap.spaceLegend("))
        #expect(body.contains("chord"))
    }

    @Test func theKeyCapsViewReplacesOnlyTheSpaceKeyAndNamesTheChord() throws {
        let card = try Self.source("MagicKeyCard.swift")
        let body = try #require(MagicChordWiringAcceptanceTests.braced(after: "struct MagicKeyCaps", in: card))
        #expect(body.contains("0x2C"))
        #expect(body.contains("KeyCap.spaceLegend("))
        #expect(body.contains("keySize: height"))
        #expect(body.contains(".accessibilityElement(children: .ignore)"))
        #expect(body.contains(".accessibilityLabel(MagicChord.name(chord, language: UIText.language))"))
    }
}
