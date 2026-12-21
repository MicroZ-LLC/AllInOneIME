import AppKit
import Foundation
import SwiftUI
import Testing

@testable import AllInOneIMEMac

@MainActor
struct ChordInlineGermanQuoteAcceptanceTests {
    typealias Support = ChordInlineRenderSupport

    static let sentences: [(full: String, upToQuote: String)] = [
        ("Klicke „Ändern“.", "Klicke „Ändern“"),
        ("„Trotzdem verwenden“ schaltet das ab.", "„Trotzdem verwenden“"),
    ]

    static func gap(_ sentence: (full: String, upToQuote: String), dark: Bool) throws -> Double {
        let prefix = try #require(Support.bitmap(ChordInlineText.text(sentence.upToQuote, fontSize: 12), size: 12, dark: dark))
        let quoteRight = try #require(Support.clusters(prefix, dark: dark).last).maxX
        let full = try #require(Support.bitmap(ChordInlineText.text(sentence.full, fontSize: 12), size: 12, dark: dark))
        let clusters = Support.clusters(full, dark: dark)
        let quote = try #require(clusters.firstIndex { abs($0.maxX - quoteRight) <= 0.3 }, "no ink cluster ends at \(quoteRight): \(clusters)")
        try #require(quote > 0, "nothing before the closing quote")
        return clusters[quote].minX - clusters[quote - 1].maxX
    }

    @Test(arguments: [0, 1], [false, true])
    func theInkGapBetweenTheLastLetterAndAGermanClosingQuoteIsAsBetweenLetters(_ index: Int, _ dark: Bool) throws {
        let sentence = Self.sentences[index]
        let gap = try Self.gap(sentence, dark: dark)
        #expect(gap >= 0.75 && gap <= 2.1, "the ink gap before the closing “ of \"\(sentence.full)\" is \(gap) pt, dark: \(dark), wanted 0.75 to 2.1")
    }

    @Test func anEnglishQuoteThatOpensAfterASpaceIsDrawnAsPlainText() throws {
        for sentence in ["Say “hi” now.", "“Quoted” first."] {
            let plain = try #require(Support.bitmap(Text(verbatim: sentence), size: 12, dark: false))
            let inline = try #require(Support.bitmap(ChordInlineText.text(sentence, fontSize: 12), size: 12, dark: false))
            let (first, _) = Support.inks(plain, dark: false, split: nil)
            let (second, _) = Support.inks(inline, dark: false, split: nil)
            #expect(abs(first.width - second.width) <= 0.05, "\"\(sentence)\" is \(second.width) pt wide, plain text \(first.width)")
            #expect(Support.clusters(plain, dark: false).map(\.minX) == Support.clusters(inline, dark: false).map(\.minX), "\"\(sentence)\" moved ink")
        }
    }

    @Test func theClosingQuoteKernIsNegativeAndAboutAnEighthOfTheFontSize() {
        for size in [11, 12, 13] as [CGFloat] {
            let kern = ChordInlineText.closingQuoteKern(fontSize: size)
            #expect(kern < 0 && kern >= -0.2 * size && kern <= -0.05 * size, "the kern is \(kern) at \(size) pt, wanted about \(-0.11 * size)")
        }
    }

    @Test func theAttributedStringHasTheSameCharactersAndTheKernOnTheLetterBeforeAClosingQuote() throws {
        let font = NSFont.systemFont(ofSize: 12)
        for sentence in Self.sentences {
            let text = ChordInlineText.attributed(sentence.full, font: font, color: .black)
            #expect(text.string == sentence.full, "\"\(text.string)\" against \"\(sentence.full)\"")
            let quote = try #require(sentence.full.firstIndex(of: "“"))
            let before = sentence.full.utf16.distance(from: sentence.full.startIndex, to: quote) - 1
            let kern = try #require(text.attribute(.kern, at: before, effectiveRange: nil) as? CGFloat, "no kern before the closing “")
            #expect(abs(kern - ChordInlineText.closingQuoteKern(fontSize: 12)) <= 1e-6, "the kern is \(kern)")
        }
        let english = ChordInlineText.attributed("Say “hi” now.", font: font, color: .black)
        #expect(english.string == "Say “hi” now.")
        let kerns = (0..<english.length).compactMap { english.attribute(.kern, at: $0, effectiveRange: nil) as? CGFloat }
        #expect(kerns.isEmpty, "an English quote after a space got a kern: \(kerns)")
    }

    @Test func theGermanQuoteLooksTheSameInEveryRedLineBecauseTheRefusedCharacterGoesThroughTheSameText() throws {
        let popover = try InputMenuWritesTests.source("MagicKeyPopover.swift")
        let refused = try MagicKeyPopoverWiringAcceptanceTests.window(popover, around: "case let .characterRefused", after: 700)
        #expect(refused.contains("ChordInlineText.text("), "the refused character's line is not drawn through ChordInlineText.text: \(refused)")
        #expect(!refused.contains("Text(message)"), "the refused character's line is still a plain Text: \(refused)")
    }
}
