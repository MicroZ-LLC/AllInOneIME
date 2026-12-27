import Foundation
import Testing

struct MagicKeyCardWiringAcceptanceTests {
    static func card() throws -> String { try InputMenuWritesTests.source("MagicKeyCard.swift") }

    @Test func theBigKeysHaveTheSameHeightInBothStates() throws {
        let card = try Self.card()
        let key = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "var bigKey", in: card)))
        #expect(key.contains("KeyCap(symbol: trigger, size: MagicKeyLayout.cardKeyHeight, alone: 1)"), "\(key)")
        #expect(key.contains("MagicKeyCaps(chord: chord, height: MagicKeyLayout.cardKeyHeight)"), "\(key)")
        for change in [".padding(", ".frame(", ".scaleEffect("] { #expect(!key.contains(change), "a state's key gets another size by \(change): \(key)") }
    }

    @Test func noSixtyPointKeyAndNoLiteralKeyHeightsRemain() throws {
        let card = try Self.card().components(separatedBy: "\n").filter { !$0.contains(".font(.system(size:") }.joined(separator: "\n")
        for old in ["size: 60", "keySize: 60", "height: 52)", "height: 72)", "size: 72", "height: 22)", "size: 22,"] {
            #expect(!card.contains(old), "MagicKeyCard.swift still says \"\(old)\"")
        }
    }

    @Test func theWarningComesFromTheCoreAndTheSentenceAndTheExampleAreNotOnTheCard() throws {
        let card = try Self.card()
        #expect(card.contains("MagicKeyText.cardTakenOff("), "MagicKeyCard.swift doesn't call MagicKeyText.cardTakenOff(")
        for old in ["MagicKeyText.cardLine(", "MagicKeyText.cardExample(", "func example(", "\"translate\"", "cardNote", "cardWarning", "命令面板", "command panel", "arrow.right", "tr(\"例如 \"", "tr(\"例如", "\"e.g. \""] {
            #expect(!card.contains(old), "MagicKeyCard.swift still says \(old)")
        }
    }

    @Test func theCardNeverWritesTheCharacterOrTheChordAsALiteral() throws {
        let card = try Self.card()
        #expect(card.contains("config.commandTrigger"))
        #expect(card.contains("trigger"))
        #expect(!card.contains("\"~\"") && !card.contains("\"⌥␣\"") && !card.contains("\"⌥Space\""))
    }

    @Test func theCardHasItsNameTheHelpButtonAndChangeInOneRow() throws {
        let card = try Self.card()
        let summary = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "var summary", in: card)))
        let row = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "HStack", in: summary)))
        let name = try #require(row.range(of: "SettingsSpot.magicKey.title"), "no name in the row: \(row)")
        let help = try #require(row.range(of: "HelpMark(help:"), "no help button in the row: \(row)")
        let change = try #require(row.range(of: "tr(\"更换\", \"Change\")"), "no Change in the row: \(row)")
        #expect(name.lowerBound < help.lowerBound && help.lowerBound < change.lowerBound, "\(row)")
        #expect(card.contains("SettingsSpot.magicKey.help"), "the help isn't the magic key's own")
        #expect(card.contains("lit: true"), "the magic key's block isn't lit")
    }

    @Test func theKeyStandsInItsLightWithNoPlateAroundIt() throws {
        let card = try Self.card()
        #expect(!card.contains("keyboardFrame"), "the keyboard plate is still drawn")
        let keys = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "private var card", in: card)))
        let beam = try #require(keys.range(of: "MagicKeyBeam("), "no beam of light: \(keys)")
        #expect(keys[..<beam.lowerBound].contains("bigKey"), "the beam isn't the key's: \(keys)")
    }

    @Test func theTakenCardHasTheWarningTriangleThenOnePrimaryText() throws {
        let card = try Self.card()
        #expect(card.contains("exclamationmark.triangle.fill") && card.contains("Color.warningText"))
        #expect(!card.contains(".orange"), "the triangle is still .orange")
        #expect(card.contains("case let .taken"))
        let taken = try #require(card.range(of: "MagicKeyText.cardTakenOff("))
        let afterTaken = card[taken.lowerBound...].prefix(700)
        #expect(afterTaken.contains(".primary"), "cardTakenOff is not in the primary colour: \(afterTaken)")
        let line = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func taken(", in: card)))
        #expect(!line.contains("MagicKeyPalette.secondaryText") && !line.contains("MagicKeyText.sentences("), "a second sentence is still there: \(line)")
    }

    @Test func theKeysAreRenderedFromTheChordWithTheSpokenNameForVoiceOver() throws {
        let card = try Self.card()
        #expect(card.contains("MagicChord.spokenName("))
        #expect(!card.contains(".accessibilityValue(chord.map { MagicChord.name("))
    }
}
