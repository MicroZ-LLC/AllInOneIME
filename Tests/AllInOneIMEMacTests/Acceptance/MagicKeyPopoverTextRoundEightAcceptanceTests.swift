import AllInOneIMECore
import Foundation
import Testing

@testable import AllInOneIMEMac

@Suite(.serialized)
struct MagicKeyPopoverTextRoundEightAcceptanceTests {
    static let rows: [(api: String, key: String, chinese: String, translations: [String: String])] = [
        (api: "escToCancel", key: "Press Esc to cancel.", chinese: "按 Esc 取消。", translations: ["zh-Hant": "按 Esc 取消。", "de": "Mit Esc abbrechen.", "es": "Pulsa Esc para cancelar.", "fr": "Appuyez sur Échap pour annuler.", "ja": "Esc でキャンセルします。", "ko": "취소하려면 Esc를 누르세요.", "pt-BR": "Pressione Esc para cancelar."]),
        (api: "noneChoice", key: "None", chinese: "无", translations: ["zh-Hant": "無", "de": "Keins", "es": "Ninguno", "fr": "Aucun", "ja": "なし", "ko": "없음", "pt-BR": "Nenhum"]),
    ]


    @Test(arguments: MagicKeyPopoverTextRoundEightAcceptanceTests.rows.map { $0.key })
    func theAppCatalogHoldsTheRoundEightTextWithEveryTranslation(_ key: String) throws {
        let entry = try #require(try MagicKeyRoundSevenCatalog.liveEntry(key), "no live app catalog entry \"\(key)\"")
        let translated = MagicKeyRoundSevenCatalog.translations(entry)
        let states = MagicKeyRoundSevenCatalog.states(entry)
        for row in Self.rows where row.key == key {
            #expect(entry["comment"] as? String == row.chinese, "\(row.api): zh-Hans is \(entry["comment"] ?? "none")")
            for (language, text) in row.translations.sorted(by: { $0.key < $1.key }) {
                #expect(translated[language] == text, "\(row.api) \(language): \"\(translated[language] ?? "none")\", wanted \"\(text)\"")
                #expect(states[language] == "translated", "\(row.api) \(language): state \(states[language] ?? "none")")
            }
        }
    }

    @Test func noneIsKeinsInGermanAndKeineIsGone() throws {
        let entry = try #require(try MagicKeyRoundSevenCatalog.liveEntry("None"))
        #expect(MagicKeyRoundSevenCatalog.translations(entry)["de"] == "Keins")
    }

    static let keys = MagicKeyPopoverTextRoundSevenAcceptanceTests.texts.map { $0.english } + rows.map { $0.key } + [
        "Turn off %@ for %@?",
    ]

    @Test func theOldRecordingTextIsNoLongerLive() throws {
        #expect(try MagicKeyRoundSevenCatalog.liveEntry("Press a key combination…") == nil, "\"Press a key combination…\" is still live")
        let strings = try MagicKeyRoundSevenCatalog.strings()
        #expect(strings["Press a key combination…"] == nil, "\"Press a key combination…\" is still in the catalog, live or stale")
    }

    @Test func noLiveAppMagicKeyTextHasThreeDotsInAnyLanguage() throws {
        for key in Self.keys {
            let entry = try #require(try MagicKeyRoundSevenCatalog.liveEntry(key), "no live app catalog entry \"\(key)\"")
            let texts = [key, entry["comment"] as? String ?? ""] + MagicKeyRoundSevenCatalog.translations(entry).values
            for text in texts { #expect(!text.contains("..."), "\"\(key)\": \(text)") }
        }
    }


    @Test func theRoundSevenTextsThatStayAreStillLive() throws {
        for key in ["Press up to two keys…", "Click to record", "A key combination works anywhere.", "Recommended"] {
            #expect(try MagicKeyRoundSevenCatalog.liveEntry(key) != nil, "\"\(key)\" is gone")
        }
    }
}

extension MagicKeyPopoverTextRoundSevenAcceptanceTests {
    @Test func theNewTextsAreExactInEnglishAndChinese() {
        let saved = UIText.choice
        defer { UIText.choice = saved }
        UIText.choice = "en"
        #expect(MagicKeyPopoverText.pressRecording == "Press up to two keys…")
        #expect(MagicKeyPopoverText.escToCancel == "Press Esc to cancel.")
        #expect(MagicKeyPopoverText.press == "Click to record")
        UIText.choice = "zh"
        #expect(MagicKeyPopoverText.pressRecording == "按下组合键（最多两个键）…")
        #expect(MagicKeyPopoverText.escToCancel == "按 Esc 取消。")
        #expect(MagicKeyPopoverText.press == "点按以录制")
    }

    @Test func noMagicKeyPopoverTextHasThreeDotsInEnglishOrChinese() {
        let saved = UIText.choice
        defer { UIText.choice = saved }
        for choice in ["en", "zh"] {
            UIText.choice = choice
            let texts = MagicKeyPopoverTextRoundSevenAcceptanceTests.texts.map { $0.text() }
                + [MagicKeyPopoverText.pressRecording, MagicKeyPopoverText.escToCancel]
            for text in texts { #expect(!text.contains("..."), "\(choice): \(text)") }
        }
    }
}
