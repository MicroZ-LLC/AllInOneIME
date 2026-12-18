import AllInOneIMECore
import SwiftUI

extension SettingsModel {
    /// "Remember recent questions" switched in the window: off deletes the ones kept (on this Mac only: no Clear for the
    /// other Macs), for good (`QuestionHistoryStore.forget`). Only from the switch: a config read again with it off (the
    /// Assistant turned it off, and may still undo that; another Mac's, through iCloud) keeps them. On again while that
    /// forget isn't done: what it forgets stays forgotten, and Remember stays on, also at the next launch, with the
    /// questions asked from then on (`QuestionHistoryStore.rememberTurnedOn`, before the window's save).
    func setRememberQuestions(_ on: Bool) {
        store.setRememberQuestions(on)
        if on, ownsQuestions { QuestionHistoryStore.rememberTurnedOn() }
    }

    /// Whether these are the input method's own settings (its config file, saved): the questions' forget, its record and
    /// the sync's part are theirs. A preview's, or another file's, switch only clears the list.
    var ownsQuestions: Bool { persists && configURL == Config.defaultURL }
}

/// Settings → AI → AI Commands, under "Remember recent questions": how many questions are kept, with Forget (N) (a Clear
/// for every Mac syncing them). While the switch's forget isn't confirmed (`SettingsModel.forgettingQuestions`), that it
/// is under way, or that its delete failed and is tried again at the next launch, in place of the count: never "No
/// questions saved." before they're gone.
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
                ? tr("保存的问题没能删掉。它们不再显示，也不再同步；AllInOneIME 下次启动时会再删。",
                     "The saved questions couldn't be deleted. They're no longer shown or synced, and are deleted the next time AllInOneIME starts.")
                : tr("正在删除保存的问题…", "Deleting the saved questions…")
        }
        return model.recentQuestions == 0 ? tr("没有保存的问题。", "No questions saved.")
            : model.recentQuestions == 1 ? tr("保存了 1 个问题。", "1 saved question.")
            : tr("保存了 \(model.recentQuestions) 个问题。", "\(model.recentQuestions) saved questions.")
    }
}
