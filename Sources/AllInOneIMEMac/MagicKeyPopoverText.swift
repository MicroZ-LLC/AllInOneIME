import AllInOneIMECore

public enum MagicKeyPopoverText {
    public static var character: String { tr("字符", "Character") }
    public static var combination: String { tr("组合键", "Key combination") }
    public static var atLineStart: String { tr("行首", "at line start") }
    public static var pressCharacter: String { tr("输入一个符号…", "Type a symbol…") }
    public static var noneChoice: String { tr("无", "None") }
    public static var noneHelp: String { tr("不用字符打开命令", "Don't open the commands with a character") }
    public static var characterHint: String { tr("点一下，再按新的字符", "Click, then type the new character") }
    public static var press: String { tr("点按以录制", "Click to record") }
    public static var pressRecording: String { tr("按下组合键（最多两个键）…", "Press up to two keys…") }
    public static var escToCancel: String { tr("按 Esc 取消。", "Press Esc to cancel.") }
    public static var recommended: String { tr("推荐", "Recommended") }
    public static var footer: String { tr("组合键在哪里都能用。", "A key combination works anywhere.") }
    public static var tryAnother: String { tr("换一个", "Pick another") }
    public static var useAnyway: String { tr("仍然使用", "Use anyway") }
    public static var remove: String { tr("去掉组合键", "Remove the key combination") }
    public static var none: String { tr("无", "None", key: "magicKey.combination.none") }
    public static var fieldHint: String { tr("点一下，再按新的组合键", "Click, then press the new key combination") }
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
        tr("将像在「系统设置 → 键盘 → 键盘快捷键」里那样关闭「\(names)」的 \(chord)，改由它打开命令。换成别的魔法键时会重新打开。",
           "\(names)'s \(chord) will be turned off, as in System Settings → Keyboard → Keyboard Shortcuts, and \(chord) opens the commands instead. Choosing another magic key turns it back on.")
    }
}
