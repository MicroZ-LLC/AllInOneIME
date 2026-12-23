import Foundation
import Testing

struct MagicKeyRoundTenWiringAcceptanceTests {
    static func source(_ name: String) throws -> String { try InputMenuWritesTests.source(name) }

    static func window(_ text: String, around marker: String, before: Int = 0, after: Int) throws -> String {
        try MagicKeyPopoverWiringAcceptanceTests.window(text, around: marker, before: before, after: after)
    }

    static func lines(_ text: String, containing part: String) -> [String] {
        text.components(separatedBy: "\n").filter { $0.contains(part) }
    }

    static func matches(_ pattern: String, in text: String) -> [String] {
        MagicKeyRoundEightWiringAcceptanceTests.occurrences(of: pattern, in: text)
    }

    @Test func theWholeFieldIsTheRecordButton() throws {
        let field = try Self.source("MagicKeyRecorderField.swift")
        let button = try Self.window(field, around: "dialog.startRecording()", after: 420)
        #expect(button.contains(".padding(.horizontal, 10)"), "\(button)")
        #expect(button.contains(".frame(height: MagicKeyLayout.recorderHeight)") && button.contains(".contentShape(Rectangle())"), "\(button)")
        #expect(field.contains(".fixedSize(horizontal: true, vertical: false)"))
    }

    @Test func bothSlotsAreOneLineAndExactlyTheSlotHeightTall() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        let uses = Self.matches(#"MagicKeyLayout\.slotHeight"#, in: popover)
        let helper = Self.matches(#"(?m)^\s*(private )?(@ViewBuilder )?(private )?func slot\b"#, in: popover)
        #expect(uses.count >= 2 || (!helper.isEmpty && Self.matches(#"\bslot\s*[({]"#, in: popover).count >= 3), "slotHeight is not used for both slots: \(uses.count)")
        let slot = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func slot", in: popover), "no func slot"))
        let exact = slot.contains("minHeight: MagicKeyLayout.slotHeight") && slot.contains("maxHeight: MagicKeyLayout.slotHeight")
            || slot.range(of: #"(?<![A-Za-z])height: MagicKeyLayout\.slotHeight"#, options: .regularExpression) != nil
        #expect(exact, "the slot is not exactly slotHeight tall (min and max, or height): \(slot)")
        #expect(slot.contains(".lineLimit(1)"), "the slot is not one line: \(slot)")
    }

    @Test func theFooterIsNoLongerHiddenByAProblem() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        #expect(!popover.contains("showsProblem"), "showsProblem is still there")
    }

    @Test func aWarningVerdictIsTheCardsWarningStyleAndOtherProblemsStayRed() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        #expect(popover.contains("verdict.warning"), "the popover never looks at verdict.warning")
        let triangle = try Self.window(popover, around: "exclamationmark.triangle.fill", before: 260, after: 760)
        #expect(triangle.contains("Color.magicKey(MagicKeyPalette.warning)"), "the triangle is not the palette's warning colour: \(triangle)")
        #expect(triangle.contains(".accessibilityHidden(true)"), "the triangle is read to VoiceOver: \(triangle)")
        #expect(triangle.contains("HStack(alignment: .firstTextBaseline, spacing: 6)"), "the warning row is not the card's: \(triangle)")
        #expect(triangle.contains("ChordInlineText.text(") && triangle.contains("MagicKeyLayout.problemFontSize"), "\(triangle)")
        #expect(triangle.contains(".primary"), "the warning text is not primary: \(triangle)")
        #expect(popover.contains("MagicKeyPalette.problemText") && popover.contains("verdict.isProblem"), "the red style is gone")
        #expect(popover.contains("MagicKeyPalette.secondaryText"))
        #expect(!popover.contains(".orange"))
    }

    @Test func aWarningLineStillSpeaksTheFullSentence() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        #expect(popover.contains("ChordInlineText.spoken(verdict.spoken ?? verdict.text"), "the verdict's label is not ChordInlineText.spoken(verdict.spoken ?? verdict.text")
        #expect(popover.contains(".accessibilityLabel("))
    }

    @Test func theFieldAndTheChipSitInOneRowOfGapTenWithTheFieldFirst() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        let row = try Self.window(popover, around: "MagicKeyRecorderField(dialog: dialog, settings: settings)", before: 80, after: 240)
        #expect(row.contains("HStack(spacing: 10)"), "the row is not HStack(spacing: 10): \(row)")
        let field = try #require(row.range(of: "MagicKeyRecorderField("))
        let chip = try #require(row.range(of: "chip"), "no chip in the row: \(row)")
        #expect(field.lowerBound < chip.lowerBound, "the chip is not after the field")
        #expect(!row.contains("Spacer(") && !row.contains("maxWidth: .infinity"), "something pushes the chip away from the field: \(row)")
    }

    @Test func theRecorderFieldHasNoFixedWidthAndHugsItsContent() throws {
        let field = try Self.source("MagicKeyRecorderField.swift")
        for gone in ["recorderWidth", "maxWidth: .infinity", "minimumScaleFactor"] {
            #expect(!field.contains(gone), "MagicKeyRecorderField.swift still has \(gone)")
        }
        #expect(field.contains(".fixedSize("), "the field is not sized to its content")
        #expect(field.contains("MagicKeyLayout.recorderHeight"))
        let text = try Self.window(field, around: "MagicKeyPopoverText.pressRecording", after: 360)
        #expect(text.contains(".lineLimit(1)") && text.contains(".fixedSize()"), "the placeholder is not one line at its natural width: \(text)")
    }

    @Test func theCardKeepsItsTitleAtOneFixedPlace() throws {
        let card = try Self.source("MagicKeyCard.swift")
        #expect(card.contains("HStack(alignment: .top, spacing: 16)"))
        #expect(!card.contains("HStack(alignment: .center, spacing: 16)"))
        #expect(card.contains(".padding(.top, MagicKeyLayout.cardTextTop)"), "the summary has no top padding from the layout")
    }

    @Test func theVerdictCarriesAWarningFlagAndTheTurnOffFailedVerdictSetsIt() throws {
        let dialog = try Self.source("MagicKeyDialog.swift")
        let verdict = try #require(MagicChordWiringAcceptanceTests.braced(after: "struct MagicKeyVerdict", in: dialog))
        #expect(verdict.range(of: #"var warning(: Bool)? = false"#, options: .regularExpression) != nil, "MagicKeyVerdict.warning is missing")
        let turned = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func turnedOff(", in: dialog)))
        #expect(turned.contains("warning: true") && turned.contains("isProblem: true") && turned.contains("saved: true"), "\(turned)")
        #expect(turned.contains("opens: .keyboardShortcuts") && turned.contains("buttons: []") && turned.contains("spoken:"), "\(turned)")
        #expect(Self.matches(#"warning: true"#, in: dialog).count == 1, "more than one verdict is a warning")
    }

    @Test func theTurnOffFailedLineIsFittedToTheWarningLineAndTheTakenLineToThePopoverLine() throws {
        let dialog = try Self.source("MagicKeyDialog.swift")
        let turned = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func turnedOff(", in: dialog)))
        #expect(turned.contains("ChordInlineText.fitting(") && turned.contains("MagicKeyLayout.popoverWarningLineWidth"), "\(turned)")
        #expect(!turned.contains("MagicKeyLayout.popoverLineWidth"), "the turn-off-failed line is fitted to the full line: \(turned)")
        let taken = try Self.window(dialog, around: "MagicKeyText.takenReason(", before: 350, after: 350)
        #expect(taken.contains("ChordInlineText.fitting(") && taken.contains("MagicKeyLayout.popoverLineWidth"), "\(taken)")
    }

    @Test func theSpaceKeycapLegendUsesTheKeycapWidthFactor() throws {
        let keyCap = try Self.source("KeyCap.swift")
        #expect(keyCap.contains("OpenBoxGlyph.keycapWidthFactor"), "KeyCap.swift does not use OpenBoxGlyph.keycapWidthFactor")
        let glyph = try Self.source("../AllInOneIMEMac/OpenBoxGlyph.swift")
        #expect(glyph.range(of: #"static let keycapWidthFactor: CGFloat = 1\.5"#, options: .regularExpression) != nil)
        #expect(glyph.range(of: #"static let minimumStroke: CGFloat = 1\.5"#, options: .regularExpression) != nil)
        #expect(!glyph.contains("minimumStroke(size:"))
    }

    @Test func theLayoutHasTheNewConstantsAndNoRecorderWidth() throws {
        let layout = try Self.source("../AllInOneIMEMac/MagicKeyLayout.swift")
        #expect(!layout.contains("recorderWidth"))
        #expect(layout.range(of: #"slotHeight: CGFloat = 16"#, options: .regularExpression) != nil)
        #expect(layout.range(of: #"cardTextTop: CGFloat = 2"#, options: .regularExpression) != nil)
        #expect(layout.range(of: #"popoverWarningLineWidth: CGFloat = popoverLineWidth - 20"#, options: .regularExpression) != nil)
        #expect(layout.contains("isSpace ? 3 * height : height"))
    }

    @Test func noSourceKnowsTheRemovedNames() throws {
        let library = StringCatalogTests.root.appendingPathComponent("Sources/AllInOneIMEMac")
        let names = try FileManager.default.contentsOfDirectory(atPath: library.path).filter { $0.hasSuffix(".swift") }
        let all = try MagicKeyCapsWiringAcceptanceTests.sources().map { ($0.name, $0.text) }
            + names.map { ($0, try String(contentsOf: library.appendingPathComponent($0), encoding: .utf8)) }
        #expect(all.count > 100, "\(all.count) files")
        for (name, text) in all {
            for gone in ["recorderWidth", "minimumStroke(size:", "showsProblem", "Press a key combination"] {
                #expect(!text.contains(gone), "\(name) still has \(gone)")
            }
        }
    }

    @Test func theRenderToolHasTheNewShotsAndTheLongerName() throws {
        let images = try Self.source("MagicKeyImages.swift")
        for shot in ["popover-taken-longer-name", "card-chord-taken-longer-name"] {
            #expect(images.contains("\"\(shot)\""), "no shot \(shot)")
        }
        #expect(images.contains("Contoso Remote Desktop Connection Manager Enterprise") && images.contains("com.contoso.remotedesktop"))
        #expect(images.contains("\"card-chord-taken-input-source\""), "no shot card-chord-taken-input-source")
        #expect(images.contains(".systemHotkey(ids: [60])") && images.contains("SymbolicHotkeys.displayName(id: 60"), "the input source shot is not taken by macOS's shortcut 60")
        #expect(images.contains(".control"), "the input source shot has no ⌃ chord")
        for shot in MagicKeyImagesWiringAcceptanceTests.states { #expect(images.contains("\"\(shot)\""), "the shot \(shot) is gone") }
    }

    @Test func theSettingsSearchResultsDrawOnlyTheTitleAndThePlaceOfASpot() throws {
        let window = try Self.source("SettingsWindow.swift")
        let results = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "private var resultList", in: window)))
        #expect(results.contains("spot.title") && results.contains("spot.page.place"), "\(results)")
        let used = Set(Self.matches(#"spot\.\w+"#, in: results))
        #expect(used.isSubset(of: ["spot.title", "spot.page"]), "a result row draws more of the spot: \(used)")
        #expect(!results.contains("note"), "a result row draws a note")
    }
}
