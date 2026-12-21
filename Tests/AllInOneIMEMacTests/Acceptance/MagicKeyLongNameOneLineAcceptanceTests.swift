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
    static let callout = NSFont.preferredFont(forTextStyle: .callout).pointSize

    static func taker(_ name: String) -> MagicChordTaker { MagicChordTaker(kind: .app(bundleID: "com.microsoft.Outlook"), name: name) }

    struct Case {
        var label: String
        var limit: CGFloat
        var fontSize: CGFloat
        var sentence: (String) -> String
    }

    static func cases(language: String) -> [Case] {
        let popover = MagicKeyLayout.popoverLineWidth, card = MagicKeyLayout.cardLineWidth
        return [
            Case(label: "popover taken line", limit: popover, fontSize: MagicKeyLayout.problemFontSize) {
                MagicKeyText.takenReason(chord: Lines.optionSpace, takers: [taker($0)], language: language)
            },
            Case(label: "turn-off-failed line", limit: popover, fontSize: MagicKeyLayout.problemFontSize) {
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

    @Test(arguments: MagicKeyOneLineAcceptanceTests.languages)
    func aLongAppNameKeepsEveryTakenLineOnOneLineAndStartsWithTheStartOfTheName(_ language: String) {
        MagicKeyCoreCatalogSupport.withCatalog {
            for entry in Self.cases(language: language) {
                let line = ChordInlineText.fitting(Self.name, width: entry.limit, fontSize: entry.fontSize, sentence: entry.sentence)
                let width = Lines.width(line, fontSize: entry.fontSize)
                #expect(width <= entry.limit, "\(language) \(entry.label): \(width) pt wide, limit \(entry.limit): \(line)")
                let whole = entry.sentence(Self.name)
                guard Lines.width(whole, fontSize: entry.fontSize) > entry.limit else {
                    #expect(line == whole, "\(language) \(entry.label): a line that fits was changed: \(line)")
                    continue
                }
                #expect(line.contains("…"), "\(language) \(entry.label): no … in \(line)")
                let kept = (2..<Self.name.count).first { entry.sentence(ChordInlineText.middleTruncated(Self.name, keeping: $0)) == line }
                #expect(kept != nil, "\(language) \(entry.label): the line is not the sentence with the name shortened in the middle: \(line)")
                if let kept { #expect(line.contains(String(Self.name.prefix((kept + 1) / 2)) + "…"), "\(language) \(entry.label): \(line)") }
            }
        }
    }

    @Test func inEnglishEveryLongNameLineWouldNotFitWhole() {
        MagicKeyCoreCatalogSupport.withCatalog {
            for entry in Self.cases(language: "en") where entry.label.hasPrefix("popover taken") || entry.label.hasSuffix("character off") {
                let width = Lines.width(entry.sentence(Self.name), fontSize: entry.fontSize)
                #expect(width > entry.limit, "en \(entry.label): the whole line is only \(width) pt, limit \(entry.limit): the test would not shorten anything")
            }
        }
    }

    @Test func aNameThatFitsKeepsItsLineAsItWas() {
        MagicKeyCoreCatalogSupport.withCatalog {
            let line = ChordInlineText.fitting("Raycast", width: MagicKeyLayout.popoverLineWidth, fontSize: MagicKeyLayout.problemFontSize) {
                MagicKeyText.takenReason(chord: Lines.optionSpace, takers: [Self.taker($0)], language: "en")
            }
            #expect(line == "Raycast uses ⌥␣. Change it in Raycast, or pick another.", "\(line)")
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
