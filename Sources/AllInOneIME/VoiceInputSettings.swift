import AllInOneIMECore
import AppKit
import SwiftUI

/// Common → Typing's voice input (`Features.voiceInput`): its switch, held on fn or tapped with ⌃ (`ModifierRoles.mac`),
/// with what macOS itself does on fn said under it where it acts (`FnKeyAction.voiceAdvice`, while it's on); while it's
/// on, how long hands-free talking goes on in all (`Config.voiceLimitMinutes`, as the settings document has it:
/// SettingsSchema+Voice.swift); the speech models; the microphone.
struct VoiceInputRows: View {
    @ObservedObject var model: SettingsModel
    /// What macOS itself does on fn: read as the switch shows, and again each time a window of ours becomes key (the
    /// user may have changed it in System Settings meanwhile, as the note says to).
    @State private var fnKeyAction = FnKeyAction.nothing

    var body: some View {
        Toggle(isOn: $model.config.voiceInput) {
            let advice = model.config.voiceInput ? fnKeyAction.voiceAdvice() : nil
            titled(UIText.voiceInputLabel, [UIText.voiceInputHelp, advice].compactMap { $0 }.joined(separator: "\n"))
        }
        .onAppear { fnKeyAction = VoiceInput.fnKeyAction }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification).receive(on: RunLoop.main)) { _ in
            fnKeyAction = VoiceInput.fnKeyAction
        }
        if model.config.voiceInput { limitRow }
        if VoiceInput.isSupported, let ready = voiceReady {
            // Nothing to do: one quiet line for the three (owner, 0.7.8: three status rows read as settings to change),
            // a spinner on it while the models are still being looked at (no three rows that then fold into one).
            LabeledContent(tr("语音模型和麦克风", "Speech models and microphone")) {
                if ready { Text(tr("都已就绪", "Ready")).foregroundStyle(.secondary) } else { ProgressView().controlSize(.small) }
            }
        } else if VoiceInput.isSupported {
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
            if let error = model.voiceError { Text(error).foregroundStyle(.red) }
        } else {
            Text(tr("需要 macOS 26 或更新版本。", "Needs macOS 26 or later.")).font(.caption).foregroundStyle(.secondary)
        }
    }

    /// The microphone allowed and neither speech model missing or downloading: nothing to do, said in one line (true
    /// both installed, false one still being looked at); nil, a row each, with what to do (download, allow).
    private var voiceReady: Bool? {
        guard case .granted = model.microphone, model.voiceError == nil else { return nil }
        let installed = [Language.chinese, .english].map { model.modelProgress[$0] == nil ? model.installedModels[$0] : false }
        return installed.contains(false) ? nil : !installed.contains(nil)
    }

    /// How long hands-free talking goes on in all: the minutes offered, and one set by hand in the file among them.
    private var limitRow: some View {
        Picker(selection: Binding(get: { Config.clampedVoiceLimit(model.config.voiceLimitMinutes) }, set: { model.setVoiceLimit($0) })) {
            ForEach(model.config.voiceLimitChoices, id: \.self) { minutes in
                Text(UIText.voiceLimitChoice(minutes)).tag(minutes)
            }
        } label: {
            titled(UIText.voiceLimitLabel, UIText.voiceLimitHelp)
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
    /// How long hands-free talking goes on in all, picked (1…60 minutes), saved: the next recording has it.
    func setVoiceLimit(_ minutes: Int) {
        config.voiceLimitMinutes = Config.clampedVoiceLimit(minutes)
        save()
    }
}
