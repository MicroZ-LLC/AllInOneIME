import AllInOneIMECore
import Foundation
import Testing

@testable import AllInOneIMEMac

@Suite(.serialized)
struct MagicKeyRoundTenAppCatalogAcceptanceTests {
    static let clickToRecord: [String: String] = [
        "zh-Hant": "點按以錄製", "de": "Zum Aufnehmen klicken", "es": "Haz clic para grabar", "fr": "Cliquez pour enregistrer",
        "ja": "クリックして記録", "ko": "클릭하여 기록", "pt-BR": "Clique para gravar",
    ]

    @Test func clickToRecordIsInTheAppCatalogWithItsChineseAndEveryTranslation() throws {
        let entry = try #require(try MagicKeyRoundSevenCatalog.liveEntry("Click to record"), "no live app catalog entry \"Click to record\"")
        #expect(entry["comment"] as? String == "点按以录制", "zh-Hans: \(entry["comment"] ?? "none")")
        let translated = MagicKeyRoundSevenCatalog.translations(entry)
        let states = MagicKeyRoundSevenCatalog.states(entry)
        for (language, text) in Self.clickToRecord.sorted(by: { $0.key < $1.key }) {
            #expect(translated[language] == text, "\(language): found \"\(translated[language] ?? "none")\", wanted \"\(text)\"")
            #expect(states[language] == "translated", "\(language): state \(states[language] ?? "none")")
        }
    }

    @Test func pressUpToTwoKeysKeepsItsChineseAndItsTranslations() throws {
        let entry = try #require(try MagicKeyRoundSevenCatalog.liveEntry("Press up to two keys…"))
        #expect(entry["comment"] as? String == "按下组合键（最多两个键）…", "zh-Hans: \(entry["comment"] ?? "none")")
        let translated = MagicKeyRoundSevenCatalog.translations(entry)
        let row = try #require(MagicKeyRoundSevenAppCatalogData.rows.first { $0.key == "Press up to two keys…" })
        for (language, text) in row.translations.sorted(by: { $0.key < $1.key }) {
            #expect(translated[language] == text, "\(language): found \"\(translated[language] ?? "none")\", wanted \"\(text)\"")
        }
        #expect(row.api == "pressRecording")
    }

    @Test func theOldRecordingTextIsAbsentNotStale() throws {
        let strings = try MagicKeyRoundSevenCatalog.strings()
        #expect(strings["Press a key combination…"] == nil, "\"Press a key combination…\" is still in the app catalog")
        #expect(!strings.keys.contains { $0.hasPrefix("Press a key combination") })
    }

    @Test func theTwoFieldTextsAreExactInEnglishAndChinese() {
        let saved = UIText.choice
        defer { UIText.choice = saved }
        UIText.choice = "en"
        #expect(MagicKeyPopoverText.press == "Click to record", "\(MagicKeyPopoverText.press)")
        #expect(MagicKeyPopoverText.pressRecording == "Press up to two keys…", "\(MagicKeyPopoverText.pressRecording)")
        UIText.choice = "zh"
        #expect(MagicKeyPopoverText.press == "点按以录制", "\(MagicKeyPopoverText.press)")
        #expect(MagicKeyPopoverText.pressRecording == "按下组合键（最多两个键）…", "\(MagicKeyPopoverText.pressRecording)")
    }

    @Test func noNewAppTextHasThreeDots() throws {
        let entry = try #require(try MagicKeyRoundSevenCatalog.liveEntry("Click to record"))
        for text in ["Click to record", entry["comment"] as? String ?? ""] + MagicKeyRoundSevenCatalog.translations(entry).values {
            #expect(!text.contains("..."), "\(text)")
        }
    }

    @Test(arguments: MagicKeyOneLineAcceptanceTests.languages)
    func theCatalogGivesClickToRecordInEveryLanguage(_ language: String) throws {
        let text = try MagicKeyRoundSevenCatalog.text("Click to record", in: language)
        #expect(!text.isEmpty)
        if language != "en" { #expect(text != "Click to record", "\(language) is not translated") }
    }
}
