import Foundation
import Testing

struct MagicKeyRoundEightWiringAcceptanceTests {
    static func source(_ name: String) throws -> String { try InputMenuWritesTests.source(name) }

    static func window(_ text: String, around marker: String, before: Int = 0, after: Int) throws -> String {
        try MagicKeyPopoverWiringAcceptanceTests.window(text, around: marker, before: before, after: after)
    }

    static func occurrences(of pattern: String, in text: String) -> [String] {
        var found: [String] = []
        var from = text.startIndex
        while let range = text.range(of: pattern, options: .regularExpression, range: from..<text.endIndex) {
            found.append(String(text[range]))
            from = range.upperBound
        }
        return found
    }

    @Test func theVerdictTextIsDrawnThroughChordInlineTextWithTheSpokenLabel() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        #expect(popover.contains("ChordInlineText.text("))
        #expect(!popover.contains("Text(verdict.text)"), "the verdict text is still a plain Text")
        #expect(popover.contains("ChordInlineText.text(verdict.text"))
        #expect(popover.contains("ChordInlineText.spoken(") && popover.contains("accessibilityLabel"))
        #expect(popover.contains("MagicKeyLayout.problemFontSize"))
    }

    @Test func theCardTextsGoThroughChordInlineTextWithTheSpokenLabelAndTheTakenCardHasTheOffText() throws {
        let card = try Self.source("MagicKeyCard.swift")
        #expect(card.contains("ChordInlineText.text("))
        #expect(card.contains("ChordInlineText.spoken("))
        #expect(card.contains("accessibilityLabel(ChordInlineText.spoken("), "the VoiceOver label is not ChordInlineText.spoken")
        #expect(card.contains("MagicKeyText.cardTakenOff("))
        let line = try Self.window(card, around: "MagicKeyText.cardLine(", before: 200, after: 400)
        #expect(line.contains("ChordInlineText.text("), "the card line is not drawn through ChordInlineText: \(line)")
        let taken = try Self.window(card, around: "MagicKeyText.cardTakenOff(", before: 200, after: 700)
        #expect(taken.contains("ChordInlineText.text("), "the taken text is not drawn through ChordInlineText: \(taken)")
    }

    @Test func theTakenCardShowsOnlyTheOffText() throws {
        let card = try Self.source("MagicKeyCard.swift")
        let taken = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func taken(", in: card)))
        #expect(taken.contains("cardTakenOff("))
        for gone in ["commandTriggerOn", "cardTaken(", "cardTakenNext(", "MagicKeyText.sentences("] {
            #expect(!taken.contains(gone), "the taken card still has \(gone)")
        }
        #expect(taken.contains("exclamationmark.triangle.fill") && taken.contains("MagicKeyPalette.warning") && !taken.contains(".orange"))
    }

    @Test func noMagicKeyTextIsPlainSecondaryAnyMore() throws {
        for name in ["MagicKeyCard.swift", "MagicKeyPopover.swift"] {
            let text = try Self.source(name)
            for old in [".foregroundStyle(.secondary)", ".foregroundColor(.secondary)", ".foregroundStyle(Color.secondary)"] {
                #expect(!text.contains(old), "\(name) still says \(old)")
            }
            #expect(text.contains("Color.magicKey(MagicKeyPalette.secondaryText)"), "\(name) never uses the palette's secondary text")
        }
    }

    @Test func theCardsSecondaryTextsUseThePalette() throws {
        let card = try Self.source("MagicKeyCard.swift")
        let example = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func example(", in: card)))
        #expect(Self.occurrences(of: #"MagicKeyPalette\.secondaryText"#, in: example).count >= 1, "the e.g. text: \(example)")
        #expect(!example.contains(".secondary)"), "\(example)")
    }

    @Test func theRecorderFieldHasNoPlainSecondary() throws {
        let field = try Self.source("MagicKeyRecorderField.swift")
        #expect(field.range(of: #"\.secondary\b"#, options: .regularExpression) == nil, "MagicKeyRecorderField.swift still says .secondary")
        #expect(field.contains("MagicKeyPalette.secondaryText"), "the placeholder texts do not use the palette")
    }

    @Test func theProminentButtonUsesTheProminentFill() throws {
        let style = try Self.source("MagicKeyStyle.swift")
        #expect(style.contains("MagicKeyPalette.prominentFill"), "\(style)")
        #expect(!style.contains("prominent ? Color.accentColor"), "the prominent button still fills with the accent colour")
    }

    @Test func theNewSourceFileIsTheOnlyPlaceThatDrawsTheInlineText() throws {
        let inline = try InputMenuWritesTests.source("../AllInOneIMEMac/ChordInlineText.swift")
        #expect(inline.contains("enum ChordInlineText") && inline.contains("func spoken("))
        #expect(!inline.contains("openBoxWeight"), "ChordInlineText still has openBoxWeight")
    }

    static func plainText(before marker: String, in text: String) throws -> Bool {
        let range = try #require(text.range(of: marker), "no \(marker)")
        let start = text.index(range.lowerBound, offsetBy: -min(160, text.distance(from: text.startIndex, to: range.lowerBound)))
        return text[start..<range.lowerBound].range(of: #"(?<![A-Za-z])Text\("#, options: .regularExpression) != nil
    }

    @Test func theCustomCommandsFooterAndTheGeneralSummaryAreDrawnThroughChordInlineText() throws {
        let window = try Self.source("SettingsWindow.swift")
        #expect(!(try Self.plainText(before: "MagicKeyText.customCommandsFooter(", in: window)), "the footer is still in a plain Text(")
        #expect(!(try Self.plainText(before: "MagicKeyText.commandsSummary(", in: window)), "the summary is still built inside a plain Text(")
        #expect(window.range(of: #"(?<![A-Za-z])Text\(commandsSummary"#, options: .regularExpression) == nil, "the summary is still shown with a plain Text(")
        let general = try Self.source("SettingsGeneral.swift")
        #expect(general.range(of: #"(?<![A-Za-z])Text\(commandsSummary"#, options: .regularExpression) == nil, "General shows the summary with a plain Text(")
        #expect(general.contains("ChordText(commandsSummary"), "General doesn't draw the summary with the inline keys")
        let helpers = try MagicKeyCapsWiringAcceptanceTests.sources().filter {
            !["MagicKeyCard.swift", "MagicKeyPopover.swift"].contains($0.name) && $0.text.contains("ChordInlineText.text(")
        }
        #expect(!helpers.isEmpty, "no view outside the card and the popover draws ChordInlineText.text(")
        #expect(helpers.contains { $0.text.contains("ChordInlineText.spoken(") && $0.text.contains("accessibilityLabel") }, "no spoken VoiceOver label")
    }}
