import AllInOneIMECore
import AppKit
import Foundation
import SwiftUI
import Testing

@testable import AllInOneIMEMac

@MainActor
struct ChordInlineFittingAcceptanceTests {
    static let outlook = "Microsoft Outlook (Work Profile)"
    static let optionSpace = KeyShortcut(keyCode: 0x31, modifiers: .option, name: "⌥Space")
    static let commandSpace = KeyShortcut(keyCode: 0x31, modifiers: .command, name: "⌘Space")

    @Test func middleTruncationKeepsTheFirstHalfRoundedUpAndTheLastHalfRoundedDown() {
        #expect(ChordInlineText.middleTruncated(Self.outlook, keeping: 10) == "Micro…file)")
        #expect(ChordInlineText.middleTruncated(Self.outlook, keeping: 7) == "Micr…le)")
        #expect(ChordInlineText.middleTruncated(Self.outlook, keeping: 2) == "M…)")
        #expect(ChordInlineText.middleTruncated("abcdefgh", keeping: 4) == "ab…gh")
        #expect(ChordInlineText.middleTruncated("abcdefgh", keeping: 5) == "abc…gh")
    }

    @Test func aNameThatIsNotLongerThanTheCountIsUnchanged() {
        for count in [32, 33, 100] {
            #expect(ChordInlineText.middleTruncated(Self.outlook, keeping: count) == Self.outlook, "keeping \(count)")
        }
        #expect(ChordInlineText.middleTruncated("Raycast", keeping: 7) == "Raycast")
        #expect(ChordInlineText.middleTruncated("Raycast", keeping: 10) == "Raycast")
        #expect(ChordInlineText.middleTruncated("", keeping: 4) == "")
    }

    @Test func aNameThatFitsIsUnchangedInTheSentence() {
        let line = ChordInlineText.fitting("Raycast", width: 412, fontSize: 12, sentence: Self.sentence)
        #expect(line == "Raycast uses ⌥␣. Change it there, or pick another.", "\(line)")
    }

    static func sentence(_ name: String) -> String { "\(name) uses ⌥␣. Change it there, or pick another." }

    static func offSentence(_ name: String) -> String { "\(name) uses ⌥␣, so the magic key doesn't work. Click Change." }

    static func width(_ text: String) -> CGFloat { ChordInlineText.width(text, fontSize: 12) }

    static let contoso = "Contoso Remote Desktop Connection Manager Enterprise"
    static let editionName = "Contoso Remote Desktop Connection Manager (Enterprise Edition)"

    @Test func aSentenceThatFitsWholeIsNotTouchedEvenWithALongName() {
        let wide = Self.width(Self.sentence(Self.outlook))
        let line = ChordInlineText.fitting(Self.outlook, width: wide, fontSize: 12, sentence: Self.sentence)
        #expect(line == Self.sentence(Self.outlook), "\(line)")
        let longer = ChordInlineText.fitting(Self.contoso, width: Self.width(Self.sentence(Self.contoso)), fontSize: 12, sentence: Self.sentence)
        #expect(longer == Self.sentence(Self.contoso), "\(longer)")
    }

    @Test func theSecondStepDropsTheTrailingParentheticalAndNothingElse() {
        let stripped = Self.sentence("Microsoft Outlook")
        let limit = Self.width(stripped)
        #expect(limit < Self.width(Self.sentence(Self.outlook)), "the whole sentence is not longer than the stripped one")
        let line = ChordInlineText.fitting(Self.outlook, width: limit, fontSize: 12, sentence: Self.sentence)
        #expect(line == stripped, "\(line)")
        #expect(!line.contains("…"), "\(line)")
        let roomier = ChordInlineText.fitting(Self.outlook, width: limit + 20, fontSize: 12, sentence: Self.sentence)
        #expect(roomier == stripped, "\(roomier)")
    }

    @Test func theThirdStepShortensTheNameInTheMiddleToTheLargestCountThatFits() {
        let name = Self.contoso
        for kept in [40, 30, 24, 16] {
            let limit = Self.width(Self.sentence(ChordInlineText.middleTruncated(name, keeping: kept)))
            let line = ChordInlineText.fitting(name, width: limit, fontSize: 12, sentence: Self.sentence)
            let fits = (ChordInlineText.minimumNameLength..<name.count).filter { Self.width(Self.sentence(ChordInlineText.middleTruncated(name, keeping: $0))) <= limit }
            let best = fits.max() ?? ChordInlineText.minimumNameLength
            #expect(line == Self.sentence(ChordInlineText.middleTruncated(name, keeping: best)), "limit \(limit): \"\(line)\", wanted keeping \(best)")
            #expect(best >= kept, "keeping \(kept) fits by construction, the best is \(best)")
            #expect(line.components(separatedBy: "…").count == 2, "not exactly one …: \(line)")
            #expect(Self.width(line) <= limit, "\(line)")
        }
    }

    @Test func theThirdStepWorksOnTheNameWithoutItsParenthetical() {
        let base = "Contoso Remote Desktop Connection Manager"
        let limit = Self.width(Self.sentence(ChordInlineText.middleTruncated(base, keeping: 26)))
        let line = ChordInlineText.fitting(Self.editionName, width: limit, fontSize: 12, sentence: Self.sentence)
        let fits = (ChordInlineText.minimumNameLength..<base.count).filter { Self.width(Self.sentence(ChordInlineText.middleTruncated(base, keeping: $0))) <= limit }
        #expect(line == Self.sentence(ChordInlineText.middleTruncated(base, keeping: fits.max() ?? 16)), "\(line)")
        #expect(!line.contains("(Enterprise") && !line.contains("Edition"), "\(line)")
        #expect(line.components(separatedBy: "…").count == 2, "\(line)")
    }

    @Test func aNameOfSeventeenCharactersOrFewerSkipsTheThirdStep() {
        let name = "Microsoft Outlook"
        #expect(name.count == 17)
        let limit = Self.width(Self.offSentence(name)) - 30
        let line = ChordInlineText.fitting(name, width: limit, fontSize: 12, sentence: Self.offSentence)
        #expect(line.hasPrefix("Microsoft Outlook uses"), "the name was shortened: \(line)")
        #expect(line.hasSuffix("…"), "\(line)")
        #expect(Self.width(line) <= limit, "\(line)")
    }

    @Test func theFourthStepShortensTheRestOfTheSentenceWhenTheLongestSixteenCharacterNameDoesNotFit() {
        let line = ChordInlineText.fitting(Self.outlook, width: 392, fontSize: 12, sentence: Self.offSentence)
        #expect(line == "Microsoft Outlook uses ⌥␣, so the magic key doesn't work…", "\(line)")
        #expect(line == ChordInlineText.tailTruncated(Self.offSentence("Microsoft Outlook"), width: 392, fontSize: 12), "\(line)")
        #expect(Self.width(line) <= 392, "\(line)")
        let name = Self.contoso
        let sixteen = ChordInlineText.middleTruncated(name, keeping: ChordInlineText.minimumNameLength)
        let limit = Self.width(Self.sentence(sixteen)) - 40
        let tail = ChordInlineText.fitting(name, width: limit, fontSize: 12, sentence: Self.sentence)
        #expect(tail.hasPrefix(sixteen), "the name is not the 16-character one: \(tail)")
        #expect(tail.hasSuffix("…") && tail.components(separatedBy: "…").count == 3, "\(tail)")
        #expect(Self.width(tail) <= limit, "\(tail)")
    }

    @Test func theNameNeverGoesBelowSixteenCharacters() {
        let line = ChordInlineText.fitting(Self.contoso, width: 150, fontSize: 12, sentence: Self.sentence)
        #expect(line.hasPrefix(ChordInlineText.middleTruncated(Self.contoso, keeping: ChordInlineText.minimumNameLength)), "\(line)")
        #expect(Self.width(line) <= 150, "\(line)")
    }

    @Test func theMiddleCutLeavesNoSpaceNextToTheEllipsis() {
        #expect(ChordInlineText.middleTruncated(Self.contoso, keeping: 16) == "Contoso…terprise")
        #expect(ChordInlineText.middleTruncated(Self.outlook, keeping: 10) == "Micro…file)")
        #expect(ChordInlineText.middleTruncated("ab cd ef gh", keeping: 6) == "ab…gh")
        for count in 2..<Self.contoso.count {
            let cut = ChordInlineText.middleTruncated(Self.contoso, keeping: count)
            #expect(!cut.contains(" …") && !cut.contains("… "), "keeping \(count): \(cut)")
        }
    }

    @Test func theHeadIsFittedIntoTheRoomTheTailLeavesAndTheTailIsNeverShortened() {
        let tail = " At line start, ~ still works."
        for name in [Self.outlook, Self.contoso, "Raycast"] {
            for limit in [392, 300, 220] as [CGFloat] {
                let head = ChordInlineText.fittingHead(name, before: tail, width: limit, fontSize: 12, sentence: Self.sentence)
                let room = limit - Self.width(tail)
                #expect(head == ChordInlineText.fitting(name, width: room, fontSize: 12, sentence: Self.sentence), "\(name) at \(limit): \(head)")
                #expect(Self.width(head) <= room, "\(head) is wider than \(room)")
            }
        }
        let whole = ChordInlineText.fittingHead("Raycast", before: " tail", width: 412, fontSize: 12, sentence: Self.sentence)
        #expect(whole == Self.sentence("Raycast"), "\(whole)")
    }

    @Test func theLayoutHasTheLineWidths() {
        #expect(MagicKeyLayout.popoverLineWidth == MagicKeyLayout.popoverWidth - 2 * MagicKeyLayout.popoverPadding)
        #expect(MagicKeyLayout.popoverLineWidth == 412 && MagicKeyLayout.cardLineWidth == 392)
        #expect(MagicKeyLayout.popoverWarningLineWidth == MagicKeyLayout.popoverLineWidth - 20)
    }
}
