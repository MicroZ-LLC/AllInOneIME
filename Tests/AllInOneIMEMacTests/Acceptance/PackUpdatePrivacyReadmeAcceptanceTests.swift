import Foundation
import Testing

// Independent acceptance contract for "the READMEs' Privacy sections say what the automatic pack update sends"
// (AllInOneIME 0.7.7, the review of 0.7.7/gpl-out-of-app, its blocker B3; AGENTS.md rule 4: "a new kind of data going
// out, or a new place it goes, updates that section in both READMEs"), written from the review's text by a separate
// agent; the implementer doesn't edit it (AGENTS.md rule 11).
//
// The review: since 0.7.7, about 30 seconds after the app starts and on every update check, the app asks, with no user
// action, for the signed index of the language packs (https://languages.allinoneime.com/packs.json and its .sig) and,
// when it offers a newer Chinese pack, downloads it (from the GitHub release the index points at). Both READMEs' Privacy
// sections (README.md's "## Privacy", README.zh-CN.md's "## 隐私") must say where it goes, when, and which switch turns it
// off: "Check for updates automatically" (「自动检查更新」, `Config.checkForUpdates`), the one switch the update uses.
//
// Assumed beyond the review's words: it is said in one item (a "- " bullet) of the section, so that the switch named is
// this download's: that item names the index (its host and packs.json), says the pack is downloaded by itself (in
// English "automatic…", "by itself" or "without …"; in Chinese 自动, not counting the switch's own name), from GitHub,
// and names the switch by the label Settings shows.

private enum PrivacyReadme {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    struct Language {
        let file: String
        let heading: String
        /// The switch's label as Settings shows it (`SettingsSchema`: tr("自动检查更新", "Check for updates automatically")).
        let switchLabel: String
        /// Words for a language pack.
        let pack: [String]
        let download: [String]
        /// Words for "with no action of the user's".
        let unasked: [String]
    }

    static let english = Language(file: "README.md", heading: "## Privacy", switchLabel: "Check for updates automatically",
                                  pack: ["language pack", "chinese pack"], download: ["download"],
                                  unasked: ["automatic", "by itself", "without"])
    static let chinese = Language(file: "README.zh-CN.md", heading: "## 隐私", switchLabel: "自动检查更新",
                                  pack: ["语言包", "中文包"], download: ["下载"], unasked: ["自动", "不用你", "无需"])

    /// The section under `heading` (to the next "## "), its items: each "- " line with the lines that continue it.
    static func items(_ language: Language) throws -> [String] {
        let text = try String(contentsOf: root.appendingPathComponent(language.file), encoding: .utf8)
        let lines = text.components(separatedBy: "\n")
        let start = try #require(lines.firstIndex { $0.trimmingCharacters(in: .whitespaces) == language.heading },
                                 "\(language.file) has no \(language.heading) section")
        var items: [String] = []
        for line in lines[(start + 1)...] {
            if line.hasPrefix("## ") { break }
            if line.hasPrefix("- ") {
                items.append(line)
            } else if !items.isEmpty, !line.trimmingCharacters(in: .whitespaces).isEmpty {
                items[items.count - 1] += " " + line.trimmingCharacters(in: .whitespaces)
            }
        }
        return items
    }

    static func says(_ item: String, any words: [String]) -> Bool {
        let lower = item.lowercased()
        return words.contains { lower.contains($0.lowercased()) }
    }

    /// What the item about the pack index lacks: nothing when it says it all.
    static func lacking(_ language: Language) throws -> [String] {
        let items = try items(language)
        guard let item = items.first(where: { $0.contains("packs.json") }) else {
            return ["no item of \(language.heading) names the pack index (packs.json)"]
        }
        var lacking: [String] = []
        if !item.contains("languages.allinoneime.com") { lacking.append("the index's host (languages.allinoneime.com)") }
        if !says(item, any: language.pack) { lacking.append("that it is about the language pack (\(language.pack.joined(separator: " / ")))") }
        if !says(item, any: language.download) { lacking.append("that the pack is downloaded (\(language.download.joined(separator: " / ")))") }
        let withoutTheSwitch = item.replacingOccurrences(of: language.switchLabel, with: "", options: .caseInsensitive)
        if !says(withoutTheSwitch, any: language.unasked) {
            lacking.append("that it happens by itself, with no action of the user's (\(language.unasked.joined(separator: " / ")))")
        }
        if !item.contains("GitHub") { lacking.append("where the pack comes from (the GitHub release)") }
        if !item.localizedCaseInsensitiveContains(language.switchLabel) { lacking.append("the switch that turns it off (\(language.switchLabel))") }
        return lacking.map { "\(language.file): \($0); the item: \(item.prefix(600))" }
    }
}

@Suite("The READMEs' Privacy sections and the automatic pack update")
struct PackUpdatePrivacyReadmeAcceptanceTests {
    /// README.md's "## Privacy" has an item naming https://languages.allinoneime.com/packs.json, saying the language pack
    /// is downloaded by itself from GitHub, and that "Check for updates automatically" turns it off.
    @Test func theEnglishPrivacySectionSaysWhatThePackUpdateSends() throws {
        let lacking = try PrivacyReadme.lacking(PrivacyReadme.english)
        #expect(lacking.isEmpty, "\(lacking.joined(separator: "\n"))")
    }

    /// README.zh-CN.md's "## 隐私" says the same: packs.json on languages.allinoneime.com, the pack downloaded by itself
    /// (自动) from GitHub, and 「自动检查更新」 turning it off.
    @Test func theChinesePrivacySectionSaysWhatThePackUpdateSends() throws {
        let lacking = try PrivacyReadme.lacking(PrivacyReadme.chinese)
        #expect(lacking.isEmpty, "\(lacking.joined(separator: "\n"))")
    }
}
