import AllInOneIMECore
import Foundation

extension SymbolicHotkeys {
    struct Standard {
        var id: Int
        var keyCode: UInt16
        var modifiers: Modifiers
        var enabled = true
        var ascii = 65535
    }

    static let standards: [Standard] =
        [
            Standard(id: 7, keyCode: 120, modifiers: .control), Standard(id: 8, keyCode: 99, modifiers: .control),
            Standard(id: 9, keyCode: 118, modifiers: .control), Standard(id: 10, keyCode: 96, modifiers: .control),
            Standard(id: 11, keyCode: 97, modifiers: .control), Standard(id: 12, keyCode: 122, modifiers: .control),
            Standard(id: 13, keyCode: 98, modifiers: .control), Standard(id: 27, keyCode: 50, modifiers: .command, ascii: 96),
            Standard(id: 57, keyCode: 100, modifiers: .control), Standard(id: 59, keyCode: 96, modifiers: .command),
            Standard(id: 60, keyCode: 49, modifiers: .control, ascii: 32),
            Standard(id: 61, keyCode: 49, modifiers: [.control, .option], ascii: 32),
            Standard(id: 64, keyCode: 49, modifiers: .command, ascii: 32),
            Standard(id: 65, keyCode: 49, modifiers: [.option, .command], enabled: false, ascii: 32),
        ] + desktops

    private static let desktopKeys: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25]

    private static let desktops: [Standard] = desktopKeys.enumerated().map { index, code in
        Standard(id: 118 + index, keyCode: code, modifiers: .control, enabled: false, ascii: 49 + index)
    }

    public static let defaults: [SymbolicHotkey] = standards.map {
        SymbolicHotkey(id: $0.id, keyCode: $0.keyCode, modifiers: $0.modifiers, enabled: $0.enabled)
    }

    public static func name(id: Int, language: String) -> String? {
        let words = InterfaceWords(language: language)
        switch id {
        case 7: return words.tr("将焦点移到菜单栏", "Move focus to the menu bar")
        case 8: return words.tr("将焦点移到程序坞", "Move focus to the Dock")
        case 9: return words.tr("将焦点移到活跃或下一个窗口", "Move focus to the active or next window")
        case 10: return words.tr("将焦点移到窗口工具栏", "Move focus to the window toolbar")
        case 11: return words.tr("将焦点移到浮动窗口", "Move focus to the floating window")
        case 12: return words.tr("打开或关闭键盘访问", "Turn keyboard access on or off")
        case 13: return words.tr("更改 Tab 移动焦点的方式", "Change the way Tab moves focus")
        case 27: return words.tr("将焦点移到下一个窗口", "Move focus to next window")
        case 57: return words.tr("将焦点移到状态菜单", "Move focus to status menus")
        case 59: return words.tr("打开或关闭 VoiceOver", "Turn VoiceOver on or off")
        case 60: return words.tr("选择上一个输入法", "Select the previous input source")
        case 61: return words.tr("选择“输入法”菜单中的下一个输入法", "Select next source in Input menu")
        case 64: return words.tr("聚焦", "Spotlight")
        case 65: return words.tr("显示“访达”搜索窗口", "Show Finder search window")
        case 118...126: return words.tr("切换到桌面 \(id - 117)", "Switch to Desktop \(id - 117)")
        default: return nil
        }
    }

    public static func displayName(id: Int, language: String) -> String {
        name(id: id, language: language) ?? InterfaceWords(language: language).tr("一个 macOS 键盘快捷键", "a macOS keyboard shortcut")
    }
}
