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

    @Test func p29_bothPrivacyPagesNameSettingsCommonAloneAsTheSwitchsPlace() throws {
        let english = try Self.autocompleteItem("docs/privacy.md", from: "- Autocomplete (off by default)").joined()
        let chinese = try Self.autocompleteItem("docs/zh-CN/privacy.md", from: "- 续写（默认关）").joined()
        #expect(english.contains("Settings → Common"))
        #expect(!english.contains("Settings → AI"), "the switch isn't on the AI page")
        #expect(chinese.range(of: #"设置 ?→ ?「?常用」?"#, options: .regularExpression) != nil, "the Chinese page doesn't say it")
        #expect(chinese.range(of: #"设置 ?→ ?「?AI」?"#, options: .regularExpression) == nil, "the switch isn't on the AI page")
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
        ("docs/privacy.md", "With Apple Intelligence or AllInOneIME Cloud picked"),
        ("docs/privacy.md", "never AllInOneIME Cloud)"),
        ("docs/zh-CN/privacy.md", "选的是 Apple Intelligence 或 AllInOneIME 云时"),
        ("docs/zh-CN/privacy.md", "从不发给 AllInOneIME 云"),
        ("docs/input.md", "Uses Apple Intelligence; set your own AI provider for faster suggestions"),
        ("docs/input.md", "a few minutes of pauses would use them up"),
        ("docs/zh-CN/input.md", "用的是 Apple Intelligence；设置自己的"),
        ("docs/zh-CN/input.md", "停顿几分钟就会用完"),
    ])
    func p29_theOldTextIsGone(file: String, words: String) throws {
        let document = try Self.document(file)
        #expect(!document.contains(words), "\(file) still says: \(words)")
    }

    @Test(arguments: [("CHANGELOG.md", "AllInOneIME Cloud", "stays on this Mac"), ("CHANGELOG.zh-CN.md", "AllInOneIME 云", "只在这台 Mac 上")])
    func r8_theReleasedNotesDoNotSayThatWithTheCloudAutocompleteStaysOnThisMac(file: String, cloud: String, stays: String) throws {
        let entries = ReleaseNotes.entries(try ReleaseNotes.section("0.7.9", of: file, root: AuditCSource.root))
        for entry in entries.map(Self.spaced) {
            for sentence in Self.sentences(entry) where sentence.contains(stays) {
                #expect(!sentence.contains(cloud) || !(sentence.contains("utocomplete") || sentence.contains("续写")), "\(sentence)")
            }
        }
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

    @Test(arguments: AutocompleteChatSpecTexts.changes)
    func p29_theChangeNoteOrTheReleasedChangelogSaysIt(change: AutocompleteChatSpecTexts.Change) throws {
        let root = AuditCSource.root
        if let note = ReleaseNotes.pending(change.note, root: root) {
            #expect(Self.spaced(note).contains(Self.spaced(change.words)), "\(change) doesn't say: \(change.words)")
            return
        }
        let squash = MagicKeyRoundEightDocsAcceptanceTests.squash
        let entries = ReleaseNotes.entries(try ReleaseNotes.section("0.7.9", of: change.changelog, root: root))
        let entry = try #require(entries.first { squash($0).hasPrefix(squash(change.released.start)) },
                                 "\(change.changelog), 0.7.9: no entry starts with: \(change.released.start)")
        let sentences = Self.sentences(Self.spaced(entry)).map(squash)
        for fact in change.released.facts {
            let said = sentences.contains { sentence in fact.allSatisfy { sentence.contains(squash($0)) } }
            #expect(said, "\(change.changelog), 0.7.9: no sentence of the entry says all of \(fact): \(entry)")
        }
    }
}
