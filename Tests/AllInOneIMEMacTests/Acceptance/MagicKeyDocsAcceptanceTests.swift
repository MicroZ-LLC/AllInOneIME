import Foundation
import Testing

struct MagicKeyDocsAcceptanceTests {
    static let root = Cleanup079MacText.repository

    static func read(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    static func markdownFiles() throws -> [String] {
        var paths = ["README.md", "README.zh-CN.md"]
        for directory in ["docs", "docs/zh-CN"] {
            let names = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent(directory).path)
            paths += names.filter { $0.hasSuffix(".md") }.sorted().map { directory + "/" + $0 }
        }
        return paths
    }

    static func lines(_ text: String, containing part: String) -> [String] {
        text.components(separatedBy: "\n").filter { $0.contains(part) }
    }

    @Test func noDocSaysTheOldButtonNames() throws {
        let files = try Self.markdownFiles()
        #expect(files.count >= 20, "\(files.count) files")
        for path in files {
            let text = try Self.read(path)
            #expect(!text.contains("Use it anyway"), "\(path) still says Use it anyway")
            #expect(!text.contains("**Try another**"), "\(path) still says **Try another**")
        }
    }

    @Test func theCommandsPageNamesUseAnywayAndTheOpenBoxChords() throws {
        let commands = try Self.read("docs/commands.md")
        let paragraph = try #require(Self.lines(commands, containing: "plus one key").first { $0.contains("⌘ ⌥ ⌃ ⇧") }, "no key combination line")
        #expect(paragraph.contains("such as ⌥␣"), "\(paragraph)")
        #expect(!paragraph.contains("⌥Space"), "\(paragraph)")
        #expect(commands.contains("**Use anyway**"))
        #expect(commands.contains("⌘␣ is Spotlight's"))
        #expect(!commands.contains("⌘Space is Spotlight's"))
    }

    @Test func theChineseCommandsPageNamesTheOpenBoxChords() throws {
        let commands = try Self.read("docs/zh-CN/commands.md")
        let line = try #require(Self.lines(commands, containing: "组合键").first { $0.contains("⌘ ⌥ ⌃ ⇧") }, "no key combination line")
        #expect(line.contains("如 ⌥␣"), "\(line)")
        #expect(line.contains("⌘␣归聚焦") || line.contains("⌘␣ 归聚焦"), "\(line)")
        #expect(!line.contains("⌥空格") && !line.contains("⌘空格"), "\(line)")
    }

    @Test func theReadmesNameTheChordWithTheOpenBox() throws {
        let english = try Self.read("README.md")
        let line = try #require(Self.lines(english, containing: "set a key combination such as").first, "no key combination in README.md")
        #expect(line.contains("such as ⌥␣") && !line.contains("such as ⌥Space"), "\(line)")
        let chinese = try Self.read("README.zh-CN.md")
        let zh = try #require(Self.lines(chinese, containing: "也可以设一个组合键").first, "no key combination in README.zh-CN.md")
        #expect(zh.contains("如 ⌥␣") && !zh.contains("如 ⌥空格"), "\(zh)")
    }

    @Test func theActionKeyLinesStayAsTheyWere() throws {
        let commands = try Self.read("docs/commands.md")
        #expect(commands.contains("⌥Space, Space (press"), "the action key sentence changed")
        #expect(commands.contains("If ⌥Space is already a shortcut for Alfred, Raycast"))
        let chinese = try Self.read("docs/zh-CN/settings.md")
        #expect(chinese.contains("⌥空格"), "the action key's ⌥空格 is gone from the Chinese settings page")
    }

    @Test func theSettingsPagesNameThePopoversFooter() throws {
        #expect(try Self.read("docs/settings.md").contains("A symbol works at line start, a key combination anywhere."))
        #expect(try Self.read("docs/zh-CN/settings.md").contains("符号在行首能用，组合键在哪里都能用。"))
    }
}
