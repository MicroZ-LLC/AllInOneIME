import AllInOneIMECore

public enum MagicKeyPopoverText {
    public static var pressRecording: String { tr("按一个符号或组合键…", "Press a symbol or a key combination…") }
    public static var recommended: String { tr("推荐", "Recommended") }
    public static var footer: String { tr("符号在行首能用，组合键在哪里都能用。", "A symbol works at line start, a key combination anywhere.") }
    public static var tryAnother: String { tr("换一个", "Pick another") }
    public static var useAnyway: String { tr("仍然使用", "Use anyway") }
    public static var fieldHint: String { tr("点一下，再按新的魔法键", "Click, then press the new magic key") }
    public static var turnOff: String { tr("关闭", "Turn Off") }
    public static var openKeyboardShortcuts: String { tr("打开键盘快捷键", "Open Keyboard Shortcuts") }
    public static var appKeepsElsewhere: String {
        tr("在文本框里它打开 AllInOneIME，在别处仍打开那个 App。", "In text fields it opens AllInOneIME; elsewhere, the other app.")
    }
    public static var needsAccessibility: String {
        tr("没有「辅助功能」权限，在文本框里它也打开那个 App。", "Without Accessibility, it opens the other app in text fields too.")
    }

    public static func confirmTitle(chord: String, names: String) -> String {
        tr("关闭「\(names)」的 \(chord)？", "Turn off \(chord) for \(names)?")
    }

    public static func confirmMessage(chord: String, names: String) -> String {
        tr(
            "将像在「系统设置 → 键盘 → 键盘快捷键」里那样关闭「\(names)」的 \(chord)，改由它打开命令。换成别的魔法键时会重新打开。",
            "\(names)'s \(chord) will be turned off, as in System Settings → Keyboard → Keyboard Shortcuts, and \(chord) opens the commands instead. Choosing another magic key turns it back on."
        )
    }
}
