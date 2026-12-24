import Foundation
import Testing

struct MagicKeyPopoverWiringAcceptanceTests {
    static func popover() throws -> String { try InputMenuWritesTests.source("MagicKeyPopover.swift") }
    static func field() throws -> String { try InputMenuWritesTests.source("MagicKeyRecorderField.swift") }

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

    @Test func noSourceFileUsesTheMeasuredTileWidth() throws {
        for (name, text) in try MagicKeyCapsWiringAcceptanceTests.sources() {
            #expect(!text.contains("characterTileWidth"), "\(name) still says characterTileWidth")
        }
    }

    @Test func theRecommendedChipShowsOnlyWhileTheOneCheckSaysOptionSpaceIsFree() throws {
        let popover = try Self.popover()
        #expect(popover.contains("dialog.suggestion != nil"))
        #expect(!popover.contains("!MagicChord.isRecommended(settings.config.magicChord)"), "the chip still hides on the saved combination alone")
        let guarded = try Self.window(popover, around: "dialog.suggestion != nil", after: 160)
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
        let refused = try Self.window(popover, around: "case let .refused", after: 700)
        #expect(refused.contains("problemFontSize") && refused.contains("problemText"), "the refused character's line: \(refused)")
        #expect(popover.contains("verdict.isProblem") && popover.contains("MagicKeyPalette.problemText"), "a problem verdict is not red")
        #expect(popover.contains("MagicKeyPalette.secondaryText"), "a result that is not a problem is not in the palette's secondary colour")
    }

    @Test func theFooterIsElevenPointsSecondaryAndKeepsItsPlace() throws {
        let popover = try Self.popover()
        #expect(popover.contains("MagicKeyLayout.footerFontSize"))
        let footer = try Self.window(popover, around: "MagicKeyPopoverText.footer", before: 120, after: 400)
        #expect(footer.contains("footerFontSize") && footer.contains("MagicKeyPalette.secondaryText"), "\(footer)")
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

    @Test func theRecorderFieldHasItsOwnSizeAndOnlyItsOwnRecordingMakesItLookActive() throws {
        let field = try Self.field()
        #expect(!field.contains("MagicKeyLayout.recorderWidth") && field.contains("MagicKeyLayout.recorderHeight"))
        #expect(!field.contains(".frame(height: 40)"))
        #expect(field.contains("dialog.stage == .recording"))
        let recording = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "var recording: Bool", in: field)))
        #expect(recording.filter { !$0.isWhitespace } == "{dialog.stage==.recording}", "another stage makes the field look like it records: \(recording)")
        #expect(field.contains("MagicKeyPopoverText.pressRecording"))
        #expect(field.contains("MagicChord.spokenName("))
    }

    @Test func theChipAndTheFieldFitOneRowAtTheWiderPopover() throws {
        let popover = try Self.popover()
        let row = try Self.window(popover, around: "MagicKeyRecorderField(dialog: dialog, settings: settings)", before: 120, after: 260)
        #expect(row.contains("HStack"), "the field and the chip are not in one row: \(row)")
        #expect(row.contains("chip"))
    }
}
