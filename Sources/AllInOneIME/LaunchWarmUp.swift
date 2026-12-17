import AllInOneIMECore
import AppKit
import os

/// What the first key and the first panel after launch would wait for, made ready once librime is (or a moment after
/// launch without it): the English words put among pinyin's candidates, the jargon list's terms with them, made off the
/// main thread (`EnglishWordsEngine.Words.prepare`; the first text field made them on the main thread, 36 ms), the word
/// list a word learned in English is checked against opened there too (`prepareLearning`: 2.4 MB, mapped), and the
/// candidate panel's window and glass, shown once, unseen (`CandidatePanel.prewarm`); a config that chose Gemini CLI's
/// session moved to Antigravity's (`ClaudeSessionMac.migrateGeminiCLIChoice`); with a CLI chosen, the fast fallback
/// autocomplete would ask, looked up off the main thread (`AutocompleteSwitch.lookUp`); an earlier version's rewrite
/// styles moved into `@improve`'s prompt, once, off the main thread (`Config.writeRewriteStyleMigration`: the config
/// as loaded has that prompt already). Not the spell checker the Mac's
/// Text Replacements are read from: the first composition that reads them makes it, only while their switch is on
/// (`MacTextReplacements.read`). Nothing is sent or shown. Once a launch; main thread only.
@MainActor
enum LaunchWarmUp {
    private static var done = false
    private static let log = Logger(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "config")

    static func run() {
        guard !done else { return }
        done = true
        CandidatePanel.shared.prewarm()
        ClaudeSessionMac.migrateGeminiCLIChoice()
        DispatchQueue.global(qos: .utility).async {
            do {
                if try Config.writeRewriteStyleMigration() { log.notice("rewrite styles moved into @improve's prompt") }
            } catch {
                log.error("rewrite styles not moved: \(String(describing: error), privacy: .public)")
            }
        }
        let config = LiveConfig.current
        AutocompleteSwitch.lookUp(config)  // with a CLI chosen, what autocomplete asks, for the input menu's switch
        DispatchQueue.global(qos: .utility).async {
            let url = config.jargonURL
            let date = FileDate.own(url.path)
            let jargon = date == nil ? [] : JargonLibrary.load(from: url)
            EnglishWordsEngine.Words.prepare(config, jargon: jargon)
            EnglishWordsEngine.Words.prepareLearning()  // the word list a first word learned looks up, read here
            DispatchQueue.main.async { LiveJargon.take(url: url, date: date, entries: jargon) }
        }
    }
}
