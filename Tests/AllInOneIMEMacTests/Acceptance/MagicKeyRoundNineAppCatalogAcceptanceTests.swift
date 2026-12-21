import AllInOneIMECore
import Foundation
import Testing

@testable import AllInOneIMEMac

@Suite(.serialized)
struct MagicKeyRoundNineAppCatalogAcceptanceTests {
    static let noneKey = "magicKey.combination.none"

    static let none: [String: String] = [
        "en": "None", "zh-Hant": "無", "de": "Keine", "es": "Ninguna", "fr": "Aucune", "ja": "なし", "ko": "없음", "pt-BR": "Nenhuma",
    ]

    @Test func theRecordingFieldTextHasTheEllipsisInChineseAndKeepsItsEnglishKey() throws {
        let saved = UIText.choice
        defer { UIText.choice = saved }
        UIText.choice = "zh"
        #expect(MagicKeyPopoverText.pressRecording == "按下组合键（最多两个键）…", "\(MagicKeyPopoverText.pressRecording)")
        UIText.choice = "en"
        #expect(MagicKeyPopoverText.pressRecording == "Press up to two keys…", "\(MagicKeyPopoverText.pressRecording)")
        let entry = try #require(try MagicKeyRoundSevenCatalog.liveEntry("Press up to two keys…"))
        #expect(entry["comment"] as? String == "按下组合键（最多两个键）…", "\(entry["comment"] ?? "none")")
        #expect(MagicKeyRoundSevenCatalog.translations(entry)["zh-Hant"] == "按下組合鍵（最多兩個鍵）…")
    }

    @Test func theVoiceOverValueOfAnEmptyFieldHasItsOwnCatalogEntryInEveryLanguage() throws {
        let entry = try #require(try MagicKeyRoundSevenCatalog.liveEntry(Self.noneKey), "no live catalog entry \"\(Self.noneKey)\"")
        #expect(entry["comment"] as? String == "无", "zh-Hans: \(entry["comment"] ?? "none")")
        let translated = MagicKeyRoundSevenCatalog.translations(entry)
        let states = MagicKeyRoundSevenCatalog.states(entry)
        for (language, text) in Self.none.sorted(by: { $0.key < $1.key }) {
            #expect(translated[language] == text, "\(language): found \"\(translated[language] ?? "none")\", wanted \"\(text)\"")
            #expect(states[language] == "translated", "\(language): state \(states[language] ?? "none")")
        }
    }

    @Test func theNoneTileKeepsItsKeyAndItsGermanKeins() throws {
        let entry = try #require(try MagicKeyRoundSevenCatalog.liveEntry("None"))
        #expect(MagicKeyRoundSevenCatalog.translations(entry)["de"] == "Keins", "\(MagicKeyRoundSevenCatalog.translations(entry)["de"] ?? "none")")
        #expect(entry["comment"] as? String == "无")
        let source = try InputMenuWritesTests.source("../AllInOneIMEMac/MagicKeyPopoverText.swift")
        #expect(source.contains(#"tr("无", "None", key: "magicKey.combination.none")"#), "the VoiceOver value is not the keyed entry")
        #expect(source.contains(#"var noneChoice: String { tr("无", "None") }"#), "the None tile lost its key")
    }

    @Test func theVoiceOverValueIsNoneInEnglishAndChinese() {
        let saved = UIText.choice
        defer { UIText.choice = saved }
        UIText.choice = "en"
        #expect(MagicKeyPopoverText.none == "None", "\(MagicKeyPopoverText.none)")
        UIText.choice = "zh"
        #expect(MagicKeyPopoverText.none == "无", "\(MagicKeyPopoverText.none)")
    }

    @Test func noRoundNineAppTextHasThreeDots() throws {
        for key in [Self.noneKey, "Press up to two keys…"] {
            let entry = try #require(try MagicKeyRoundSevenCatalog.liveEntry(key))
            for text in [key, entry["comment"] as? String ?? ""] + MagicKeyRoundSevenCatalog.translations(entry).values {
                #expect(!text.contains("..."), "\"\(key)\": \(text)")
            }
        }
    }
}
