import AllInOneIMECore
import AppKit
import Foundation
import Testing

@testable import AllInOneIMEMac

@MainActor
@Suite(.serialized)
struct MagicKeyCardTakenLineAcceptanceTests {
    typealias Lines = MagicKeyOneLineAcceptanceTests

    static let callout = NSFont.preferredFont(forTextStyle: .callout).pointSize
    static let controlSpace = KeyShortcut(keyCode: 0x31, modifiers: .control, name: "⌃Space")
    static let outlook = "Microsoft Outlook (Work Profile)"
    static let contoso = "Contoso Remote Desktop Connection Manager Enterprise"

    struct Taken {
        var label: String
        var chord: KeyShortcut
        var taker: (String) -> MagicChordTaker
        var name: (String) -> String
    }

    static func takens() -> [Taken] {
        [
            Taken(label: "Outlook", chord: Lines.optionSpace, taker: { MagicChordTaker(kind: .app(bundleID: "com.microsoft.Outlook"), name: $0) }, name: { _ in outlook }),
            Taken(label: "Contoso", chord: Lines.optionSpace, taker: { MagicChordTaker(kind: .app(bundleID: "com.contoso.remotedesktop"), name: $0) }, name: { _ in contoso }),
            Taken(label: "input source", chord: controlSpace, taker: { MagicChordTaker(kind: .systemHotkey(ids: [60]), name: $0) },
                  name: { SymbolicHotkeys.displayName(id: 60, language: $0) }),
        ]
    }

    static func card(_ taken: Taken, language: String) -> (head: String, rest: String, next: String) {
        let name = taken.name(language)
        let next = MagicKeyText.cardTakenNext(trigger: "~", language: language)
        let rest = MagicKeyText.sentences(["", next], language: language)
        let head = ChordInlineText.fittingHead(name, before: rest, width: MagicKeyLayout.cardLineWidth, fontSize: callout) {
            MagicKeyText.cardTaken(chord: taken.chord, takers: MagicChordTaker.renamingPrimary(of: [taken.taker(name)], to: $0), language: language)
        }
        return (head, rest, next)
    }

    @Test(arguments: MagicKeyOneLineAcceptanceTests.languages)
    func theTakenCardWithTheCharacterOnDrawsItsSecondSentenceOnceAndFitsTheLine(_ language: String) {
        MagicKeyCoreCatalogSupport.withCatalog {
            for taken in Self.takens() {
                let (head, rest, next) = Self.card(taken, language: language)
                let line = head + rest
                let width = ChordInlineText.width(line, fontSize: Self.callout)
                #expect(width <= MagicKeyLayout.cardLineWidth, "\(language) \(taken.label): \(width) pt wide: \(line)")
                #expect(line.components(separatedBy: next).count - 1 == 1, "\(language) \(taken.label): the second sentence is not there exactly once: \(line)")
                #expect(line.hasSuffix(rest) && !head.contains(next), "\(language) \(taken.label): \(line)")
                #expect(!head.isEmpty, "\(language) \(taken.label)")
            }
        }
    }

    @Test(arguments: MagicKeyOneLineAcceptanceTests.languages)
    func theHeadIsTheFirstSentenceFittedIntoTheRoomTheSecondOneLeaves(_ language: String) {
        MagicKeyCoreCatalogSupport.withCatalog {
            for taken in Self.takens() {
                let (head, rest, _) = Self.card(taken, language: language)
                let name = taken.name(language)
                let wanted = ChordInlineText.fitting(name, width: MagicKeyLayout.cardLineWidth - ChordInlineText.width(rest, fontSize: Self.callout), fontSize: Self.callout) {
                    MagicKeyText.cardTaken(chord: taken.chord, takers: MagicChordTaker.renamingPrimary(of: [taken.taker(name)], to: $0), language: language)
                }
                #expect(head == wanted, "\(language) \(taken.label): \(head)")
            }
        }
    }

    @Test func theTakenCardWithTheCharacterOnIsDrawnFromTheHeadAndTheTailAndNotSplitByASuffix() throws {
        let card = try InputMenuWritesTests.source("MagicKeyCard.swift")
        #expect(card.contains("ChordInlineText.fittingHead("), "the card does not fit the head into the room the tail leaves")
        #expect(!card.contains("hasSuffix(restText)") && !card.contains("dropLast(restText"), "the card still splits the fitted line by its suffix")
        let fitted = try MagicKeyPopoverWiringAcceptanceTests.window(card, around: "ChordInlineText.fittingHead(", before: 80, after: 360)
        #expect(fitted.contains("before: restText") && fitted.contains("MagicKeyLayout.cardLineWidth"), "\(fitted)")
        #expect(card.contains("ChordInlineText.fitting("), "the character-off text is no longer fitted")
    }

    @Test(arguments: MagicKeyOneLineAcceptanceTests.languages)
    func theCardTextWithTheCharacterOffKeepsTheChordAndFitsTheLine(_ language: String) {
        MagicKeyCoreCatalogSupport.withCatalog {
            for taken in Self.takens() {
                let name = taken.name(language)
                let line = ChordInlineText.fitting(name, width: MagicKeyLayout.cardLineWidth, fontSize: Self.callout) {
                    MagicKeyText.cardTakenOff(chord: taken.chord, takers: MagicChordTaker.renamingPrimary(of: [taken.taker(name)], to: $0), language: language)
                }
                #expect(ChordInlineText.width(line, fontSize: Self.callout) <= MagicKeyLayout.cardLineWidth, "\(language) \(taken.label): \(line)")
                #expect(line.contains("⌥␣") || line.contains("⌃␣"), "\(language) \(taken.label): the chord was cut away: \(line)")
            }
        }
    }

    @Test func theJapaneseOffTextWithOutlookKeepsItsVerbPhrase() {
        MagicKeyCoreCatalogSupport.withCatalog {
            let taker = MagicChordTaker(kind: .app(bundleID: "com.microsoft.Outlook"), name: "Microsoft Outlook")
            let line = ChordInlineText.fitting("Microsoft Outlook", width: MagicKeyLayout.cardLineWidth, fontSize: Self.callout) {
                MagicKeyText.cardTakenOff(chord: Lines.optionSpace, takers: MagicChordTaker.renamingPrimary(of: [taker], to: $0), language: "ja")
            }
            #expect(line.contains("を使用中"), "\(line)")
        }
    }

    @Test func aChineseNameOfTwentyCharactersKeepsTheChordInTheOffText() {
        MagicKeyCoreCatalogSupport.withCatalog {
            let name = "超长中文应用名称企业专业国际版本测试工具套件"
            let taker = MagicChordTaker(kind: .app(bundleID: "com.example.long"), name: name)
            let line = ChordInlineText.fitting(name, width: MagicKeyLayout.cardLineWidth, fontSize: Self.callout) {
                MagicKeyText.cardTakenOff(chord: Lines.optionSpace, takers: MagicChordTaker.renamingPrimary(of: [taker], to: $0), language: "zh-Hans")
            }
            #expect(line.contains("⌥␣"), "\(line)")
            #expect(ChordInlineText.width(line, fontSize: Self.callout) <= MagicKeyLayout.cardLineWidth, "\(line)")
        }
    }

    @Test func theEnglishOffTextWithOutlookEndsAfterWorkWithoutAnyDanglingWord() {
        MagicKeyCoreCatalogSupport.withCatalog {
            let taker = MagicChordTaker(kind: .app(bundleID: "com.microsoft.Outlook"), name: "Microsoft Outlook")
            let line = ChordInlineText.fitting("Microsoft Outlook", width: MagicKeyLayout.cardLineWidth, fontSize: Self.callout) {
                MagicKeyText.cardTakenOff(chord: Lines.optionSpace, takers: MagicChordTaker.renamingPrimary(of: [taker], to: $0), language: "en")
            }
            #expect(line == "Microsoft Outlook uses ⌥␣, so the magic key doesn't work…", "\(line)")
        }
    }
}
