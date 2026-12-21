import AllInOneIMECore
import AppKit
import Foundation
import SwiftUI
import Testing

@testable import AllInOneIMEMac

@MainActor
@Suite(.serialized)
struct MagicKeyLongNameOneLineAcceptanceTests {
    typealias Lines = MagicKeyOneLineAcceptanceTests

    static let name = "Microsoft Outlook (Work Profile)"
    static let strippedName = "Microsoft Outlook"
    static let longerName = "Contoso Remote Desktop Connection Manager Enterprise"
    static let callout = NSFont.preferredFont(forTextStyle: .callout).pointSize

    static func taker(_ name: String) -> MagicChordTaker { MagicChordTaker(kind: .app(bundleID: "com.microsoft.Outlook"), name: name) }

    struct Case {
        var label: String
        var limit: CGFloat
        var fontSize: CGFloat
        var sentence: (String) -> String
    }

    static func cases(language: String) -> [Case] {
        let popover = MagicKeyLayout.popoverLineWidth, warning = MagicKeyLayout.popoverWarningLineWidth, card = MagicKeyLayout.cardLineWidth
        return [
            Case(label: "popover taken line", limit: popover, fontSize: MagicKeyLayout.problemFontSize) {
                MagicKeyText.takenReason(chord: Lines.optionSpace, takers: [taker($0)], language: language)
            },
            Case(label: "turn-off-failed line", limit: warning, fontSize: MagicKeyLayout.problemFontSize) {
                MagicKeyText.turnOffFailed(chord: Lines.commandSpace, names: $0, language: language)
            },
            Case(label: "card taken text, character on", limit: card, fontSize: callout) {
                let taken = MagicKeyText.cardTaken(chord: Lines.optionSpace, takers: [taker($0)], language: language)
                return MagicKeyText.sentences([taken, MagicKeyText.cardTakenNext(trigger: "~", language: language)], language: language)
            },
            Case(label: "card taken text, character off", limit: card, fontSize: callout) {
                MagicKeyText.cardTakenOff(chord: Lines.optionSpace, takers: [taker($0)], language: language)
            },
        ]
    }

    static func occurrences(of part: String, in text: String) -> Int { text.components(separatedBy: part).count - 1 }

    @Test(arguments: MagicKeyOneLineAcceptanceTests.languages)
    func aLongAppNameWithAParentheticalKeepsEveryTakenLineOnOneLineAndNamesTheAppOnce(_ language: String) {
        MagicKeyCoreCatalogSupport.withCatalog {
            for entry in Self.cases(language: language) {
                let line = ChordInlineText.fitting(Self.name, width: entry.limit, fontSize: entry.fontSize, sentence: entry.sentence)
                let width = Lines.width(line, fontSize: entry.fontSize)
                #expect(width <= entry.limit, "\(language) \(entry.label): \(width) pt wide, limit \(entry.limit): \(line)")
                #expect(Self.occurrences(of: "Microsoft", in: line) == 1, "\(language) \(entry.label): the app is not named exactly once: \(line)")
                let whole = entry.sentence(Self.name)
                if ChordInlineText.width(whole, fontSize: entry.fontSize) <= entry.limit {
                    #expect(line == whole, "\(language) \(entry.label): a line that fits was changed: \(line)")
                } else {
                    #expect(!line.contains("(Work"), "\(language) \(entry.label): the parenthetical is still there: \(line)")
                }
            }
        }
    }

    @Test func inEnglishThePopoverLineDropsTheParentheticalAndNothingElse() {
        MagicKeyCoreCatalogSupport.withCatalog {
            let entry = Self.cases(language: "en")[0]
            #expect(ChordInlineText.width(entry.sentence(Self.name), fontSize: entry.fontSize) > entry.limit, "the whole line would fit: the test shortens nothing")
            let line = ChordInlineText.fitting(Self.name, width: entry.limit, fontSize: entry.fontSize, sentence: entry.sentence)
            #expect(line == "Microsoft Outlook uses ⌥␣. Change it there, or pick another.", "\(line)")
            #expect(!line.contains("…"))
        }
    }

    @Test func inEnglishTheCardTextsKeepTheNameAndTheOffTextShortensTheRestOfTheSentence() {
        MagicKeyCoreCatalogSupport.withCatalog {
            let cases = Self.cases(language: "en")
            let on = cases[2]
            let onLine = ChordInlineText.fitting(Self.name, width: on.limit, fontSize: on.fontSize, sentence: on.sentence)
            #expect(onLine.hasPrefix("Microsoft Outlook") && onLine.hasSuffix("At line start, ~ still works."), "\(onLine)")
            #expect(Lines.width(onLine, fontSize: on.fontSize) <= on.limit, "\(onLine)")
            let off = cases[3]
            let offLine = ChordInlineText.fitting(Self.name, width: off.limit, fontSize: off.fontSize, sentence: off.sentence)
            #expect(offLine.hasPrefix("Microsoft Outlook uses ⌥␣, so the magic key doesn't work"), "\(offLine)")
            #expect(offLine.hasSuffix("…") && !offLine.contains("Change") && !offLine.contains("(Work"), "\(offLine)")
            #expect(Lines.width(offLine, fontSize: off.fontSize) <= off.limit, "\(offLine)")
        }
    }

    @Test(arguments: MagicKeyOneLineAcceptanceTests.languages)
    func aLongNameWithoutAParentheticalIsShortenedInTheMiddleAndKeepsAtLeastSixteenCharacters(_ language: String) {
        MagicKeyCoreCatalogSupport.withCatalog {
            let name = Self.longerName
            for entry in Self.cases(language: language) {
                let line = ChordInlineText.fitting(name, width: entry.limit, fontSize: entry.fontSize, sentence: entry.sentence)
                let width = Lines.width(line, fontSize: entry.fontSize)
                #expect(width <= entry.limit, "\(language) \(entry.label): \(width) pt wide, limit \(entry.limit): \(line)")
                #expect(!line.contains(name), "\(language) \(entry.label): the whole name is still there: \(line)")
                #expect(line.contains("…"), "\(language) \(entry.label): no … in \(line)")
                let kept = (ChordInlineText.minimumNameLength..<name.count).first { line.contains(ChordInlineText.middleTruncated(name, keeping: $0)) }
                #expect(kept != nil, "\(language) \(entry.label): the name is not shortened in the middle with at least 16 characters kept: \(line)")
                let sixteen = entry.sentence(ChordInlineText.middleTruncated(name, keeping: ChordInlineText.minimumNameLength))
                if ChordInlineText.width(sixteen, fontSize: entry.fontSize) <= entry.limit {
                    #expect(Self.occurrences(of: "…", in: line) == 1, "\(language) \(entry.label): more than one … though the 16-character name fits: \(line)")
                }
            }
        }
    }

    @Test func aNameThatFitsKeepsItsLineAsItWas() {
        MagicKeyCoreCatalogSupport.withCatalog {
            let line = ChordInlineText.fitting("Raycast", width: MagicKeyLayout.popoverLineWidth, fontSize: MagicKeyLayout.problemFontSize) {
                MagicKeyText.takenReason(chord: Lines.optionSpace, takers: [Self.taker($0)], language: "en")
            }
            #expect(line == "Raycast uses ⌥␣. Change it there, or pick another.", "\(line)")
        }
    }

    @Test func aLongMacOSShortcutNameIsShortenedToo() {
        let long = "Select the next source in the Input menu and then the one after that"
        MagicKeyCoreCatalogSupport.withCatalog {
            let line = ChordInlineText.fitting(long, width: MagicKeyLayout.popoverLineWidth, fontSize: MagicKeyLayout.problemFontSize) {
                MagicKeyText.takenReason(chord: Lines.commandSpace, takers: [MagicChordTaker(kind: .systemHotkey(ids: [60]), name: $0)], language: "en")
            }
            #expect(line.contains("…"), "\(line)")
            #expect(Lines.width(line, fontSize: MagicKeyLayout.problemFontSize) <= MagicKeyLayout.popoverLineWidth, "\(line)")
        }
    }
}
