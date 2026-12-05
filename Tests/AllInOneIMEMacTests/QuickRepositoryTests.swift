import AllInOneIMECore
import Foundation
import Testing

/// Quick (速成, `PinyinScheme.quick`) in what the Mac shell and the release are made of, as Wubi 86's are
/// (WubiRepositoryTests): the settings search's words, the data the Makefile fetches and the app carries, its license on
/// the disk image and in the notices (with what its Cangjie table's header says), the documentation.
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

    @Test func theAppCarriesRimeQuicksDataAndItsLicenses() throws {
        let makefile = try read("Makefile")
        #expect(makefile.contains("QUICK_FILES := " + PinyinScheme.quickData.joined(separator: " ")))
        #expect(makefile.contains("RIME_QUICK_COMMIT := 207d1efcc0dc9574510b61be861544edcf993736"))
        #expect(makefile.contains("RIME_CANGJIE_COMMIT  := fcb3d7dd94ac1304663d575727d24d8107f6b082"))
        for hash in ["f890706cde4776e2fdc800cf1d7ba40f24a33d33ae814fd03564dc5f773b82ed",
                     "47dee37657c75afce60b3c65e650dbcbd4df39e4a7aecba7153ab56649632cd0",
                     "c7e38622084f4be1c64a240f64e41ec5571da22563e60ea14028945e3f76a4b7",
                     "b6b8569734aa9f2363bfad23d4f848ca88aee2aca8e592188202eca52676f5c0",
                     "0b7a801720bbf04cea06c55577c159e2e67b9bbb763bf00026a8520497772799"] {
            #expect(makefile.contains(hash), "every file checked: \(hash)")
        }
        #expect(makefile.contains(#"ditto $(QUICK_DATA) "$(APP)/Contents/SharedSupport/rime-quick""#))
        #expect(makefile.contains(#"EXCLUDE="$(ZHUYIN_FILES) $(WUBI_FILES) $(QUICK_FILES)""#), "the pack leaves it out")
        #expect(makefile.contains("deps: ") && makefile.contains("$(QUICK_BUILT) $(AUX_CODE_BUILT)"), "make deps fetches it")
        #expect(try read("Scripts/make-dmg.sh").contains(#"cp "$thirdparty/rime-quick/rime-quick/LICENSE" "$stage/LICENSE-Quick-data-LGPL-3.0.txt""#))
        #expect(try read("Resources/DMG-ReadMe.txt").contains("LICENSE-Quick-data-LGPL-3.0.txt"))
        let notices = try read("THIRD_PARTY_NOTICES.md")
        #expect(notices.contains("## rime-quick and rime-cangjie (Quick)") && notices.contains("quick5.custom.yaml"))
        #expect(notices.contains("LICENSE-Quick-data-LGPL-3.0.txt") && notices.contains("cangjie5.base.dict.yaml"))
        #expect(notices.contains(#"says "License: GPL""#), "the Cangjie table's header is noted")
    }

    @Test func theDocumentationNamesIt() throws {
        #expect(try read("README.md").contains("**Quick (Sucheng)**") && read("README.md").contains(#"`"quick5"` for Quick"#))
        #expect(try read("README.zh-CN.md").contains("**速成**") && read("README.zh-CN.md").contains(#"速成写 `"quick5"`"#))
        #expect(try read("Resources/user-guide.md").contains("## Quick (Sucheng) / 速成"))
    }
}
