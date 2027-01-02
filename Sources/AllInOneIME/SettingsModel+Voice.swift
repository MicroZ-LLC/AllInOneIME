import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

extension SettingsModel {
    func refreshVoice() {
        guard Features.voiceInput else { return }
        microphone = VoiceInput.microphoneAccess
        for language in VoiceInput.downloads.keys where modelProgress[language] == nil { downloadModel(language) }
        Task { [weak self, chinese = config.typedChinese] in
            for language in [Language.chinese, .english] {
                let installed = await VoiceInput.isModelInstalled(language, chinese: chinese)
                self?.installedModels[language] = installed
            }
        }
    }

    func downloadModel(_ language: Language) {
        voiceError = nil
        modelProgress[language] = 0
        VoiceInput.startDownload(language, chinese: config.typedChinese, progress: { [weak self] in self?.modelProgress[language] = $0 }) { [weak self] error in
            self?.modelProgress[language] = nil
            if let error { self?.voiceError = tr("下载失败：", "Download failed: ") + UIText.describe(error) }
            self?.refreshVoice()
        }
    }

    func microphoneAction() {
        switch microphone {
        case .notDetermined:
            Task { [weak self] in
                _ = await VoiceInput.requestMicrophoneAccess()
                self?.microphone = VoiceInput.microphoneAccess
            }
        case .denied:
            NSWorkspace.shared.openWithoutWaiting(VoiceInput.microphoneSettingsURL)
        case .granted:
            break
        }
    }
}
