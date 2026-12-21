import Foundation
import Testing

struct MagicKeyRoundEightDocsAcceptanceTests {
    static func flat(_ path: String) throws -> String {
        try MagicKeyDocsAcceptanceTests.read(path).components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }

    static let englishBoundaries = [". ", "; ", "? ", "! "]
    static let chineseBoundaries = ["。", "；", "; "]

    static func clauses(_ text: String, containing part: String, boundaries: [String]) -> [String] {
        let text = text.replacingOccurrences(of: "。」", with: "」")
        var found: [String] = []
        var from = text.startIndex
        while let range = text.range(of: part, range: from..<text.endIndex) {
            let start = boundaries.compactMap { text.range(of: $0, options: .backwards, range: text.startIndex..<range.lowerBound)?.upperBound }.max()
            let end = boundaries.compactMap { text.range(of: $0, range: range.upperBound..<text.endIndex)?.lowerBound }.min()
            found.append(String(text[(start ?? text.startIndex)..<(end ?? text.endIndex)]))
            from = range.upperBound
        }
        return found
    }

    @Test func theEnglishSettingsPageNamesTheNewTexts() throws {
        let text = try Self.flat("docs/settings.md")
        for part in ["Press a key combination…", "Press Esc to cancel.", "At line start, ~ still works.", "so the magic key doesn't work"] {
            #expect(text.contains(part), "docs/settings.md does not say \"\(part)\"")
        }
        #expect(text.contains("Raycast uses ⌥␣"), "the taken example is gone")
        #expect(text.contains("⌃A edits text and controls terminals."), "the ⌃ letter reason is missing")
        #expect(!text.contains("used in text fields and terminals"))
    }

    @Test func theChineseSettingsPageNamesTheNewTexts() throws {
        let text = try Self.flat("docs/zh-CN/settings.md")
        for part in ["请按组合键…", "按 Esc 取消。", "行首打 ~ 仍可用。", "魔法键现在不能用", "⌃A 用于编辑文本和终端。"] {
            #expect(text.contains(part), "docs/zh-CN/settings.md does not say \"\(part)\"")
        }
        #expect(!text.contains("在文本框和终端里有用"))
    }

    @Test func noPageOffersUseAnywayForAnAppsCombination() throws {
        let english = ["docs/settings.md", "docs/commands.md", "changes/magic-chord.md"]
        for path in english {
            let text = try Self.flat(path)
            for sentence in Self.clauses(text, containing: "Use anyway", boundaries: Self.englishBoundaries) {
                #expect(!sentence.contains("Raycast") && !sentence.contains("Alfred"), "\(path): \(sentence)")
            }
        }
        for path in ["docs/zh-CN/settings.md", "docs/zh-CN/commands.md"] {
            let text = try Self.flat(path)
            for sentence in Self.clauses(text, containing: "仍然使用", boundaries: Self.chineseBoundaries) {
                #expect(!sentence.contains("Raycast") && !sentence.contains("Alfred"), "\(path): \(sentence)")
            }
        }
    }

    @Test func thePagesSayUseAnywayIsForAMacOSShortcutAndAnAppsIsChangedInThatApp() throws {
        let settings = try Self.flat("docs/settings.md")
        let anyway = Self.clauses(settings, containing: "Use anyway", boundaries: Self.englishBoundaries)
        #expect(anyway.contains { $0.contains("macOS") }, "no sentence ties Use anyway to a macOS shortcut: \(anyway)")
        #expect(settings.contains("Pick another"), "Pick another is not named")
        let commands = try Self.flat("docs/commands.md")
        #expect(Self.clauses(commands, containing: "Use anyway", boundaries: Self.englishBoundaries).contains { $0.contains("macOS") })
        let changes = try Self.flat("changes/magic-chord.md")
        #expect(Self.clauses(changes, containing: "Use anyway", boundaries: Self.englishBoundaries).contains { $0.contains("macOS") })
    }

    @Test func theRecommendedChipIsNoLongerDescribedAsHiddenOnTheSavedCombinationAlone() throws {
        let english = try Self.flat("docs/settings.md")
        #expect(english.contains("**Recommended**") && english.contains("Try ⌥␣."), "the chip and the hint are not both named")
        #expect(!english.contains("it is hidden once ⌥␣ is the saved combination"), "the old condition is still the only one")
        let chinese = try Self.flat("docs/zh-CN/settings.md")
        #expect(chinese.contains("试试 ⌥␣。"))
        #expect(!chinese.contains("已经存的就是 ⌥␣ 时它不显示"), "the old condition is still the only one")
    }

    @Test func theTryHintNamesTheSameConditionsAsTheChip() throws {
        let english = try Self.flat("docs/settings.md")
        let start = try #require(english.range(of: "\"Try ⌥␣.\" only when"), "no Try hint sentence")
        let parenthetical = String(english[start.lowerBound...].prefix(260))
        #expect(parenthetical.contains("or the one in the field"), "\(parenthetical)")
    }

    @Test func theChinesePageNestsQuotesWithDoubleCornerBrackets() throws {
        let text = try Self.flat("docs/zh-CN/settings.md")
        #expect(text.range(of: "「[^」]*「", options: .regularExpression) == nil, "a 「…」 nested inside a 「…」")
        #expect(text.contains("『") && text.contains("』"), "no 『』 inside 「」")
    }
}
