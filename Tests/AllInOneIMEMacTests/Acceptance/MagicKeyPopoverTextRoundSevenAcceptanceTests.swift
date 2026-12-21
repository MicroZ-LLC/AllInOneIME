import AllInOneIMECore
import Foundation
import Testing

@testable import AllInOneIMEMac

@Suite(.serialized)
struct MagicKeyPopoverTextRoundSevenAcceptanceTests {
    static let texts: [(english: String, chinese: String, text: @Sendable () -> String)] = [
        ("Type a symbol…", "输入一个符号…", { MagicKeyPopoverText.pressCharacter }),
        ("Press up to two keys…", "按下组合键（最多两个键）", { MagicKeyPopoverText.press }),
        ("Recommended", "推荐", { MagicKeyPopoverText.recommended }),
        ("A key combination works anywhere.", "组合键在哪里都能用。", { MagicKeyPopoverText.footer }),
        ("Pick another", "换一个", { MagicKeyPopoverText.tryAnother }),
        ("Use anyway", "仍然使用", { MagicKeyPopoverText.useAnyway }),
        ("None", "无", { MagicKeyPopoverText.noneChoice }),
        ("None", "无", { MagicKeyPopoverText.none }),
        ("Character", "字符", { MagicKeyPopoverText.character }),
        ("Key combination", "组合键", { MagicKeyPopoverText.combination }),
        ("at line start", "行首", { MagicKeyPopoverText.atLineStart }),
        ("Don't open the commands with a character", "不用字符打开命令", { MagicKeyPopoverText.noneHelp }),
        ("Click, then type the new character", "点一下，再按新的字符", { MagicKeyPopoverText.characterHint }),
        ("Remove the key combination", "去掉组合键", { MagicKeyPopoverText.remove }),
        ("Click, then press the new key combination", "点一下，再按新的组合键", { MagicKeyPopoverText.fieldHint }),
        ("Turn Off", "关闭", { MagicKeyPopoverText.turnOff }),
        ("Open Keyboard Shortcuts", "打开键盘快捷键", { MagicKeyPopoverText.openKeyboardShortcuts }),
    ]

    @Test func theTextsAreExactInEnglishAndChinese() {
        let saved = UIText.choice
        defer { UIText.choice = saved }
        UIText.choice = "en"
        for entry in Self.texts { #expect(entry.text() == entry.english, "en: \(entry.english)") }
        UIText.choice = "zh"
        for entry in Self.texts { #expect(entry.text() == entry.chinese, "zh: \(entry.english)") }
    }

    @Test func theVoiceOverValueAndTheTileSayTheSameNone() {
        let saved = UIText.choice
        defer { UIText.choice = saved }
        for choice in ["en", "zh"] {
            UIText.choice = choice
            #expect(MagicKeyPopoverText.none == MagicKeyPopoverText.noneChoice, "\(choice)")
        }
    }

    @Test func theUnchangedConfirmationTextsStay() {
        let saved = UIText.choice
        defer { UIText.choice = saved }
        UIText.choice = "en"
        #expect(MagicKeyPopoverText.confirmTitle(chord: "⌘␣", names: "Spotlight") == "Turn off ⌘␣ for Spotlight?")
        #expect(MagicKeyPopoverText.open("Raycast") == "Open Raycast")
        #expect(MagicKeyPopoverText.confirmMessage(chord: "⌘␣", names: "Spotlight").hasPrefix("Spotlight's ⌘␣ will be turned off"))
        UIText.choice = "zh"
        #expect(MagicKeyPopoverText.confirmTitle(chord: "⌘␣", names: "聚焦") == "关闭「聚焦」的 ⌘␣？")
    }

    @Test func theSpotlightNameIsShortInChineseAndPlainElsewhere() {
        #expect(SymbolicHotkeys.name(id: 64, language: "zh-Hans") == "聚焦")
        #expect(SymbolicHotkeys.displayName(id: 64, language: "zh-Hans") == "聚焦")
        #expect(SymbolicHotkeys.name(id: 64, language: "en") == "Spotlight")
        #expect(SymbolicHotkeys.displayName(id: 64, language: "en") == "Spotlight")
        #expect(SymbolicHotkeys.name(id: 60, language: "zh-Hans") == "选择上一个输入法")
        #expect(SymbolicHotkeys.name(id: 59, language: "zh-Hans") == "打开或关闭 VoiceOver")
    }

    @Test(arguments: MagicKeyRoundSevenAppCatalogData.rows.map { $0.key })
    func theAppCatalogHoldsTheTextWithEveryTranslation(_ key: String) throws {
        let rows = MagicKeyRoundSevenAppCatalogData.rows.filter { $0.key == key }
        let entry = try #require(try MagicKeyRoundSevenCatalog.liveEntry(key), "no live app catalog entry \"\(key)\"")
        let translated = MagicKeyRoundSevenCatalog.translations(entry)
        let states = MagicKeyRoundSevenCatalog.states(entry)
        for row in rows {
            #expect(entry["comment"] as? String == row.chinese, "\(row.api): zh-Hans is \(entry["comment"] ?? "none")")
            for (language, text) in row.translations.sorted(by: { $0.key < $1.key }) {
                #expect(translated[language] == text, "\(row.api) \(language): \"\(translated[language] ?? "none")\", wanted \"\(text)\"")
                #expect(states[language] == "translated", "\(row.api) \(language): state \(states[language] ?? "none")")
            }
        }
    }

    static let oldKeys = [
        "Press a character…", "Press a key combination…", "recommended", "Try another", "Use it anyway",
        "A key combination opens the commands anywhere. ⌘Space belongs to Spotlight or Raycast and never reaches an input method.",
    ]

    @Test func theTextsThisRoundReplacedAreNoLongerLive() throws {
        for key in Self.oldKeys {
            #expect(try MagicKeyRoundSevenCatalog.liveEntry(key) == nil, "\"\(key)\" is still live")
        }
    }

    @Test func noLiveAppTextSaysTheMagicKeyMustBeOneSymbol() throws {
        for (key, entry) in try MagicKeyRoundSevenCatalog.strings() where MagicKeyRoundSevenCatalog.isLive(entry) {
            #expect(!key.contains("The magic key must be one symbol") && !(entry["comment"] as? String ?? "").contains("魔法键只能是一个符号"), "\"\(key)\"")
        }
    }

    @Test func theGermanTextsHaveNoSpaceInsideTheirQuotes() throws {
        for row in MagicKeyRoundSevenAppCatalogData.rows {
            let german = row.translations["de"] ?? ""
            #expect(!german.contains("„ ") && !german.contains(" “"), "\(row.api): \(german)")
        }
    }
}
