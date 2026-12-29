import AllInOneIMECore
import Foundation
import Testing

struct QuickRepositoryTests {
    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()

    private func read(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func settingsSearchFindsItByItsNames() throws {
        let source = try read("Sources/AllInOneIME/SettingsSearch.swift")
        let start = try #require(source.range(of: "case .pinyinScheme:\n"))
        let end = try #require(source.range(of: "case .chineseCharacters:", range: start.upperBound..<source.endIndex))
        let keywords = source[start.upperBound..<end.lowerBound].lowercased()
        for word in ["quick", "quick5", "sucheng", "jianyi", "cangjie", "速成", "簡易", "简易"] {
            #expect(keywords.contains(word), "Settings search must find \(word)")
        }
        #expect(PinyinScheme.others.contains(.quick))
    }

    @Test func theAppCarriesNoneOfItsData() throws {
        let makefile = try read("Makefile")
        #expect(!makefile.contains("SharedSupport/rime-quick"), "the app carries none of it")
        for pin in ["RIME_QUICK_", "RIME_CANGJIE_"] {
            #expect(!makefile.contains(pin), "\(pin)…: the languages repository pins what the Chinese pack is made from")
        }
        for (name, copies) in try DiskImageScripts.copies() {
            #expect(!copies.contains { $0.contains("Quick") || $0.contains("rime-quick") }, "\(name) puts Quick's data on the disk image")
        }
        #expect(try !read("Resources/DMG-ReadMe.txt").contains("Quick"))
        let rows = try read("THIRD_PARTY_NOTICES.md").components(separatedBy: "\n").filter { $0.hasPrefix("| Chinese language pack, `zh-pinyin`") }
        #expect(rows.count == 1, "one row for the Chinese pack: \(rows)")
        for words in ["Quick", "Cangjie", "nothing of it in the app or on the disk image",
                      "https://github.com/MicroZ-LLC/AllInOneIME-languages/blob/main/NOTICES.md"] {
            #expect(rows.first?.contains(words) == true, "the Chinese pack's row says \(words)")
        }
    }

    @Test func theDocumentationNamesIt() throws {
        #expect(try read("docs/typing-chinese.md").contains("**Quick (Sucheng)**") && read("docs/typing-chinese.md").contains(#"`"quick5"` for Quick"#))
        #expect(try read("docs/zh-CN/typing-chinese.md").contains("**速成**") && read("docs/zh-CN/typing-chinese.md").contains(#"速成写 `"quick5"`"#))
        #expect(try read("Resources/user-guide.md").contains("## Quick (Sucheng) / 速成"))
    }
}
