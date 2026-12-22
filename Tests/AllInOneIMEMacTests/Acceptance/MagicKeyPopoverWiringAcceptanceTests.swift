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

    @Test func theCharacterGroupIsOneTopAlignedRowWithTheCharacterTile() throws {
        let popover = try Self.popover()
        #expect(popover.contains("HStack(alignment: .top, spacing: MagicKeyLayout.tileGap)"))
        #expect(popover.contains(".fixedSize(horizontal: false, vertical: true)"))
        #expect(popover.contains("maxHeight: .infinity"))
        #expect(popover.contains("MagicKeyLayout.characterTileMinWidth"))
        #expect(popover.contains("MagicKeyLayout.characterKeySize"))
        #expect(!popover.contains("size: 34"))
    }

    @Test func theCharacterTileSizesItselfFromBothLabelsAndNoMeasuredWidthRemains() throws {
        let popover = try Self.popover()
        #expect(!popover.contains("characterTileWidth"))
        let layout = try InputMenuWritesTests.source("../AllInOneIMEMac/MagicKeyLayout.swift")
        #expect(!layout.contains("characterTileWidth"))
        let tile = try #require(MagicChordWiringAcceptanceTests.braced(after: "private var tile", in: popover))
        let label = try #require(MagicChordWiringAcceptanceTests.braced(after: "func tileLabel(", in: popover))
        let both = String(tile) + String(label)
        #expect(both.contains("ZStack"), "the label area is not a ZStack")
        #expect(Self.count("MagicKeyPopoverText.atLineStart", in: both) >= 1 && Self.count("MagicKeyPopoverText.pressCharacter", in: both) >= 1)
        #expect(Self.count(".font(.caption2)", in: both) >= 2, "both labels use .caption2")
        #expect(Self.count(".lineLimit(1)", in: both) >= 2)
        #expect(Self.count(".fixedSize()", in: both) >= 2)
        #expect(both.contains(".hidden()"))
        #expect(both.contains(".accessibilityHidden(true)"))
        #expect(both.contains("minWidth: MagicKeyLayout.characterTileMinWidth"))
        #expect(both.contains("MagicKeyLayout.tileSidePadding"))
        #expect(!both.contains(".frame(width: width)"))
    }

    static func count(_ needle: String, in text: String) -> Int { text.components(separatedBy: needle).count - 1 }

    @Test func noSourceFileUsesTheMeasuredTileWidth() throws {
        for (name, text) in try MagicKeyCapsWiringAcceptanceTests.sources() {
            #expect(!text.contains("characterTileWidth"), "\(name) still says characterTileWidth")
        }
    }

    @Test func theCharacterTileSpeaksTheCharacterInUseOrNoneAndCanBeSelected() throws {
        let popover = try Self.popover()
        let tile = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "private var tile", in: popover)))
        let value = try #require(tile.components(separatedBy: "\n").first { $0.contains(".accessibilityValue(") }, "the tile has no VoiceOver value")
        #expect(value.contains("MagicKeyNames.spoken(trigger)"), "the tile does not speak its character: \(value)")
        #expect(value.range(of: #"MagicKeyPopoverText\.none\b"#, options: .regularExpression) != nil, "the tile never says None to VoiceOver: \(value)")
        #expect(tile.contains(".accessibilityAddTraits(") && tile.contains(".isSelected"))
    }

    @Test func theCharacterTileShowsTheCharacterInUseNeverDimmedAndAnEmptyKeycapOtherwise() throws {
        let popover = try Self.popover()
        #expect(!popover.contains("dimmed:"), "the character tile is still dimmed by the character being off")
        #expect(popover.range(of: #"KeyCap\(symbol:[^\n]*"""#, options: .regularExpression) != nil, "the keycap is not empty while the character records")
        #expect(popover.range(of: #"KeyCap\(symbol:[^\n]*trigger"#, options: .regularExpression) != nil, "the tile no longer shows the stored character")
        for line in popover.components(separatedBy: "\n") where line.range(of: #"MagicKeyPopoverText\.none\b"#, options: .regularExpression) != nil {
            #expect(line.contains("accessibility"), "the label says None while the character is off: \(line)")
        }
        #expect(!popover.contains("Color.secondary.opacity(0.4)"), "a border is still a faint secondary")
        #expect(popover.contains("MagicKeyPalette.border"))
    }

    @Test func aClickOnTheCharacterTileAlwaysStartsRecording() throws {
        let tile = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "private var tile", in: Self.popover())))
        let click = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "Button", in: tile)))
        #expect(click.filter { !$0.isWhitespace } == "{dialog.startRecordingCharacter()}", "a click does something else: \(click)")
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
        let refused = try Self.window(popover, around: "case let .characterRefused", after: 700)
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
