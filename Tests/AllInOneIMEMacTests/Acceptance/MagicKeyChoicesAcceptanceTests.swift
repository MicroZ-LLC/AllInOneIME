import AllInOneIMECore
import Foundation
import Testing

@testable import AllInOneIMEMac

@Suite(.serialized)
struct MagicKeyChoicesAcceptanceTests {
    typealias T = Cleanup079MacText

    static let popoverTexts: [(english: String, chinese: String)] = [
        ("Recommended", "推荐"),
        ("Pick another", "换一个"),
        ("Use anyway", "仍然使用"),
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
