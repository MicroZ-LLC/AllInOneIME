import Foundation
import Testing

struct MagicKeyRoundNineWiringAcceptanceTests {
    static func source(_ name: String) throws -> String { try InputMenuWritesTests.source(name) }

    static func window(_ text: String, around marker: String, before: Int = 0, after: Int) throws -> String {
        try MagicKeyPopoverWiringAcceptanceTests.window(text, around: marker, before: before, after: after)
    }

    static func block(after marker: String, in text: String) throws -> String {
        String(try #require(MagicChordWiringAcceptanceTests.braced(after: marker, in: text), "no block after \(marker)"))
    }

    @Test func whileTheCharacterRecordsTheFieldAndTheChipAreDimmedAndDisabled() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        let row = try Self.window(popover, around: "MagicChordRecorderField(dialog: dialog, settings: settings)", before: 120, after: 700)
        #expect(row.contains(".disabled(") && row.contains("recordingCharacter"), "the row is not disabled while the character records: \(row)")
        #expect(row.contains(".opacity(") && row.contains("MagicKeyLayout.dimmedOpacity"), "the row is not dimmed with MagicKeyLayout.dimmedOpacity: \(row)")
    }

    @Test func escToCancelStandsUnderTheCharacterRowWhileTheCharacterRecordsAndTheFooterUsesItOnlyForTheChord() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        let uses = MagicKeyRoundEightWiringAcceptanceTests.occurrences(of: "MagicKeyPopoverText\\.escToCancel", in: popover)
        #expect(uses.count == 2, "\(uses.count) uses of escToCancel, wanted the character's and the chord's")
        let footer = try Self.block(after: "var footer", in: popover)
        #expect(footer.contains("MagicKeyPopoverText.escToCancel") && footer.contains("MagicKeyPopoverText.footer"))
        #expect(!footer.contains("recordingCharacter"), "the footer says Esc for the character: \(footer)")
        let withoutFooter = popover.replacingOccurrences(of: footer, with: "")
        let note = try Self.window(withoutFooter, around: "MagicKeyPopoverText.escToCancel", before: 420, after: 360)
        #expect(note.contains("recordingCharacter"), "the character's Esc line is not tied to the character recording: \(note)")
        #expect(note.contains("MagicKeyLayout.footerFontSize") && note.contains("MagicKeyPalette.secondaryText"), "the character's Esc line is not the footer's size and colour: \(note)")
        let body = try Self.block(after: "var body", in: popover)
        let characterRow = try #require(body.range(of: "characterRow"), "no characterRow in the body")
        let combination = try #require(body.range(of: "caption(MagicKeyPopoverText.combination)"), "no combination caption")
        #expect(characterRow.lowerBound < combination.lowerBound, "the character row does not come before the combination caption")
        let between = body[characterRow.upperBound..<combination.lowerBound]
        #expect(between.contains("refusedCharacter") || between.contains("characterNote") || between.contains("escToCancel"), "nothing under the character row: \(between)")
    }

    @Test func theRefusedCharacterIsDrawnThroughChordInlineText() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        let refused = try Self.window(popover, around: "case let .characterRefused", after: 700)
        #expect(refused.contains("ChordInlineText.text(") && refused.contains("problemFontSize"), "\(refused)")
        #expect(!refused.contains("Text(message)"), "the refused character is still a plain Text: \(refused)")
    }

    @Test func theBordersOfTheUnselectedTilesAndTheChipUseThePaletteBorder() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        #expect(!popover.contains("Color.secondary.opacity(0.4)"), "a border is still Color.secondary.opacity(0.4)")
        for marker in ["private var tile", "var noneChoice", "private var chip"] {
            let body = try Self.block(after: marker, in: popover)
            #expect(body.contains("MagicKeyPalette.border"), "\(marker) does not use MagicKeyPalette.border: \(body)")
        }
        for marker in ["private var tile", "var noneChoice"] {
            let body = try Self.block(after: marker, in: popover)
            #expect(body.contains("Color.accentColor"), "\(marker) lost the accent border of the selected state")
        }
    }

    @Test func theCaretIsDrawnInTheLegibleCaretColourOfTheResolvedAccent() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        let caret = try Self.block(after: "struct BlinkingCaret", in: popover)
        #expect(caret.contains("MagicKeyPalette.caret"), "the caret does not use MagicKeyPalette.caret: \(caret)")
        #expect(caret.contains("controlAccentColor"), "the caret does not start from NSColor.controlAccentColor: \(caret)")
        #expect(!caret.contains("Color.accentColor") && !caret.contains(".fill(.tint)"), "the caret is still the accent colour: \(caret)")
        #expect(caret.contains("MagicKeyLayout.caretVisible(elapsed:") && caret.contains("accessibilityReduceMotion"))
    }

    @Test func theRecorderFieldHasNoSecondaryAndItsIdleBorderAndRemoveButtonUseThePalette() throws {
        let field = try Self.source("MagicChordRecorderField.swift")
        #expect(field.range(of: #"\.secondary\b"#, options: .regularExpression) == nil, "MagicChordRecorderField.swift still says .secondary")
        #expect(!field.contains("Color.secondary.opacity(0.4)"))
        let border = try Self.window(field, around: "strokeBorder(", before: 40, after: 200)
        #expect(border.contains("MagicKeyPalette.border") && border.contains("Color.accentColor"), "the idle border is not the palette's: \(border)")
        let xmark = try Self.window(field, around: "xmark.circle.fill", after: 200)
        #expect(xmark.contains("MagicKeyPalette.secondaryText"), "the ✕ is not in the palette's secondary text: \(xmark)")
    }

    @Test func theCardTriangleIsTheWarningColourAndTheTakenLinesAreFittedToTheCardLine() throws {
        let card = try Self.source("MagicKeyCard.swift")
        #expect(card.contains("MagicKeyPalette.warning"), "the triangle is not MagicKeyPalette.warning")
        #expect(!card.contains(".orange"), "the card still says .orange")
        #expect(card.contains("ChordInlineText.fitting("), "the card never fits a name")
        let fitted = try Self.window(card, around: "ChordInlineText.fitting(", before: 80, after: 320)
        #expect(fitted.contains("MagicKeyLayout.cardLineWidth"), "\(fitted)")
        for call in ["MagicKeyText.cardTakenOff(", "MagicKeyText.cardTaken(", "MagicKeyText.cardTakenNext("] {
            #expect(card.contains(call), "the card lost \(call)")
        }
    }

    @Test func theListenerReportsOnlyTheRecordersState() throws {
        let listener = try Self.source("MagicChordListener.swift")
        for gone in ["lastModifier", "kind(of", "Key.ModifierKind"] {
            #expect(!listener.contains(gone), "MagicChordListener.swift still has \(gone)")
        }
        #expect(listener.contains("(MagicChordRecorder.State) -> Void"), "the callback is not (MagicChordRecorder.State) -> Void")
    }

    @Test func theKeycapFaceComesFromThePalette() throws {
        let keyCap = try Self.source("KeyCap.swift")
        #expect(keyCap.contains("MagicKeyPalette.keyFaces"), "KeyCap.swift does not use MagicKeyPalette.keyFaces")
        #expect(keyCap.contains("OpenBoxGlyph") && !keyCap.contains("openBox("))
        #expect(!keyCap.contains("0x28 / 255.0"), "the face gradient is still private to KeyCap")
    }

    @Test func theCandidatePanelFooterKeycapAndTheWeekCardFootnoteDrawTheOpenBox() throws {
        let panel = try Self.source("CandidatePanel.swift")
        let draw = try Self.block(after: "static func drawKeycap(", in: panel)
        #expect(draw.contains("ChordInlineText.attributed(key"), "drawKeycap does not draw the label with ChordInlineText.attributed: \(draw)")
        let width = try Self.block(after: "static func smallKeycapWidth(", in: panel)
        #expect(width.contains("ChordInlineText.attributed("), "smallKeycapWidth does not measure the same attributed string: \(width)")
        let card = try Self.source("../AllInOneIMEMac/WeekStatsCard.swift")
        let uses = MagicKeyRoundEightWiringAcceptanceTests.occurrences(of: "ChordInlineText\\.attributed\\(", in: card)
        #expect(uses.count >= 2, "WeekStatsCard.swift draws and measures its footnote with \(uses.count) uses of ChordInlineText.attributed")
        let height = try Self.block(after: "func footnoteHeight(", in: card)
        #expect(height.contains("ChordInlineText.attributed("), "footnoteHeight does not measure with ChordInlineText.attributed: \(height)")
    }

    @Test func noSourceKnowsTheRemovedDeadCode() throws {
        let sources = try MagicKeyCapsWiringAcceptanceTests.sources()
        let library = StringCatalogTests.root.appendingPathComponent("Sources/AllInOneIMEMac")
        let names = try FileManager.default.contentsOfDirectory(atPath: library.path).filter { $0.hasSuffix(".swift") }
        #expect(!names.contains("RememberedChordTakers.swift"), "RememberedChordTakers.swift is still there")
        let all = sources.map { ($0.name, $0.text) } + (try names.map { ($0, try String(contentsOf: library.appendingPathComponent($0), encoding: .utf8)) })
        #expect(all.count > 100, "\(all.count) files read")
        for (name, text) in all {
            for gone in ["RememberedChordTakers", "UnseenChordStore", "saveOnly", "savedGuidance", "MagicKeyOpening.raycast", "MagicKeyOpening.alfred"] {
                #expect(!text.contains(gone), "\(name) still mentions \(gone)")
            }
            if name.hasPrefix("MagicKey") || name.hasPrefix("MagicChord") {
                #expect(text.range(of: #"\.(raycast|alfred)\b"#, options: .regularExpression) == nil, "\(name) still has .raycast or .alfred")
            }
        }
        let popoverText = try Self.source("../AllInOneIMEMac/MagicKeyPopoverText.swift")
        #expect(!popoverText.contains("func open("), "MagicKeyPopoverText.swift still has func open(")
        let flow = try Self.source("../AllInOneIMEMac/MagicKeyFlow.swift")
        #expect(!flow.contains("enum UseAnyway"), "MagicKeyFlow.UseAnyway is still there")
        let status = try Self.source("MagicChordStatus.swift")
        #expect(status.contains("MacChordTakers.system") && !status.contains("RememberedChordTakers"), "recheck does not use MacChordTakers.system")
        #expect(status.contains("frozen"), "MagicChordStatus.frozen is gone, recheck still needs it")
    }

    @Test func theRenderToolBuildsEachShotsDialogWithFixedTakersAndHasTheNewShots() throws {
        let images = try Self.source("MagicKeyImages.swift")
        #expect(images.contains("private struct FixedChordTakers: MagicChordTakers"), "FixedChordTakers is not a private struct of MagicKeyImages.swift")
        #expect(images.contains("MagicKeyDialog(settings: model, chordTakers: FixedChordTakers("), "the shots' dialog is not built with FixedChordTakers")
        for shot in ["popover-taken-long-name", "card-chord-taken-long-name", "card-none-taken-long-name"] {
            #expect(images.contains("\"\(shot)\""), "no shot \(shot)")
        }
        #expect(!images.contains("suggesting:"), "a shot still has a hint")
        #expect(images.contains("recommendedTakers"), "the first frame's recommendedTakers is gone")
    }
}
