import AllInOneIMECore

extension SettingsModel {
    func save() {
        guard !quitting else { return }
        flushWords()
        store.save()
        if ownsQuestions, canSave, saveError == nil, !config.rememberQuestions { QuestionHistoryStore.switchSavedOff() }
        WeekStatsShared.keepOwnCommands()
    }

    func saveOnQuit() -> @Sendable () -> Void {
        quitting = true
        if store.persists, store.canSave { WeekStatsShared.keepOwnCommands(from: config) }
        return store.saveOnQuit(words: wordsEdited ? (wordsField, wordsShown) : nil)
    }
}
