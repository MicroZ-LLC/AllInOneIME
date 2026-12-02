import Foundation

/// What macOS itself does on a press of fn (🌐), voice input's key on the Mac (`ModifierRoles.mac`): System Settings →
/// Keyboard, 「按下🌐︎键时」 / "Press 🌐 key to" (「按下fn键时」 / "Press fn key to" for a keyboard without 🌐), kept as
/// `AppleFnUsageType` in com.apple.HIToolbox, which the Mac shell reads and never writes. An input method is handed the
/// key's changes after the system has seen them (and Siri's event tap), and nothing public keeps the system from acting
/// on them too: where it acts, the voice setting's note and the doctor say to choose 「不执行任何操作」 / "Do Nothing"
/// (`voiceAdvice`).
public enum FnKeyAction: Equatable, Sendable {
    case nothing
    case changeInputSource
    case emojiAndSymbols
    /// 「开始听写（连按两下🌐︎键）」 / "Start Dictation (Press 🌐 Twice)".
    case dictation
    /// Never chosen: macOS's default, which isn't "Do Nothing".
    case systemDefault
    /// A value this version doesn't know.
    case other(Int)

    /// From `AppleFnUsageType` (nil: not set): 0 Do Nothing, 1 Change Input Source, 2 Show Emoji & Symbols, 3 Start
    /// Dictation, as System Settings writes it.
    public init(usageType: Int?) {
        switch usageType {
        case nil: self = .systemDefault
        case 0?: self = .nothing
        case 1?: self = .changeInputSource
        case 2?: self = .emojiAndSymbols
        case 3?: self = .dictation
        case let value?: self = .other(value)
        }
    }

    /// The action as System Settings names it; nil where it can't be named (none, the default, one unknown).
    func name(_ t: InterfaceWords) -> String? {
        switch self {
        case .changeInputSource: return t.tr("更改输入法", "Change Input Source", key: "fnKey.changeInputSource")
        case .emojiAndSymbols: return t.tr("显示表情与符号", "Show Emoji & Symbols", key: "fnKey.emojiAndSymbols")
        case .dictation: return t.tr("开始听写", "Start Dictation", key: "fnKey.dictation")
        case .nothing, .systemDefault, .other: return nil
        }
    }

    /// What to change, where macOS acts on fn too (holding fn to talk may set that off when it is let go): nil where it
    /// does nothing. Where fn changes the input source, also what changes it then: ⌃Space, named as System Settings names
    /// its shortcut (Keyboard Shortcuts → Input Sources: 「选择上一个输入法」 / "Select the previous input source").
    public func voiceAdvice(in t: InterfaceWords = InterfaceWords(language: UIText.language)) -> String? {
        guard self != .nothing else { return nil }
        if self == .changeInputSource {
            return t.tr("macOS 按下 fn 键时还会「更改输入法」，按住 fn 说话时也可能触发它。请在 系统设置 → 键盘 里把按下 fn 键时的操作改成"
                            + "「不执行任何操作」。这样 fn（🌐）键就不再切换输入法，改用 ⌃空格 切换（键盘快捷键… → 输入法 →「选择上一个输入法」）。",
                        "macOS also does “Change Input Source” when fn is pressed, and holding fn to talk may set that off. In "
                            + "System Settings → Keyboard, set what pressing fn does to “Do Nothing”. The fn (🌐) key then no "
                            + "longer switches input sources: ⌃Space does (Keyboard Shortcuts… → Input Sources → “Select the "
                            + "previous input source”).")
        }
        guard let name = name(t) else {
            return t.tr("macOS 按下 fn 键时还会执行别的操作，按住 fn 说话时也可能触发它。请在 系统设置 → 键盘 里把按下 fn 键时的操作改成「不执行任何操作」。",
                        "macOS also acts when fn is pressed, and holding fn to talk may set that off. In System Settings → Keyboard, "
                            + "set what pressing fn does to “Do Nothing”.")
        }
        return t.tr("macOS 按下 fn 键时还会「\(name)」，按住 fn 说话时也可能触发它。请在 系统设置 → 键盘 里把按下 fn 键时的操作改成「不执行任何操作」。",
                    "macOS also does “\(name)” when fn is pressed, and holding fn to talk may set that off. In System Settings → "
                        + "Keyboard, set what pressing fn does to “Do Nothing”.")
    }
}
