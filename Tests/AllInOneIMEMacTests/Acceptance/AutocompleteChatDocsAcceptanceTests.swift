import Foundation
import Testing

struct AutocompleteChatDocsAcceptanceTests {
    typealias Texts = AutocompleteChatSpecTexts

    static func spaced(_ text: some StringProtocol) -> String { text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    static func document(_ file: String) throws -> String {
        spaced(try String(contentsOf: AuditCSource.root.appendingPathComponent(file), encoding: .utf8))
    }

    static func sentences(_ text: String) -> [String] {
        var sentences: [String] = [], current = ""
        let characters = Array(text)
        for (index, character) in characters.enumerated() {
            current.append(character)
            let next = index + 1 < characters.count ? characters[index + 1] : " "
            guard "。；".contains(character) || ".;".contains(character) && next == " " else { continue }
            sentences.append(current)
            current = ""
        }
        return (sentences + [current]).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .;。；")) }.filter { !$0.isEmpty }
    }

    @Test(arguments: AutocompleteChatSpecTexts.privacyItem)
    func p29_thePrivacyPageSaysEachSentenceOfTheAutocompleteItem(text: AutocompleteChatSpecTexts.Text) throws {
        let document = try Self.document(text.file)
        for sentence in Self.sentences(text.words) {
            #expect(document.contains(Self.spaced(sentence)), "\(text) doesn't say: \(sentence)")
        }
    }

    @Test(arguments: AutocompleteChatSpecTexts.others)
    func p29_eachOtherPageSaysItsText(text: AutocompleteChatSpecTexts.Text) throws {
        #expect(try Self.document(text.file).contains(Self.spaced(text.words)), "\(text) doesn't say: \(text.words)")
    }

    static func autocompleteItem(_ file: String, from start: String) throws -> [String] {
        let lines = try String(contentsOf: AuditCSource.root.appendingPathComponent(file), encoding: .utf8).components(separatedBy: "\n")
        let first = try #require(lines.firstIndex { $0.hasPrefix(start) }, "\(file): no \(start)")
        return Array(lines[(first + 1)...].prefix { $0.hasPrefix("  ") })
    }

    @Test func p29_bothPrivacyPagesNameSettingsAIWhereItSaysWhatAutocompleteSends() throws {
        let english = try Self.autocompleteItem("docs/privacy.md", from: "- Autocomplete (off by default)").joined()
        let chinese = try Self.autocompleteItem("docs/zh-CN/privacy.md", from: "- 续写（默认关）").joined()
        #expect(english.contains("Settings → AI"))
        #expect(chinese.range(of: #"设置 ?→ ?「?AI」?"#, options: .regularExpression) != nil, "the Chinese page doesn't say it")
    }

    @Test func p29_bothPrivacyPagesSayThatAShortcutOnlyTheAppSeesSendsNothing() throws {
        let english = try Self.autocompleteItem("docs/privacy.md", from: "- Autocomplete (off by default)").joined()
        let chinese = try Self.autocompleteItem("docs/zh-CN/privacy.md", from: "- 续写（默认关）").joined()
        #expect(english.contains("a shortcut that only the app sees"))
        #expect(chinese.contains("快捷键"), "the Chinese page doesn't say it")
    }

    @Test(arguments: [
        ("Resources/user-guide.md", "the app's own documentation, never your settings or keys"),
        ("Resources/user-guide.md", "App 自己的说明，不含你的设置或密钥"),
        ("docs/input.md", "Each pause sends the caret's line and up to 200 characters"),
        ("docs/privacy.md", "Each pause sends the caret's line and up to 200 characters"),
        ("docs/zh-CN/input.md", "每次停顿会把光标所在行和它前面同一语言的最多 200 字"),
        ("docs/zh-CN/privacy.md", "每次停顿会把光标所在行和它前面同一语言的最多 200 字"),
    ])
    func p29_theOldTextIsGone(file: String, words: String) throws {
        let document = try Self.document(file)
        #expect(!document.contains(words), "\(file) still says: \(words)")
    }

    @Test func p29_eachSectionOfTheUserGuideHasAtMost1000Characters() throws {
        let guide = try String(contentsOf: AuditCSource.root.appendingPathComponent("Resources/user-guide.md"), encoding: .utf8)
        let sections = guide.components(separatedBy: "\n## ").dropFirst()
        #expect(sections.count >= 20)
        for section in sections {
            let text = ("## " + section).trimmingCharacters(in: .whitespacesAndNewlines)
            #expect(text.count <= 1000, "\(text.prefix(40)): \(text.count)")
        }
    }

    @Test(arguments: [("autocomplete-messages", "section: Added", "guide: features/autocomplete, features/privacy"),
                      ("autocomplete-click", "section: Changed", "guide: none")])
    func p29_theChangeNotesSayTheirSectionAndTheirPages(name: String, section: String, guide: String) throws {
        let note = try String(contentsOf: AuditCSource.root.appendingPathComponent("changes/\(name).md"), encoding: .utf8)
        #expect(note.hasPrefix("---\n\(section)\n\(guide)\n---\n"), "\(note.prefix(120))")
    }
}
