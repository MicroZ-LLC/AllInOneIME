import Foundation
import Testing

struct MagicKeyCardWiringAcceptanceTests {
    static func card() throws -> String { try InputMenuWritesTests.source("MagicKeyCard.swift") }

    @Test func theBigKeysSitInAFixedAreaOfTheSameHeightInBothStates() throws {
        let card = try Self.card()
        #expect(card.contains(".frame(width: MagicKeyLayout.cardKeyArea)"))
        #expect(card.contains("KeyCap(symbol: trigger, size: MagicKeyLayout.cardKeyHeight, alone: 1)"))
        #expect(card.contains("MagicKeyCaps(chord: chord, height: MagicKeyLayout.cardKeyHeight)"))
        #expect(card.contains("keySize: MagicKeyLayout.cardKeyHeight"))
        #expect(card.contains("MagicKeyLayout.cardExampleKeyHeight"))
    }

    @Test func noSixtyPointKeyAndNoLiteralKeyHeightsRemain() throws {
        let card = try Self.card()
        for old in ["size: 60", "keySize: 60", "height: 52)", "height: 22)", "size: 22,"] {
            #expect(!card.contains(old), "MagicKeyCard.swift still says \"\(old)\"")
        }
    }

    @Test func theTextsComeFromTheCoreAndTheOldHintRowIsGone() throws {
        let card = try Self.card()
        for call in ["MagicKeyText.cardLine(", "MagicKeyText.cardExample(", "MagicKeyText.cardTakenOff("] {
            #expect(card.contains(call), "MagicKeyCard.swift doesn't call \(call)")
        }
        for old in ["cardNote", "cardWarning", "命令面板", "command panel", "arrow.right", "tr(\"例如 \"", "tr(\"例如", "\"e.g. \""] {
            #expect(!card.contains(old), "MagicKeyCard.swift still says \(old)")
        }
    }

    @Test func theCardNeverWritesTheCharacterOrTheChordAsALiteral() throws {
        let card = try Self.card()
        #expect(card.contains("config.commandTrigger"))
        #expect(card.contains("trigger"))
        #expect(!card.contains("\"~\"") && !card.contains("\"⌥␣\"") && !card.contains("\"⌥Space\""))
    }

    @Test func theExampleLineKeepsTheMonospacedTranslateAndNeverAddsTheCharacter() throws {
        let card = try Self.card()
        #expect(card.contains("translate") && card.contains(".monospaced()"))
        let example = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func example(", in: card)))
        #expect(!example.contains("trigger") && !example.contains("cardAlsoCharacter"), "the example still names the character: \(example)")
        #expect(!example.contains("\"·\""), "the example still has a second part: \(example)")
    }

    @Test func theTakenCardHasTheWarningTriangleThenOnePrimaryText() throws {
        let card = try Self.card()
        #expect(card.contains("exclamationmark.triangle.fill") && card.contains("MagicKeyPalette.warning"))
        #expect(!card.contains(".orange"), "the triangle is still .orange")
        #expect(card.contains("case let .taken"))
        let taken = try #require(card.range(of: "MagicKeyText.cardTakenOff("))
        let afterTaken = card[taken.lowerBound...].prefix(700)
        #expect(afterTaken.contains(".primary"), "cardTakenOff is not in the primary colour: \(afterTaken)")
        let line = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func taken(", in: card)))
        #expect(!line.contains("MagicKeyPalette.secondaryText") && !line.contains("MagicKeyText.sentences("), "a second sentence is still there: \(line)")
    }

    @Test func theCardLineIsSecondary() throws {
        let card = try Self.card()
        let line = try #require(card.range(of: "MagicKeyText.cardLine("))
        #expect(card[line.lowerBound...].prefix(500).contains("MagicKeyPalette.secondaryText"))
    }

    @Test func theKeysAreRenderedFromTheChordWithTheSpokenNameForVoiceOver() throws {
        let card = try Self.card()
        #expect(card.contains("MagicChord.spokenName("))
        #expect(!card.contains(".accessibilityValue(chord.map { MagicChord.name("))
    }

    @Test func theCardRowIsTopAlignedSoTheTitleSitsAtOneFixedPlace() throws {
        let card = try Self.card()
        #expect(card.contains("HStack(alignment: .top, spacing: 16)"))
        #expect(!card.contains("HStack(alignment: .center, spacing: 16)"))
        #expect(card.contains(".frame(width: MagicKeyLayout.cardKeyArea)"))
    }
}
