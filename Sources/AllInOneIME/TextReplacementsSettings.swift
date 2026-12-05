import AllInOneIMECore
import AppKit
import SwiftUI

/// Settings → Input and keys → under Chinese: whether the Mac's Text Replacements (System Settings > Keyboard > Text
/// Replacements) are among the candidates while Chinese is typed (`Config.textReplacements`, `TextReplacementsEngine`,
/// #249), on by default; saved as it changes. Off for one whose shortcut is a syllable they type, whose phrase would move
/// the second candidate. A row of the search's own (`SettingsSpot.textReplacements`, 0.7.7), shown with Chinese as the
/// section is.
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
        tr("输入的字母和“系统设置 > 键盘 > 文本替换”里的缩写一致时，把全文作为候选词",
           "When what you type matches a shortcut in System Settings > Keyboard > Text Replacements, its full text is a candidate")
    }
}

/// The Mac's Text Replacements as the session reads them (`SessionServices.textReplacements`): NSSpellChecker's, a copy
/// in memory, read as a composition starts (about a microsecond); never logged or kept anywhere. Main thread only.
@MainActor
enum MacTextReplacements {
    /// Shortcut to phrase. The spell checker is made by the first read (about 25 ms, once), never at launch: the session
    /// reads only while the switch is on (`Config.textReplacements`), so with it off none is ever made, and turned on
    /// later the next composition makes it, with no restart.
    static func read() -> [String: String] {
        NSSpellChecker.shared.userReplacementsDictionary
    }
}
