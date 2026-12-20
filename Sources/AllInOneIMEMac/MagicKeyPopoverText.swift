import AllInOneIMECore

public enum MagicKeyPopoverText {
    public static var character: String { tr("字符", "Character") }
    public static var combination: String { tr("组合键", "Key combination") }
    public static var afterSpace: String { tr("行首或空格后", "at line start or after a space") }
    public static var current: String { tr("当前", "current") }
    public static var press: String { tr("按下组合键…", "Press a key combination…") }
    public static var recommended: String { tr("推荐", "recommended") }
    public static var footer: String {
        tr("组合键在哪里都能打开命令。⌘空格归聚焦或 Raycast 所有，到不了输入法。",
           "A key combination opens the commands anywhere. ⌘Space belongs to Spotlight or Raycast and never reaches an input method.")
    }
    public static var tryAnother: String { tr("换一个", "Try another") }
    public static var useAnyway: String { tr("仍然使用", "Use it anyway") }
    public static var remove: String { tr("去掉组合键", "Remove the key combination") }
    public static var none: String { tr("无", "none") }
    public static var fieldHint: String { tr("点一下，再按新的组合键", "Click, then press the new key combination") }
    public static var turnOff: String { tr("关闭", "Turn Off") }
    public static var openKeyboardShortcuts: String { tr("打开键盘快捷键", "Open Keyboard Shortcuts") }

    public static func confirmTitle(chord: String, names: String) -> String {
        tr("关闭「\(names)」的 \(chord)？", "Turn off \(chord) for \(names)?")
    }

    public static func confirmMessage(chord: String, names: String) -> String {
        tr("将像在「系统设置 → 键盘 → 键盘快捷键」里那样关闭「\(names)」的 \(chord)，改由它打开命令。换成别的魔法键时会重新打开。",
           "\(names)'s \(chord) will be turned off, as in System Settings → Keyboard → Keyboard Shortcuts, and \(chord) opens the commands instead. Choosing another magic key turns it back on.")
    }

    public static func open(_ app: String) -> String { tr("打开 \(app)", "Open \(app)") }
}
