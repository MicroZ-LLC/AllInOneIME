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
        let line = ChordInlineText.fitting("Raycast", width: 412, fontSize: 12) { "\($0) uses ⌥␣. Change it in \($0), or pick another." }
        #expect(line == "Raycast uses ⌥␣. Change it in Raycast, or pick another.", "\(line)")
    }

    static func sentence(_ name: String) -> String { "\(name) uses ⌥␣. Change it in \(name), or pick another." }

    @Test(arguments: [150, 250, 330, 400] as [CGFloat])
    func aLongNameIsShortenedInTheMiddleToTheLargestCountThatFits(_ width: CGFloat) {
        let name = Self.outlook
        let line = ChordInlineText.fitting(name, width: width, fontSize: 12, sentence: Self.sentence)
        let fits = (2..<name.count).filter { ChordInlineText.width(Self.sentence(ChordInlineText.middleTruncated(name, keeping: $0)), fontSize: 12) <= width }
        let best = fits.max() ?? 2
        #expect(line == Self.sentence(ChordInlineText.middleTruncated(name, keeping: best)), "width \(width): \"\(line)\", wanted keeping \(best)")
        #expect(line.contains("…"), "no … in \"\(line)\"")
        if !fits.isEmpty { #expect(ChordInlineText.width(line, fontSize: 12) <= width, "\"\(line)\" is \(ChordInlineText.width(line, fontSize: 12)) pt wide, limit \(width)") }
    }

    @Test func theCountNeverGoesBelowTwo() {
        let line = ChordInlineText.fitting(Self.outlook, width: 1, fontSize: 12, sentence: Self.sentence)
        #expect(line == Self.sentence(ChordInlineText.middleTruncated(Self.outlook, keeping: 2)), "\(line)")
    }

    @Test func aSentenceThatFitsWholeIsNotTouchedEvenWithALongName() {
        let wide = ChordInlineText.width(Self.sentence(Self.outlook), fontSize: 12)
        let line = ChordInlineText.fitting(Self.outlook, width: wide, fontSize: 12, sentence: Self.sentence)
        #expect(line == Self.sentence(Self.outlook), "\(line)")
    }

    @Test func theLayoutHasTheTwoLineWidths() {
        #expect(MagicKeyLayout.popoverLineWidth == MagicKeyLayout.popoverWidth - 2 * MagicKeyLayout.popoverPadding)
        #expect(MagicKeyLayout.popoverLineWidth == 412 && MagicKeyLayout.cardLineWidth == 392)
    }
}
