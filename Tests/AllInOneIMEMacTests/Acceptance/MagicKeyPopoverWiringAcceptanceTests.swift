import Foundation
import Testing

struct MagicKeyPopoverWiringAcceptanceTests {
    static func popover() throws -> String { try InputMenuWritesTests.source("MagicKeyPopover.swift") }
    static func field() throws -> String { try InputMenuWritesTests.source("MagicChordRecorderField.swift") }

    static func window(_ text: String, around marker: String, before: Int = 0, after: Int) throws -> String {
        let range = try #require(text.range(of: marker), "no \(marker)")
        let start = text.index(range.lowerBound, offsetBy: -min(before, text.distance(from: text.startIndex, to: range.lowerBound)))
        return String(text[start...].prefix(before + after))
    }

    @Test func theWidthAndThePaddingsComeFromTheLayout() throws {
        let popover = try Self.popover()
        #expect(popover.contains(".frame(width: MagicKeyLayout.popoverWidth)"))
        #expect(!popover.contains("width: 380") && !popover.contains(".padding(14)"))
        #expect(popover.contains("MagicKeyLayout.popoverBottomPadding"))
        #expect(popover.contains("MagicKeyLayout.popoverPadding"))
        #expect(!popover.contains("height: 330") && !popover.contains(".frame(height:"))
    }

    @Test func theCharacterGroupIsOneTopAlignedRowOfTwoTilesOfTheSameHeight() throws {
        let popover = try Self.popover()
        #expect(popover.contains("HStack(alignment: .top, spacing: MagicKeyLayout.tileGap)"))
        #expect(popover.contains(".fixedSize(horizontal: false, vertical: true)"))
        #expect(popover.contains("maxHeight: .infinity"))
        #expect(popover.contains("MagicKeyLayout.noneTileMinWidth"))
        #expect(popover.contains("MagicKeyLayout.characterKeySize"))
        #expect(!popover.contains("size: 34"))
    }

    @Test func theCharacterTileHasOneFixedWidthForBothOfItsLabels() throws {
        let popover = try Self.popover()
        #expect(popover.contains("MagicKeyLayout.characterTileWidth(labels:"))
        let labels = try Self.window(popover, around: "characterTileWidth(labels:", after: 200)
        #expect(labels.contains("MagicKeyPopoverText.atLineStart") && labels.contains("MagicKeyPopoverText.pressCharacter"), "\(labels)")
        #expect(popover.contains(".caption2"))
        #expect(popover.contains("MagicKeyLayout.tileSidePadding"))
    }

    @Test func theCharacterTileShowsTheStoredCharacterNeverDimmedAndEmptyWhileRecording() throws {
        let popover = try Self.popover()
        #expect(!popover.contains("dimmed:"), "the character tile is still dimmed by the character being off")
        #expect(popover.range(of: #"KeyCap\(symbol:[^\n]*"""#, options: .regularExpression) != nil, "the keycap is not empty while the character records")
        #expect(popover.range(of: #"KeyCap\(symbol:[^\n]*trigger"#, options: .regularExpression) != nil, "the tile no longer shows the stored character")
        for line in popover.components(separatedBy: "\n") where line.contains("MagicKeyPopoverText.none") && !line.contains("noneChoice") {
            #expect(line.contains("accessibility"), "the label says None while the character is off: \(line)")
        }
        #expect(popover.contains("Color.secondary.opacity(0.4)"))
    }

    @Test func clickingTheCharacterTileWhileItIsOffTurnsItBackOn() throws {
        let popover = try Self.popover()
        #expect(popover.contains("dialog.chooseCharacter()"))
        #expect(popover.contains("dialog.startRecordingCharacter()"))
        let click = try Self.window(popover, around: "dialog.chooseCharacter()", before: 220, after: 220)
        #expect(click.contains("characterOn"), "chooseCharacter() is not tied to the character being off: \(click)")
    }

    @Test func theNoneTileIsARoundedRectangleLikeTheCharacterTile() throws {
        let popover = try Self.popover()
        let body = try #require(MagicChordWiringAcceptanceTests.braced(after: "var noneChoice", in: popover))
        #expect(!body.contains("Capsule"), "the None choice is still a capsule")
        #expect(body.contains("RoundedRectangle(cornerRadius: 10"))
        #expect(body.contains("MagicKeyLayout.noneTileMinWidth"))
        #expect(body.contains("MagicKeyPopoverText.noneChoice"))
        #expect(body.contains("dialog.chooseNone()"))
        #expect(body.contains("Color.accentColor.opacity(0.15)"))
    }

    @Test func theRecommendedChipShowsOnlyWhileTheSavedChordIsNotTheRecommendedOne() throws {
        let popover = try Self.popover()
        #expect(popover.contains("!MagicChord.isRecommended(settings.config.magicChord)"))
        let guarded = try Self.window(popover, around: "!MagicChord.isRecommended(", after: 160)
        #expect(guarded.contains("chip"), "the chip is not what the check guards: \(guarded)")
        #expect(popover.contains("MagicKeyPalette.recommendedText"))
    }

    @Test func everyRedLineUsesThePaletteAtTwelvePointsAndNeverPlainRed() throws {
        let popover = try Self.popover()
        for old in ["Color.red", ".foregroundStyle(.red)", "foregroundColor(.red)", "foregroundStyle(Color.red"] {
            #expect(!popover.contains(old), "MagicKeyPopover.swift still says \(old)")
        }
        #expect(popover.contains("MagicKeyPalette.problemText"))
        #expect(popover.contains("MagicKeyLayout.problemFontSize"))
        let refused = try Self.window(popover, around: "case let .characterRefused", after: 700)
        #expect(refused.contains("problemFontSize") && refused.contains("problemText"), "the refused character's line: \(refused)")
        let verdict = try Self.window(popover, around: "case let .verdict(verdict) = dialog.stage", after: 700)
        #expect(verdict.contains("problemFontSize") && verdict.contains("problemText") && verdict.contains("isProblem"), "\(verdict)")
        #expect(verdict.contains(".secondary"), "a result that is not a problem is not 12 pt secondary: \(verdict)")
    }

    @Test func theFooterIsElevenPointsSecondaryAndHiddenWhileARedLineShows() throws {
        let popover = try Self.popover()
        #expect(popover.contains("MagicKeyLayout.footerFontSize"))
        let footer = try Self.window(popover, around: "MagicKeyPopoverText.footer", before: 420, after: 240)
        #expect(footer.contains("characterRefused"), "the footer is not hidden for a refused character: \(footer)")
        #expect(footer.contains("isProblem"), "the footer is not hidden for a problem verdict: \(footer)")
        #expect(footer.contains("footerFontSize") && footer.contains(".secondary"))
        let after = try Self.window(popover, around: "MagicKeyPopoverText.footer", after: 200)
        #expect(!after.contains(".font(.caption)"), "the old footer font stays: \(after)")
    }

    @Test func everyButtonUsesOneSharedStyleWithTheLayoutNumbersAndPickAnotherIsTheProminentOne() throws {
        let popover = try Self.popover()
        for old in [".buttonStyle(.bordered)", ".buttonStyle(.borderedProminent)", "borderedProminent"] {
            #expect(!popover.contains(old), "MagicKeyPopover.swift still says \(old)")
        }
        let all = try Self.sourcesOfTheMagicKey()
        for constant in ["buttonHeight", "buttonFontSize", "buttonSidePadding", "buttonGap"] {
            #expect(all.contains("MagicKeyLayout.\(constant)"), "no source uses MagicKeyLayout.\(constant)")
        }
        let another = try Self.window(popover, around: "MagicKeyPopoverText.tryAnother", after: 260)
        #expect(another.contains("prominent: true"), "Pick another is not the prominent button: \(another)")
        let anyway = try Self.window(popover, around: "MagicKeyPopoverText.useAnyway", after: 260)
        #expect(!anyway.contains("prominent: true"), "Use anyway is prominent: \(anyway)")
        let opens = try Self.window(popover, around: "opens.title", after: 260)
        #expect(!opens.contains("prominent: true"), "the Open button is prominent: \(opens)")
        #expect(popover.contains("MagicKeyLayout.buttonGap"))
    }

    static func sourcesOfTheMagicKey() throws -> String {
        try MagicKeyCapsWiringAcceptanceTests.sources().map { $0.text }.joined(separator: "\n")
    }

    @Test func theRecorderFieldHasItsOwnSizeAndTheCharacterRecordingNeverMakesItLookActive() throws {
        let field = try Self.field()
        #expect(field.contains("MagicKeyLayout.recorderWidth") && field.contains("MagicKeyLayout.recorderHeight"))
        #expect(!field.contains(".frame(height: 40)"))
        #expect(field.contains("dialog.stage == .recording"))
        #expect(!field.contains("recordingCharacter"), "the recorder field looks at the character recording")
        #expect(field.contains("MagicKeyPopoverText.press"))
        #expect(field.contains("MagicChord.spokenName("))
    }

    @Test func theChipAndTheFieldFitOneRowAtTheWiderPopover() throws {
        let popover = try Self.popover()
        let row = try Self.window(popover, around: "MagicChordRecorderField(dialog: dialog, settings: settings)", before: 120, after: 260)
        #expect(row.contains("HStack"), "the field and the chip are not in one row: \(row)")
        #expect(row.contains("chip"))
    }
}
