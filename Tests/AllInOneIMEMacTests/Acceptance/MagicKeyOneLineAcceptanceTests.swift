import AllInOneIMECore
import AppKit
import Foundation
import SwiftUI
import Testing

@testable import AllInOneIMEMac

@MainActor
@Suite(.serialized)
struct MagicKeyOneLineAcceptanceTests {
    nonisolated static let languages = ["en", "zh-Hans", "zh-Hant", "de", "es", "fr", "ja", "ko", "pt-BR"]
    static let popoverLimit = MagicKeyLayout.popoverWidth - 2 * MagicKeyLayout.popoverPadding
    static let cardLimit = popoverLimit - 20

    static func width(_ sentence: String, fontSize: CGFloat) -> CGFloat {
        let view = ChordInlineText.text(sentence, fontSize: fontSize).font(.system(size: fontSize)).fixedSize()
        return NSHostingView(rootView: view).fittingSize.width
    }

    static func shortcut(_ keyCode: UInt16, _ modifiers: Modifiers, _ name: String) -> KeyShortcut {
        KeyShortcut(keyCode: keyCode, modifiers: modifiers, name: name)
    }

    static let optionSpace = shortcut(0x31, .option, "⌥Space")
    static let commandSpace = shortcut(0x31, .command, "⌘Space")
    static let commandTab = shortcut(0x30, .command, "⌘⇥")

    static let problems: [(MagicChordProblem, KeyShortcut)] = [
        (.notAKey, shortcut(0x3A, .option, "⌥")), (.escape, shortcut(0x35, .option, "⌥⎋")), (.noModifier, shortcut(0x26, [], "J")),
        (.twoModifiers, shortcut(0x26, [.control, .option, .command], "⌃⌥⌘J")), (.editingKey, shortcut(0x00, .control, "⌃A")),
        (.editingKey, shortcut(0x7B, .option, "⌥←")), (.optionTypes, shortcut(0x0E, .option, "⌥E")),
        (.pasteAnywhere, shortcut(0x09, .control, "⌃V")), (.panelKey, shortcut(0x0F, .command, "⌘R")),
        (.menuShortcut, shortcut(0x26, .command, "⌘J")), (.switchesApps, commandTab), (.actionKey, shortcut(0x24, .command, "⌘⏎")),
        (.shiftTypes, shortcut(0x00, .shift, "⇧A")),
    ]

    static func takers(language: String) -> [(MagicChordTaker, KeyShortcut)] {
        let spotlight = MagicChordTaker(kind: .systemHotkey(ids: [64]), name: language.hasPrefix("zh") ? "聚焦" : "Spotlight")
        return [
            (spotlight, commandSpace),
            (MagicChordTaker(kind: .app(bundleID: "com.raycast.macos"), name: "Raycast"), optionSpace),
            (MagicChordTaker(kind: .app(bundleID: "com.runningwithcrayons.Alfred"), name: "Alfred"), optionSpace),
            (MagicChordTaker(kind: .system, name: ""), commandTab),
            (MagicChordTaker(kind: .unknownApp, name: ""), optionSpace),
        ]
    }

    static func redLines(language: String) -> [String] {
        var lines: [String] = []
        for (problem, chord) in problems {
            lines.append(problem.message(chord, language: language))
        }
        for (taker, chord) in takers(language: language) { lines.append(taker.reason(chord, language: language)) }
        lines.append(MagicKeyText.nothingArrived(language: language))
        let characters: [(Config.CommandTriggerProblem, String)] = [(.notASymbol, "a"), (.typingSymbol("-"), "-"), (.notOffered("|"), "|")]
        for (problem, typed) in characters { lines.append(problem.message(typed: typed, language: language)) }
        return lines
    }

    static func warningLines(language: String) -> [String] {
        let names = language.hasPrefix("zh") ? "聚焦" : "Spotlight"
        return [MagicKeyText.turnOffFailed(chord: commandSpace, names: names, language: language),
                MagicKeyText.turnOffFailed(chord: commandSpace, names: "Spotlight", language: language)]
    }

    static func cardWarnings(language: String) -> [String] {
        var lines: [String] = []
        for (taker, chord) in takers(language: language) where taker.kind != .unknownApp {
            lines.append(MagicKeyText.cardTakenOff(chord: chord, takers: [taker], language: language))
            let taken = MagicKeyText.cardTaken(chord: chord, takers: [taker], language: language)
            let next = MagicKeyText.cardTakenNext(trigger: "~", language: language)
            lines.append(MagicKeyText.sentences([taken, next], language: language))
        }
        return lines
    }

    @Test(arguments: MagicKeyOneLineAcceptanceTests.languages)
    func everyRedLineOfThePopoverFitsOneLine(_ language: String) {
        let lines = MagicKeyCoreCatalogSupport.withCatalog { Self.redLines(language: language) }
        #expect(lines.count == 13 + 5 + 1 + 3, "\(lines.count) lines")
        for line in lines {
            let width = Self.width(line, fontSize: MagicKeyLayout.problemFontSize)
            #expect(width <= Self.popoverLimit, "\(language): \(width) pt wide, limit \(Self.popoverLimit): \(line)")
        }
    }

    @Test(arguments: MagicKeyOneLineAcceptanceTests.languages)
    func theTurnOffFailedLineFitsTheWarningLineBesideItsTriangle(_ language: String) {
        let lines = MagicKeyCoreCatalogSupport.withCatalog { Self.warningLines(language: language) }
        #expect(lines.count == 2)
        #expect(MagicKeyLayout.popoverWarningLineWidth == 392)
        for line in lines {
            let width = Self.width(line, fontSize: MagicKeyLayout.problemFontSize)
            #expect(width <= MagicKeyLayout.popoverWarningLineWidth, "\(language): \(width) pt wide, limit \(MagicKeyLayout.popoverWarningLineWidth): \(line)")
        }
    }

    @Test(arguments: MagicKeyOneLineAcceptanceTests.languages)
    func theNothingArrivedLineAndTheAppTakenLineFitTheFullLine(_ language: String) {
        let lines = MagicKeyCoreCatalogSupport.withCatalog { () -> [String] in
            [MagicKeyText.nothingArrived(language: language),
             MagicChordTaker(kind: .app(bundleID: "com.raycast.macos"), name: "Raycast").reason(Self.optionSpace, language: language),
             MagicChordTaker(kind: .app(bundleID: "com.microsoft.Outlook"), name: "Microsoft Outlook").reason(Self.optionSpace, language: language)]
        }
        for line in lines {
            let width = Self.width(line, fontSize: MagicKeyLayout.problemFontSize)
            #expect(width <= MagicKeyLayout.popoverLineWidth, "\(language): \(width) pt wide, limit \(MagicKeyLayout.popoverLineWidth): \(line)")
        }
    }

    @Test(arguments: MagicKeyOneLineAcceptanceTests.languages)
    func everyCardWarningFitsOneLine(_ language: String) {
        let size = NSFont.preferredFont(forTextStyle: .callout).pointSize
        let lines = MagicKeyCoreCatalogSupport.withCatalog { Self.cardWarnings(language: language) }
        #expect(lines.count == 8, "\(lines.count) lines")
        for line in lines {
            let width = Self.width(line, fontSize: size)
            #expect(width <= Self.cardLimit, "\(language): \(width) pt wide, limit \(Self.cardLimit): \(line)")
        }
    }

    static func mixedLists(language: String) -> [(KeyShortcut, [MagicChordTaker])] {
        let spotlight = MagicChordTaker(kind: .systemHotkey(ids: [64]), name: language.hasPrefix("zh") ? "聚焦" : "Spotlight")
        let raycast = MagicChordTaker(kind: .app(bundleID: "com.raycast.macos"), name: "Raycast")
        let alfred = MagicChordTaker(kind: .app(bundleID: "com.runningwithcrayons.Alfred"), name: "Alfred")
        return [(commandSpace, [spotlight, raycast]), (commandSpace, [raycast, spotlight]), (optionSpace, [raycast, alfred]),
                (optionSpace, [alfred, raycast]), (commandTab, [spotlight, MagicChordTaker(kind: .system, name: "")])]
    }

    @Test(arguments: MagicKeyOneLineAcceptanceTests.languages)
    func theTakenLineOfSeveralTakersFitsOneLine(_ language: String) {
        let lines = MagicKeyCoreCatalogSupport.withCatalog {
            Self.mixedLists(language: language).map { MagicKeyText.takenReason(chord: $0.0, takers: $0.1, language: language) }
        }
        #expect(lines.count == 5)
        for line in lines {
            let width = Self.width(line, fontSize: MagicKeyLayout.problemFontSize)
            #expect(width <= Self.popoverLimit, "\(language): \(width) pt wide, limit \(Self.popoverLimit): \(line)")
        }
    }

    @Test(arguments: MagicKeyOneLineAcceptanceTests.languages)
    func theCardWarningOfSeveralTakersFitsOneLine(_ language: String) {
        let size = NSFont.preferredFont(forTextStyle: .callout).pointSize
        let lines = MagicKeyCoreCatalogSupport.withCatalog { () -> [String] in
            var lines: [String] = []
            for (chord, takers) in Self.mixedLists(language: language) {
                lines.append(MagicKeyText.cardTakenOff(chord: chord, takers: takers, language: language))
                let taken = MagicKeyText.cardTaken(chord: chord, takers: takers, language: language)
                lines.append(MagicKeyText.sentences([taken, MagicKeyText.cardTakenNext(trigger: "~", language: language)], language: language))
            }
            return lines
        }
        #expect(lines.count == 10)
        for line in lines {
            let width = Self.width(line, fontSize: size)
            #expect(width <= Self.cardLimit, "\(language): \(width) pt wide, limit \(Self.cardLimit): \(line)")
        }
    }

    @Test func theCoreCatalogIsFoundAndHoldsEveryLanguage() {
        #expect(MagicKeyCoreCatalogSupport.url != nil, "no core catalog next to the app package")
        for language in Self.languages where language != "en" && language != "zh-Hans" {
            #expect(MagicKeyCoreCatalogSupport.tables[language]?["That key combination didn't arrive. macOS or another app may use it."] != nil, "\(language) is not in the catalog")
        }
    }

    static let appTexts: [(key: String, size: CGFloat, limit: CGFloat)] = [
        ("Press up to two keys…", 12, 218), ("Click to record", 12, 218),
        ("Press Esc to cancel.", 11, 412), ("A key combination works anywhere.", 11, 412),
    ]

    @Test(arguments: MagicKeyOneLineAcceptanceTests.languages)
    func theFieldTextsAndTheFootersFit(_ language: String) throws {
        for (key, size, limit) in Self.appTexts {
            let text = try MagicKeyRoundSevenCatalog.text(key, in: language)
            let width = Self.width(text, fontSize: size)
            #expect(width <= limit, "\(language): \"\(text)\" is \(width) pt wide at \(size) pt, limit \(limit)")
        }
    }
}
