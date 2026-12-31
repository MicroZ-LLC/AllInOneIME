import AllInOneIMECore
import AppKit
import os

@MainActor
enum LaunchWarmUp {
    private static var done = false
    private static let log = Logger(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "config")

    static func run() {
        guard !done else { return }
        done = true
        CandidatePanel.shared.prewarm()
        DispatchQueue.global(qos: .utility).async { NamedGlyphs.load() }
        ClaudeSessionMac.migrateGeminiCLIChoice()
        DispatchQueue.global(qos: .utility).async {
            do {
                if try Config.writeRewriteStyleMigration() { log.notice("rewrite styles moved into @improve's prompt") }
            } catch {
                log.error("rewrite styles not moved: \(String(describing: error), privacy: .public)")
            }
        }
        let config = LiveConfig.current
        AutocompleteSwitch.lookUp(config)
        HolidayCalendars.shared.follow()
        DispatchQueue.global(qos: .utility).async {
            let url = config.jargonURL
            let date = FileDate.followingLink(url.path)
            let jargon = date == nil ? [] : JargonLibrary.load(from: url)
            EnglishWordsEngine.Words.prepare(config, jargon: jargon)
            EnglishWordsEngine.Words.prepareLearning()
            DispatchQueue.main.async { LiveJargon.take(url: url, date: date, entries: jargon) }
        }
    }
}
