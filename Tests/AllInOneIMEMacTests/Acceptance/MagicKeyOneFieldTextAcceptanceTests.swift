import AllInOneIMECore
import Foundation
import Testing

@testable import AllInOneIMEMac

@Suite(.serialized)
struct MagicKeyOneFieldTextAcceptanceTests {
    static let texts: [(english: String, text: @Sendable () -> String)] = [
        ("Press a symbol or a key combination…", { MagicKeyPopoverText.pressRecording }),
        ("A symbol works at line start, a key combination anywhere.", { MagicKeyPopoverText.footer }),
        ("Click, then press the new magic key", { MagicKeyPopoverText.fieldHint }),
    ]

    static func inLanguage<T>(_ language: String, _ body: () throws -> T) rethrows -> T {
        let saved = UIText.choice
        defer { UIText.choice = saved }
        UIText.choice = language
        return try body()
    }

    @Test func theFieldsTextsAreTheSpecsInEnglish() {
        Self.inLanguage("en") {
            for (english, text) in Self.texts { #expect(text() == english) }
        }
    }

    @Test func theThreeNewTextsAreTranslatedInEveryShippedLanguage() throws {
        for (english, text) in Self.texts {
            let entry = try #require(try MagicKeyRoundSevenCatalog.liveEntry(english), "no live catalog entry \"\(english)\"")
            #expect(entry["comment"] as? String == Self.inLanguage("zh") { text() })
            let translations = MagicKeyRoundSevenCatalog.translations(entry), states = MagicKeyRoundSevenCatalog.states(entry)
            for language in MagicKeyRoundSevenCatalog.others {
                let found = translations[language] ?? ""
                #expect(!found.isEmpty && found != english, "\(language): \"\(english)\" is \"\(found)\"")
                #expect(states[language] == "translated", "\(language): \"\(english)\" is \(states[language] ?? "not there")")
                #expect(!found.contains("..."), "\(language): \(found)")
            }
            let all = [english] + translations.values
            #expect(Set(all.map { $0.contains("…") }).count == 1, "the … is lost in a language: \(all)")
        }
    }

    static let goneTexts = [
        "A key combination works anywhere.", "at line start", "Character", "Click to record", "Click, then press the new key combination",
        "Click, then type the new character", "Key combination", "magicKey.combination.none", "Press Esc to cancel.", "Press up to two keys…",
        "Remove the key combination", "Type a symbol…",
    ]

    @Test func theTextsOfTheTwoSectionsAreGoneFromTheCatalog() throws {
        let strings = try MagicKeyRoundSevenCatalog.strings()
        for key in Self.goneTexts { #expect(strings[key] == nil, "\"\(key)\" is still in the catalog") }
    }

    static let goneNames = [
        "MagicCharacterRecorder", "MagicCharacterListener", "MagicChordListener", "MagicChordRecorderField", "recordingCharacter", "characterRefused",
        "removeChord", "allowsRemove", "startRecordingCharacter", "MagicKeyLayout.dimmedOpacity",
    ]

    @Test func noSourceKnowsTheTwoSectionsParts() throws {
        let library = Cleanup079MacText.repository.appendingPathComponent("Sources/AllInOneIMEMac")
        let names = try FileManager.default.contentsOfDirectory(atPath: library.path).filter { $0.hasSuffix(".swift") }
        let all = try MagicKeyCapsWiringAcceptanceTests.sources().map { ($0.name, $0.text) }
            + names.map { ($0, try String(contentsOf: library.appendingPathComponent($0), encoding: .utf8)) }
        for (name, text) in all {
            for gone in Self.goneNames { #expect(!text.contains(gone), "\(name) still has \(gone)") }
        }
        let layout = try #require(all.first { $0.0 == "MagicKeyLayout.swift" }).1
        for gone in ["characterKeySize", "tileGap", "characterTileMinWidth", "tileSidePadding", "caret", "dimmedOpacity"] {
            #expect(!layout.contains(gone), "MagicKeyLayout still has \(gone)")
        }
        let text = try #require(all.first { $0.0 == "MagicKeyPopoverText.swift" }).1
        for gone in ["character", "combination", "atLineStart", "pressCharacter", "characterHint", "press", "escToCancel", "remove", "none"] {
            #expect(!text.contains("var \(gone):"), "MagicKeyPopoverText still has \(gone)")
        }
    }

    static let goneFromDocs = [
        "Click to record", "Press up to two keys", "Press Esc to cancel.", "Type a symbol…", "Remove the key combination", "**Character**",
        "**Key combination**", "remove button", "CHARACTER and", "点按以录制", "最多两个键", "按 Esc 取消。", "输入一个符号…", "去掉组合键", "「字符」", "「组合键」",
        "**字符**", "**组合键**", "移除按钮",
    ]

    @Test func noPageMentionsTheTwoSectionsOrARemoveButton() throws {
        for path in try MagicKeyOnlyOneTextAcceptanceTests.pages() {
            let text = try MagicKeyRoundEightDocsAcceptanceTests.flat(path)
            for gone in Self.goneFromDocs { #expect(!text.contains(gone), "\(path) still says \(gone)") }
            for line in text.components(separatedBy: ". ") where line.contains("magic key") && line.contains("combination") {
                #expect(!line.contains("⊗") && !line.contains("dimmed"), "\(path): \(line)")
            }
        }
    }

    @Test func bothSettingsPagesDescribeOneFieldWithTheTextsItShows() throws {
        #expect(try MagicKeyRoundEightDocsAcceptanceTests.flat("docs/settings.md").contains("one field"))
        #expect(try MagicKeyRoundEightDocsAcceptanceTests.flat("docs/zh-CN/settings.md").contains("一个框"))
        for (path, language) in [("docs/settings.md", "en"), ("docs/zh-CN/settings.md", "zh")] {
            let page = try MagicKeyRoundNineDocsAcceptanceTests.squashed(path)
            let shown = Self.inLanguage(language) { [MagicKeyPopoverText.pressRecording, MagicKeyPopoverText.footer, MagicKeyPopoverText.tryAnother] }
            for text in shown { #expect(page.contains(text.components(separatedBy: .whitespaces).joined()), "\(path) does not say \(text)") }
        }
    }
}
