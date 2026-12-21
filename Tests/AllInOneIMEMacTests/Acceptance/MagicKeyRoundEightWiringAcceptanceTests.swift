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

    @Test func thePopoverAsksTheTakersOfOptionSpaceWhenItAppearsAndTheChipFollowsTheOneCheck() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        #expect(popover.contains("dialog.suggestion != nil"))
        let appear = String(try #require(MagicChordWiringAcceptanceTests.braced(after: ".onAppear", in: popover)))
        #expect(appear.contains("dialog.lookUpRecommended()"), "onAppear does not call lookUpRecommended(): \(appear)")
    }

    @Test func theVerdictTextIsDrawnThroughChordInlineTextWithTheSpokenLabel() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        #expect(popover.contains("ChordInlineText.text("))
        #expect(!popover.contains("Text(verdict.text)"), "the verdict text is still a plain Text")
        let verdict = try Self.window(popover, around: "case let .verdict(verdict) = dialog.stage", after: 900)
        #expect(verdict.contains("ChordInlineText.text(verdict.text"), "\(verdict)")
        #expect(verdict.contains("ChordInlineText.spoken(") && verdict.contains("accessibilityLabel"), "\(verdict)")
        #expect(verdict.contains("MagicKeyLayout.problemFontSize"))
    }

    @Test func theCardTextsGoThroughChordInlineTextWithTheSpokenLabelAndTheTakenCardHasTheOffText() throws {
        let card = try Self.source("MagicKeyCard.swift")
        #expect(card.contains("ChordInlineText.text("))
        #expect(card.contains("ChordInlineText.spoken("))
        #expect(card.contains("accessibilityLabel(ChordInlineText.spoken("), "the VoiceOver label is not ChordInlineText.spoken")
        #expect(card.contains("MagicKeyText.cardTakenOff("))
        let line = try Self.window(card, around: "MagicKeyText.cardLine(", before: 200, after: 400)
        #expect(line.contains("ChordInlineText.text("), "the card line is not drawn through ChordInlineText: \(line)")
        let taken = try Self.window(card, around: "MagicKeyText.cardTaken(", before: 200, after: 700)
        #expect(taken.contains("ChordInlineText.text("), "the taken text is not drawn through ChordInlineText: \(taken)")
        #expect(card.contains("HStack(alignment: .center, spacing: 16)"))
    }

    @Test func theTakenCardWithTheCharacterOnShowsTheTakenTextThenTheNextTextAndOffShowsOnlyTheOffText() throws {
        let card = try Self.source("MagicKeyCard.swift")
        let taken = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func taken(", in: card)))
        #expect(taken.contains("commandTriggerOn"))
        #expect(taken.contains("cardTakenOff(") && taken.contains("cardTaken(") && taken.contains("cardTakenNext(trigger:"))
        #expect(!taken.contains("cardTakenNext(trigger: character"), "the next text still takes an optional character")
        #expect(taken.contains("MagicKeyText.sentences("))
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

    @Test func theSecondaryTextsOfThePopoverUseThePalette() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        let caption = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func caption(", in: popover)))
        #expect(caption.contains("MagicKeyPalette.secondaryText"), "\(caption)")
        let label = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func tileLabel(", in: popover)))
        #expect(Self.occurrences(of: #"MagicKeyPalette\.secondaryText"#, in: label).count >= 2, "both tile labels use the palette: \(label)")
        let footer = try Self.window(popover, around: "MagicKeyPopoverText.escToCancel", before: 300, after: 400)
        #expect(footer.contains("MagicKeyPalette.secondaryText") && footer.contains("footerFontSize"), "\(footer)")
    }

    @Test func theCardsSecondaryTextsUseThePalette() throws {
        let card = try Self.source("MagicKeyCard.swift")
        let example = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func example(", in: card)))
        #expect(Self.occurrences(of: #"MagicKeyPalette\.secondaryText"#, in: example).count >= 2, "the e.g. and the also-character texts: \(example)")
        #expect(!example.contains(".secondary)"), "\(example)")
    }

    @Test func theRecorderFieldHasNoPlainSecondaryAndTheXmarkUsesThePalette() throws {
        let field = try Self.source("MagicChordRecorderField.swift")
        #expect(field.range(of: #"\.secondary\b"#, options: .regularExpression) == nil, "MagicChordRecorderField.swift still says .secondary")
        let xmark = try Self.window(field, around: "xmark.circle.fill", after: 160)
        #expect(xmark.contains("Color.magicKey(MagicKeyPalette.secondaryText)"), "the remove button is not in the palette's secondary text: \(xmark)")
        #expect(field.contains("MagicKeyPalette.secondaryText"), "the placeholder texts do not use the palette")
    }

    @Test func theRecorderFieldSaysPressRecordingWhileRecordingAndPressWhenIdle() throws {
        let field = try Self.source("MagicChordRecorderField.swift")
        #expect(field.contains("MagicKeyPopoverText.pressRecording") && field.contains("MagicKeyPopoverText.press"))
        let near = try Self.window(field, around: "MagicKeyPopoverText.pressRecording", before: 200, after: 0)
        #expect(near.contains("recording"), "pressRecording is not tied to the recording state: \(near)")
        let idle = try Self.window(field, around: "MagicKeyPopoverText.press)", before: 200, after: 0)
        #expect(idle.contains("recording") || idle.contains("else"), "the idle text is not the other branch: \(idle)")
    }

    @Test func theFooterSaysEscToCancelOnlyWhileTheChordRecordsAndTheFooterOtherwise() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        let footer = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "var footer", in: popover)))
        #expect(footer.contains("MagicKeyPopoverText.escToCancel") && footer.contains("MagicKeyPopoverText.footer"), "\(footer)")
        #expect(footer.range(of: #"\.recording(?![A-Za-z])"#, options: .regularExpression) != nil, "the footer is not tied to the chord recording: \(footer)")
        #expect(!footer.contains("recordingCharacter"), "the footer still says Esc while the character records: \(footer)")
    }

    @Test func theRecordingCharacterTileShowsABlinkingCaretOnTheKeycap() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        #expect(popover.contains("MagicKeyLayout.caretWidth") && popover.contains("MagicKeyLayout.caretHeight"))
        let caret = try Self.window(popover, around: "MagicKeyLayout.caretWidth", before: 500, after: 500)
        #expect(popover.contains("accessibilityReduceMotion"), "the caret does not look at Reduce Motion")
        #expect(popover.contains("KeyCap(symbol: \"\"") || popover.range(of: #"KeyCap\(symbol: recording \? \"\" : trigger"#, options: .regularExpression) != nil)
    }

    @Test func theSelectedNoneTileIsMediumPrimaryTextAndNeverAccentText() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        let none = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "var noneChoice", in: popover)))
        #expect(none.contains(".fontWeight(.medium)"), "the selected None tile is not medium: \(none)")
        #expect(none.contains("Color.primary"), "the None text is not the primary colour: \(none)")
        for line in none.components(separatedBy: "\n") where line.contains("foregroundStyle") || line.contains("let ink") {
            #expect(!line.contains("Color.accentColor"), "the None text is the accent colour: \(line)")
        }
        #expect(none.contains("Color.accentColor.opacity(0.15)"), "the selected fill is gone")
        #expect(none.contains("strokeBorder"), "the selected border is gone")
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

    @Test func theCustomCommandsFooterAndTheAboutSummaryAreDrawnThroughChordInlineText() throws {
        let window = try Self.source("SettingsWindow.swift")
        #expect(!(try Self.plainText(before: "MagicKeyText.customCommandsFooter(", in: window)), "the footer is still in a plain Text(")
        #expect(!(try Self.plainText(before: "MagicKeyText.commandsSummary(", in: window)), "the summary is still built inside a plain Text(")
        #expect(window.range(of: #"(?<![A-Za-z])Text\(commandsSummary"#, options: .regularExpression) == nil, "the summary is still shown with a plain Text(")
        let helpers = try MagicKeyCapsWiringAcceptanceTests.sources().filter {
            !["MagicKeyCard.swift", "MagicKeyPopover.swift"].contains($0.name) && $0.text.contains("ChordInlineText.text(")
        }
        #expect(!helpers.isEmpty, "no view outside the card and the popover draws ChordInlineText.text(")
        #expect(helpers.contains { $0.text.contains("ChordInlineText.spoken(") && $0.text.contains("accessibilityLabel") }, "no spoken VoiceOver label")
    }

    @Test func underReduceMotionTheCaretIsAStaticBarWithoutATimelineView() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        let timeline = try #require(popover.range(of: "TimelineView("), "no TimelineView at all: the caret does not blink")
        let branch = try #require(popover.range(of: #"(if|guard)\s+!?\s*reduceMotion"#, options: .regularExpression), "no branch on reduceMotion")
        #expect(branch.lowerBound < timeline.lowerBound, "the Reduce Motion branch does not come before the TimelineView")
        #expect(!popover.contains("reduceMotion || phase"), "the blink still runs under Reduce Motion")
    }

    @Test func theCaretUsesTheLayoutsBlinkRuleAndNoArithmeticOfItsOwn() throws {
        let popover = try Self.source("MagicKeyPopover.swift")
        #expect(popover.contains("MagicKeyLayout.caretVisible(elapsed:"), "the caret does not use MagicKeyLayout.caretVisible(elapsed:")
        #expect(!popover.contains("% 2"), "the popover still does its own blink arithmetic")
    }
}
