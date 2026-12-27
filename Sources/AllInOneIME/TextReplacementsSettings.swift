import AllInOneIMECore
import AppKit
import SwiftUI

struct TextReplacementsSection: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Section {
            Toggle(isOn: $model.config.textReplacements) {
                titled(Self.title, Self.note)
            }
            .onChange(of: model.config.textReplacements) { model.save() }
            .settingsRow(.textReplacements, shown: model.spot)
        } header: {
            SectionTitle(SettingsSpot.textReplacements.title, icon: CandidateView.Icon(symbol: "text.badge.plus", color: .systemIndigo))
        }
        .disabled(!model.canSave)
    }

    static var title: String { tr("显示 macOS 文本替换", "Show macOS Text Replacements") }
    static var note: String {
        tr(
            "输入的字母和“系统设置 > 键盘 > 文本替换”里的缩写一致时，把全文作为候选词",
            "When what you type matches a shortcut in System Settings > Keyboard > Text Replacements, its full text is a candidate")
    }
}

@MainActor
enum MacTextReplacements {
    static func read() -> [String: String] {
        NSSpellChecker.shared.userReplacementsDictionary
    }
}
