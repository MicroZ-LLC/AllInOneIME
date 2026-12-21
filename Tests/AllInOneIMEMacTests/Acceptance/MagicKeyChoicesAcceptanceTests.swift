import AllInOneIMECore
import Foundation
import Testing

@testable import AllInOneIMEMac

@Suite(.serialized)
struct MagicKeyChoicesAcceptanceTests {
    typealias T = Cleanup079MacText

    static let characterTexts: [(english: String, chinese: String, text: @Sendable () -> String)] = [
        ("at line start", "行首", { MagicKeyPopoverText.atLineStart }),
        ("Type a symbol…", "输入一个符号…", { MagicKeyPopoverText.pressCharacter }),
        ("None", "无", { MagicKeyPopoverText.noneChoice }),
        ("Don't open the commands with a character", "不用字符打开命令", { MagicKeyPopoverText.noneHelp }),
        ("Click, then type the new character", "点一下，再按新的字符", { MagicKeyPopoverText.characterHint }),
        ("None", "无", { MagicKeyPopoverText.none }),
    ]

    @Test func theCharacterGroupsTextsAreExactInEnglishAndChinese() {
        let saved = UIText.choice
        defer { UIText.choice = saved }
        UIText.choice = "en"
        for entry in Self.characterTexts { #expect(entry.text() == entry.english, "en: \(entry.english)") }
        UIText.choice = "zh"
        for entry in Self.characterTexts { #expect(entry.text() == entry.chinese, "zh: \(entry.english)") }
    }

    static let popoverTexts: [(english: String, chinese: String)] = [
        ("Character", "字符"),
        ("Key combination", "组合键"),
        ("at line start", "行首"),
        ("Type a symbol…", "输入一个符号…"),
        ("None", "无"),
        ("Don't open the commands with a character", "不用字符打开命令"),
        ("Click, then type the new character", "点一下，再按新的字符"),
        ("Click to record", "点按以录制"),
        ("Press up to two keys…", "按下组合键（最多两个键）…"),
        ("Recommended", "推荐"),
        ("A key combination works anywhere.", "组合键在哪里都能用。"),
        ("Pick another", "换一个"),
        ("Use anyway", "仍然使用"),
        ("Remove the key combination", "去掉组合键"),
        ("None", "无"),
        ("Click, then press the new key combination", "点一下，再按新的组合键"),
        ("Turn off %@ for %@?", "关闭「%@」的 %@？"),
        ("%@'s %@ will be turned off, as in System Settings → Keyboard → Keyboard Shortcuts, and %@ opens the commands instead. Choosing another magic key turns it back on.",
         "将像在「系统设置 → 键盘 → 键盘快捷键」里那样关闭「%@」的 %@，改由它打开命令。换成别的魔法键时会重新打开。"),
        ("Turn Off", "关闭"),
        ("Open %@", "打开 %@"),
        ("Open Keyboard Shortcuts", "打开键盘快捷键"),
    ]

    @Test func theCatalogHoldsThePopoverTextsInEveryLanguage() throws {
        for (english, chinese) in Self.popoverTexts {
            try T.expectCatalog(english, chinese: chinese)
        }
    }

    static let hotkeyNames: [(english: String, chinese: String)] = [
        ("Spotlight", "聚焦"),
        ("Select the previous input source", "选择上一个输入法"),
        ("Select next source in Input menu", "选择“输入法”菜单中的下一个输入法"),
        ("Show Finder search window", "显示“访达”搜索窗口"),
        ("Move focus to next window", "将焦点移到下一个窗口"),
        ("Turn VoiceOver on or off", "打开或关闭 VoiceOver"),
        ("Move focus to the menu bar", "将焦点移到菜单栏"),
        ("Move focus to the Dock", "将焦点移到程序坞"),
        ("a macOS keyboard shortcut", "一个 macOS 键盘快捷键"),
    ]

    @Test func theCatalogHoldsTheSystemShortcutNamesInEveryLanguage() throws {
        for (english, chinese) in Self.hotkeyNames {
            try T.expectCatalog(english, chinese: chinese)
        }
    }
}
