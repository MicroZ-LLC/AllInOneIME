import Foundation

extension Doctor {
    /// Voice input's findings: the microphone (`Facts.microphone`, unknown: not looked at), and, with voice input on, what
    /// macOS does on fn, its key (`Facts.fnKey`, nil: not looked at): where it acts too, a warning that says what to change
    /// (`FnKeyAction.voiceAdvice`), as the voice setting's note does, its fix System Settings' Keyboard pane.
    static func voice(_ facts: Facts, _ t: Words) -> [Finding] {
        var out: [Finding] = []
        if facts.config?.voiceInput != false {
            switch facts.microphone {
            case .granted: out.append(Finding(area: .permissions, status: .ok, title: t.tr("麦克风已允许", "The microphone is allowed")))
            case .denied:
                out.append(Finding(area: .permissions, status: .problem, title: t.tr("麦克风没有允许", "The microphone isn't allowed"),
                                   detail: t.tr("语音输入用不了", "voice input can't work"), fix: .openPrivacy(.microphone)))
            case .notDetermined:
                out.append(Finding(area: .permissions, status: .ok,
                                   title: t.tr("麦克风：第一次说话时会问", "The microphone: asked the first time you dictate")))
            case .unknown: break
            }
        }
        guard facts.config?.voiceInput == true, let fnKey = facts.fnKey else { return out }
        if let advice = fnKey.voiceAdvice(in: t) {
            out.append(Finding(area: .inputMethod, status: .warning,
                               title: t.tr("按住 fn 说话：macOS 按下 fn 键时还有别的操作", "Hold fn to talk: macOS also acts on fn"),
                               detail: advice, fix: .openPrivacy(.keyboard)))
        } else {
            out.append(Finding(area: .inputMethod, status: .ok,
                               title: t.tr("按住 fn 说话：macOS 按下 fn 键时不执行任何操作", "Hold fn to talk: macOS does nothing else on fn")))
        }
        return out
    }
}

extension Doctor.PrivacyPane {
    /// The pane's place in System Settings.
    public var url: URL {
        // Keyboard's own name since macOS 13; Privacy & Security's panes are anchors of the security pane.
        let place = self == .keyboard ? "com.apple.Keyboard-Settings.extension" : "com.apple.preference.security?\(rawValue)"
        return URL(string: "x-apple.systempreferences:" + place) ?? URL(fileURLWithPath: "/System/Applications/System Settings.app")
    }

    /// What its fix says in the Assistant's preview (`Doctor.fixPreview`).
    func label(_ t: Doctor.Words) -> String {
        switch self {
        case .accessibility: return t.tr("打开系统设置 → 隐私与安全性 → 辅助功能", "Open System Settings → Privacy & Security → Accessibility")
        case .microphone: return t.tr("打开系统设置 → 隐私与安全性 → 麦克风", "Open System Settings → Privacy & Security → Microphone")
        case .automation: return t.tr("打开系统设置 → 隐私与安全性 → 自动化", "Open System Settings → Privacy & Security → Automation")
        case .keyboard: return t.tr("打开系统设置 → 键盘", "Open System Settings → Keyboard")
        }
    }
}
