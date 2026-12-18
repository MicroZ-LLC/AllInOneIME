import AllInOneIMECore

extension SettingsModel {
    /// Writes the settings changed in the window since the file was read or last written here, and only those
    /// (`SettingsStore.save`), Words to hide typed in without ⏎ too (`flushWords`). Nothing is written when nothing
    /// changed. The window then shows the file as it now is; a command of the user's deleted or renamed keeps no name in
    /// this week's stats from then on (`WeekStatsShared.keepOwnCommands`). "Remember recent questions" in the file off now:
    /// a forget of the questions under way may be done (`QuestionHistoryStore.switchSavedOff`).
    func save() {
        guard !quitting else { return }
        flushWords()
        store.save()
        if ownsQuestions, canSave, saveError == nil, !config.rememberQuestions { QuestionHistoryStore.switchSavedOff() }
        WeekStatsShared.keepOwnCommands()
    }

    /// AppKit closes the window after the reply to terminate. Its close and focus callbacks must not save again.
    func saveOnQuit() -> @Sendable () -> Void {
        quitting = true
        if store.persists, store.canSave { WeekStatsShared.keepOwnCommands(from: config) }
        return store.saveOnQuit(words: wordsEdited ? (wordsField, wordsShown) : nil)
    }
}
