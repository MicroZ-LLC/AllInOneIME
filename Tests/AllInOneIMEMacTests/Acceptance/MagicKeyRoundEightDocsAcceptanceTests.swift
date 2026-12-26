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
        for part in ["Press a symbol or a key combination…", "so the magic key doesn't work"] {
            #expect(text.contains(part), "docs/settings.md does not say \"\(part)\"")
        }
        #expect(text.contains("Raycast may use ⌥␣"), "the taken example is gone")
        #expect(text.contains("⌃A edits text and controls terminals."), "the ⌃ letter reason is missing")
        #expect(!text.contains("used in text fields and terminals"))
    }

    @Test func theChineseSettingsPageNamesTheNewTexts() throws {
        let text = try Self.flat("docs/zh-CN/settings.md")
        for part in ["按一个符号或组合键…", "魔法键现在不能用", "⌃A 是文本编辑和终端的快捷键。"] {
            #expect(text.contains(part), "docs/zh-CN/settings.md does not say \"\(part)\"")
        }
        #expect(!text.contains("在文本框和终端里有用"))
    }

    static let takeoverPages: [(path: String, words: [String])] = [
        ("docs/settings.md", ["Use anyway", "text field", "Accessibility"]),
        ("docs/commands.md", ["Use anyway", "text field", "Accessibility"]),
        ("docs/zh-CN/settings.md", ["仍然使用", "文本框", "辅助功能"]),
        ("docs/zh-CN/commands.md", ["仍然使用", "文本框", "辅助功能"]),
        ("CHANGELOG.md", ["Use anyway", "text field", "Accessibility"]),
        ("CHANGELOG.zh-CN.md", ["仍然使用", "文本框", "辅助功能"]),
    ]

    static func notes(_ changelog: String) throws -> String {
        try ReleaseNotes.text(fragment: "magic-chord.md", version: "0.7.9", changelog: changelog, root: MagicKeyDocsAcceptanceTests.root)
    }

    static func text(_ path: String) throws -> String {
        try path.hasPrefix("CHANGELOG") ? notes(path) : MagicKeyDocsAcceptanceTests.read(path)
    }

    static func paragraphs(_ path: String) throws -> [String] {
        let text = try text(path)
        return (path.hasPrefix("CHANGELOG") ? ReleaseNotes.entries(text) : text.components(separatedBy: "\n\n")).map(squash)
    }

    static func squash(_ text: String) -> String { text.components(separatedBy: .whitespacesAndNewlines).joined() }

    @Test func thePagesOfferUseAnywayForAnAppsCombinationInTextFieldsWithAccessibility() throws {
        for page in Self.takeoverPages {
            let words = page.words.map(Self.squash)
            let found = try Self.paragraphs(page.path).contains { paragraph in words.allSatisfy { paragraph.contains($0) } }
            #expect(found, "\(page.path): no paragraph says all of \(page.words)")
        }
    }

    @Test func noPageSaysAnAppsCombinationIsOnlyChangedInThatApp() throws {
        let old = ["Change it there", "you change it in that app", "changed in that app", "offered for a macOS shortcut only",
                   "请在该 App", "到那个 App 里改", "仍然使用**」只给", "占用的只给「换一个」"]
        for path in Set(Self.takeoverPages.map(\.path)) {
            let text = Self.squash(try Self.text(path))
            for part in old { #expect(!text.contains(Self.squash(part)), "\(path) still says \(part)") }
        }
    }

    @Test func thePagesStillSayAMacOSShortcutIsTurnedOff() throws {
        for path in ["docs/settings.md", "docs/commands.md", "CHANGELOG.md"] {
            let text = try Self.text(path).split(whereSeparator: \.isWhitespace).joined(separator: " ")
            let anyway = Self.clauses(text, containing: "Use anyway", boundaries: Self.englishBoundaries)
            #expect(anyway.contains { $0.contains("macOS") }, "\(path): no sentence ties Use anyway to a macOS shortcut: \(anyway)")
        }
        #expect(try Self.flat("docs/settings.md").contains("Pick another"), "Pick another is not named")
    }

    @Test func theRecommendedChipIsNoLongerDescribedAsHiddenOnTheSavedCombinationAlone() throws {
        let english = try Self.flat("docs/settings.md")
        #expect(english.contains("**Recommended**"), "the chip is not named")
        #expect(!english.contains("it is hidden once ⌥␣ is the saved combination"), "the old condition is still the only one")
        let chinese = try Self.flat("docs/zh-CN/settings.md")
        #expect(!chinese.contains("已经存的就是 ⌥␣ 时它不显示"), "the old condition is still the only one")
    }

    @Test func theChinesePageNestsQuotesWithDoubleCornerBrackets() throws {
        let text = try Self.flat("docs/zh-CN/settings.md")
        #expect(text.range(of: "「[^」]*「", options: .regularExpression) == nil, "a 「…」 nested inside a 「…」")
        #expect(text.contains("『") && text.contains("』"), "no 『』 inside 「」")
    }
}
