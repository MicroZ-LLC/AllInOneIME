import AllInOneIMECore
import AppKit
import SwiftUI

enum VoiceInputText {
    static var handsFree: String {
        tr("或者一起按 fn 和 ⌃ 再松开，不用按住；再按一次结束。", "Or press fn and ⌃ together and let go to talk hands-free; again to stop.")
    }

    static var standing: String {
        VoiceInput.isSupported ? tr("在这台 Mac 上识别，不上传", "Recognized on this Mac, never uploaded")
            : tr("需要 macOS 26 或更新版本。", "Needs macOS 26 or later.")
    }

    static func short(_ action: FnKeyAction) -> String? {
        guard action == .changeInputSource else { return action.voiceAdvice() }
        return tr("macOS 按 fn 也会切换输入法。请到 系统设置 → 键盘，把它改成「不执行任何操作」。",
                  "macOS also switches the input source on fn. In System Settings → Keyboard, set it to “Do Nothing”.")
    }

    static var switching: String {
        tr("改成「不执行任何操作」以后，fn（🌐）键不再切换输入法，改用 ⌃空格 切换（键盘快捷键… → 输入法 →「选择上一个输入法」）。",
           "Once set to “Do Nothing”, the fn (🌐) key no longer switches input sources: ⌃Space does (Keyboard Shortcuts… → Input Sources → “Select the previous input source”).")
    }

    static var help: FeatureHelp {
        let demo = FeatureDemo.voice
        return FeatureHelp(title: SettingsSpot.voiceInput.title, line: demo.line, note: [handsFree, switching, advice].joined(separator: "\n"), demo: demo)
    }

    static var advice: String {
        tr("需要 macOS 收得到的 fn 键，有些外接键盘不把它发给 Mac。微信等 App 也在听 fn 时会一起录音：在那个 App 里关掉它的快捷键。",
           "Needs an fn key that macOS sees; some external keyboards don't send it. If another app also listens for fn (WeChat does by default), both record: turn its shortcut off.")
    }
}

struct VoiceInputRows: View {
    @ObservedObject var model: SettingsModel
    @State private var fnKeyAction = FnKeyAction.nothing

    var body: some View {
        BlockToggle(isOn: $model.config.voiceInput) {
            VStack(alignment: .leading, spacing: 4) {
                HelpTitle(title: SettingsSpot.voiceInput.title, help: VoiceInputText.help)
                Text(VoiceInputText.standing).font(BlockLayout.note).foregroundStyle(Color.quietText)
                if model.config.voiceInput, let advice = VoiceInputText.short(fnKeyAction) {
                    Text(advice).font(.callout).foregroundStyle(Color.warningText).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .settingsRow(.voiceInput, shown: model.spot)
        .onAppear { fnKeyAction = VoiceInput.fnKeyAction }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification).receive(on: RunLoop.main)) { _ in
            fnKeyAction = VoiceInput.fnKeyAction
        }
        if model.config.voiceInput {
            limitRow
            if VoiceInput.isSupported { setUpRows }
        }
    }

    @ViewBuilder private var setUpRows: some View {
        if let ready = voiceReady {
            LabeledContent(tr("语音模型和麦克风", "Speech models and microphone")) {
                if ready { Text(tr("都已就绪", "Ready")).foregroundStyle(.secondary) } else { ProgressView().controlSize(.small) }
            }
        } else {
            ForEach([Language.chinese, .english], id: \.self) { language in
                LabeledContent(tr("\(language.displayName)语音模型", "\(UIText.name(language)) speech model")) {
                    modelStatus(language)
                }
            }
            LabeledContent(tr("麦克风", "Microphone")) {
                switch model.microphone {
                case .granted: Text(tr("已允许", "Allowed")).foregroundStyle(.secondary)
                case .notDetermined: Button(tr("允许使用麦克风", "Allow Microphone")) { model.microphoneAction() }
                case .denied: Button(tr("已拒绝，去系统设置打开", "Denied: Open System Settings")) { model.microphoneAction() }
                }
            }
            if let error = model.voiceError { Text(error).foregroundStyle(Color.errorText) }
        }
    }

    private var voiceReady: Bool? {
        guard case .granted = model.microphone, model.voiceError == nil else { return nil }
        let installed = [Language.chinese, .english].map { model.modelProgress[$0] == nil ? model.installedModels[$0] : false }
        return installed.contains(false) ? nil : !installed.contains(nil)
    }

    private var limitRow: some View {
        BlockPicker(selection: Binding(get: { Config.clampedVoiceLimit(model.config.voiceLimitMinutes) }, set: { model.setVoiceLimit($0) })) {
            ForEach(model.config.voiceLimitChoices, id: \.self) { minutes in
                Text(UIText.voiceLimitChoice(minutes)).tag(minutes)
            }
        } label: {
            explained(UIText.voiceLimitLabel, UIText.voiceLimitHelp)
        }
        .pickerStyle(.menu)
    }

    @ViewBuilder
    private func modelStatus(_ language: Language) -> some View {
        if let progress = model.modelProgress[language] {
            HStack {
                ProgressView(value: progress).frame(width: 120)
                Text(String(format: "%.0f%%", progress * 100)).foregroundStyle(.secondary).monospacedDigit()
            }
        } else {
            switch model.installedModels[language] {
            case true?: Text(tr("已安装", "Installed")).foregroundStyle(.secondary)
            case false?: Button(tr("下载（只需一次）", "Download (once)")) { model.downloadModel(language) }
            case nil: ProgressView().controlSize(.small)
            }
        }
    }
}

extension SettingsModel {
    func setVoiceLimit(_ minutes: Int) {
        config.voiceLimitMinutes = Config.clampedVoiceLimit(minutes)
        save()
    }
}
