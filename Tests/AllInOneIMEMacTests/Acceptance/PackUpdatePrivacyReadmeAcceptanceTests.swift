import Foundation
import Testing

private enum PrivacyReadme {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    struct Language {
        let file: String
        let heading: String
        let switchLabel: String
        let pack: [String]
        let download: [String]
        let unasked: [String]
    }

    static let english = Language(file: "README.md", heading: "## Privacy", switchLabel: "Check for updates automatically",
                                  pack: ["language pack", "chinese pack"], download: ["download"],
                                  unasked: ["automatic", "by itself", "without"])
    static let chinese = Language(file: "README.zh-CN.md", heading: "## 隐私", switchLabel: "自动检查更新",
                                  pack: ["语言包", "中文包"], download: ["下载"], unasked: ["自动", "不用你", "无需"])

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
    @Test func theEnglishPrivacySectionSaysWhatThePackUpdateSends() throws {
        let lacking = try PrivacyReadme.lacking(PrivacyReadme.english)
        #expect(lacking.isEmpty, "\(lacking.joined(separator: "\n"))")
    }

    @Test func theChinesePrivacySectionSaysWhatThePackUpdateSends() throws {
        let lacking = try PrivacyReadme.lacking(PrivacyReadme.chinese)
        #expect(lacking.isEmpty, "\(lacking.joined(separator: "\n"))")
    }
}
