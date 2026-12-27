import AllInOneIMECore
import SwiftUI

extension SettingsModel {
    func setRememberQuestions(_ on: Bool) {
        store.setRememberQuestions(on)
        if on, ownsQuestions { QuestionHistoryStore.rememberTurnedOn() }
    }

    var ownsQuestions: Bool { persists && configURL == Config.defaultURL }
}

struct RecentQuestionsRow: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        HStack {
            Text(status)
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button(tr("忘掉（\(model.recentQuestions)）", "Forget (\(model.recentQuestions))")) { model.clearRecentQuestions() }
                .disabled(model.recentQuestions == 0)
        }
    }

    private var status: String {
        if model.forgettingQuestions {
            return QuestionHistoryStore.deleteFailed
                ? tr(
                    "保存的问题没能删掉。它们不再显示，也不再同步；AllInOneIME 下次启动时会再删。",
                    "The saved questions couldn't be deleted. They're no longer shown or synced, and are deleted the next time AllInOneIME starts."
                )
                : tr("正在删除保存的问题…", "Deleting the saved questions…")
        }
        return model.recentQuestions == 0
            ? tr("没有保存的问题。", "No questions saved.")
            : model.recentQuestions == 1
                ? tr("保存了 1 个问题。", "1 saved question.")
                : tr("保存了 \(model.recentQuestions) 个问题。", "\(model.recentQuestions) saved questions.")
    }
}
