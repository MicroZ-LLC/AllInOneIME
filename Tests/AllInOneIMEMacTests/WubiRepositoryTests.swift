import AllInOneIMECore
import Foundation
import Testing

struct WubiRepositoryTests {
    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()

    private func read(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func settingsSearchFindsItAsWubi86() throws {
        let source = try read("Sources/AllInOneIME/SettingsSearch.swift")
        let start = try #require(source.range(of: "case .pinyinScheme:\n"))
        let end = try #require(source.range(of: "case .chineseCharacters:", range: start.upperBound..<source.endIndex))
        let keywords = source[start.upperBound..<end.lowerBound].lowercased()
        for word in ["wubi", "五笔", "五筆", "86"] {
            #expect(keywords.contains(word), "Settings search must find \(word)")
        }
        #expect(keywords.contains("pinyinscheme.others.map"))
        #expect(PinyinScheme.others.contains(.wubi))
    }

    @Test func thePackCarriesWubisDataAndTheAppOnlyItsShapeCodes() throws {
        let makefile = try read("Makefile")
        #expect(makefile.contains("WUBI_FILES := " + PinyinScheme.wubiData.joined(separator: " ")))
        #expect(makefile.contains("ZHUYIN_FILES := " + PinyinScheme.zhuyinData.joined(separator: " ")))
        #expect(!makefile.contains("SharedSupport/rime-wubi") && !makefile.contains("SharedSupport/rime-zhuyin"))
        #expect(try read("Scripts/stage-dmg-files.sh").contains(#"cp "$thirdparty/rime-aux-code/rime-wubi/LICENSE" "$stage/LICENSE-Wubi-data-LGPL-3.0.txt""#))
        #expect(try read("Resources/DMG-ReadMe.txt").contains("LICENSE-Wubi-data-LGPL-3.0.txt"))
        let notices = try read("THIRD_PARTY_NOTICES.md")
        #expect(notices.contains("## rime-wubi (shape codes)") && !notices.contains("Contents/SharedSupport/rime-wubi"))
        #expect(notices.contains("LICENSE-Wubi-data-LGPL-3.0.txt"))
    }

    @Test func theDocumentationNamesIt() throws {
        #expect(try read("docs/typing-chinese.md").contains("**Wubi 86**") && read("docs/typing-chinese.md").contains(#"`"wubi86"` for Wubi 86"#))
        #expect(try read("docs/zh-CN/typing-chinese.md").contains("**五笔 86**") && read("docs/zh-CN/typing-chinese.md").contains(#"五笔 86 写 `"wubi86"`"#))
    }
}
