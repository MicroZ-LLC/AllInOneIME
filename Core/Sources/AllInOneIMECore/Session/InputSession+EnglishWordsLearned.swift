import Foundation

extension InputSession {
    /// `typed` offered in this field at once, kept for every field (`SessionServices.learnEnglishWord`). While the
    /// settings are only the defaults (their file doesn't parse, `SuggestionsServices.settingsValid`), neither: held with
    /// its app (`SessionServices.englishWordsHeld`) until the user's are read again (`learnHeldEnglishWords`). Whether
    /// it was learned now.
    func learned(_ typed: String, _ englishWords: EnglishWordsEngine) -> Bool {
        guard services.suggestions.settingsValid() else {
            services.englishWordsHeld.hold(typed, in: app)
            log.notice("held an English word until the settings parse (\(typed.count) letters)")
            return false
        }
        englishWords.words.append(typed)
        services.learnEnglishWord(typed)
        return true
    }

    /// The words held while the settings were only the defaults (`learned`), now that the user's are read (`config`):
    /// learned if they allow it in the app each was typed in (`EnglishWords.allows`), else forgotten. Kept held where
    /// there are no English words to tell them by.
    func learnHeldEnglishWords(_ config: Config) {
        guard let englishWords, !services.englishWordsHeld.isEmpty else { return }
        for (typed, app) in services.englishWordsHeld.take()
        where EnglishWords.allows(typed, in: app, config: config, known: englishWords.keys,
                                  dictionary: englishWords.dictionary, removed: englishWords.removedKeys) {
            guard learned(typed, englishWords) else { continue }
            log.notice("learned an English word held while the settings didn't parse (\(typed.count) letters)")
        }
    }
}
