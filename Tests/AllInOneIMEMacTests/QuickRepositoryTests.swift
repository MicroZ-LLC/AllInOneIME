import AllInOneIMECore
import AllInOneIMETestSupport
import Foundation
import Testing

/// Quick (速成, `PinyinScheme.quick`) in what the Mac shell and the release are made of, as Wubi 86's are
/// (WubiRepositoryTests): the settings search's words, the data the Makefile fetches and the Chinese pack carries (not
/// the app: its Cangjie table's header says GPL), the notices (with what that header says), the documentation.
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

    @Test func theChinesePackCarriesRimeQuicksDataAndItsLicenses() throws {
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
        #expect(!makefile.contains("SharedSupport/rime-quick"), "the app carries none of it")
        #expect(makefile.contains(#"EXCLUDE="$(ZHUYIN_FILES) $(WUBI_FILES)" Scripts/make-language-pack.sh"#), "the pack has it")
        #expect(makefile.contains("pack: $(RIME_BUILT) $(QUICK_BUILT)") && makefile.contains("AUX_CODE_PACK_TABLE := cangjie5_quick_code.txt"))
        #expect(makefile.contains("deps: ") && makefile.contains("$(QUICK_BUILT) $(AUX_CODE_BUILT)"), "make deps fetches it")
        // The disk image has no Quick data, so no license of its own for it.
        #expect(try !read("Scripts/make-dmg.sh").contains("Quick"))
        #expect(try !read("Resources/DMG-ReadMe.txt").contains("Quick"))
        let notices = try read("THIRD_PARTY_NOTICES.md")
        #expect(notices.contains("## rime-quick and rime-cangjie (Quick)") && notices.contains("quick5.custom.yaml"))
        #expect(notices.contains("Chinese language pack (zh-pinyin, since its version 1.1.0)") && notices.contains("cangjie5.base.dict.yaml"))
        #expect(notices.contains(#"says "License: GPL""#), "the Cangjie table's header is noted")
    }

    /// `make deps`, `make pack` and `make install-pack` never write the pack's own data (QUICK_DATA, ThirdParty/rime-quick)
    /// into rime-ice's folder (RIME_DATA, ThirdParty/rime-data): a ThirdParty several checkouts share is read by other
    /// branches too, whose `make pack` takes that folder as it is. `make pack` merges the two in the build folder.
    @Test func thePacksOwnDataStaysOutOfRimeIcesFolder() throws {
        let sandbox = TestScratch.temporary("quick-make-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: sandbox, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: sandbox) }
        let thirdParty = sandbox.appendingPathComponent("ThirdParty").path, build = sandbox.appendingPathComponent("build").path
        let output = sandbox.appendingPathComponent("make.out")
        FileManager.default.createFile(atPath: output.path, contents: nil)
        let handle = try FileHandle(forWritingTo: output)
        defer { try? handle.close() }
        let make = Process()
        make.executableURL = URL(fileURLWithPath: "/usr/bin/make")
        make.arguments = ["-n", "-C", Self.root.path, "deps", "pack", "install-pack",
                          "ALLINONEIME_THIRDPARTY=\(thirdParty)", "BUILD_DIR=\(build)"]
        // Not an outer make's flags (`make test` runs this).
        make.environment = ProcessInfo.processInfo.environment.filter {
            !["MAKEFLAGS", "MFLAGS", "MAKELEVEL", "MAKEOVERRIDES", "GNUMAKEFLAGS", "ALLINONEIME_THIRDPARTY"].contains($0.key)
        }
        make.standardOutput = handle
        make.standardError = FileHandle.nullDevice
        try make.run()
        make.waitUntilExit()
        try #require(make.terminationStatus == 0, "make -n deps pack install-pack")
        let lines = try String(contentsOf: output, encoding: .utf8).components(separatedBy: "\n")
        let quickData = thirdParty + "/rime-quick", rimeData = thirdParty + "/rime-data"
        let mixed = lines.filter { line in
            line.contains(rimeData) && (line.contains(quickData + " ") || line.contains(quickData + "/") || line.hasSuffix(quickData))
        }
        #expect(mixed.isEmpty, "commands with both rime-quick and rime-data: \(mixed)")
        let packData = build + "/packs/" + LanguagePack.chinesePinyin.id + "-data"
        #expect(lines.contains { $0.hasPrefix("ditto \(quickData) \(packData)") }, "the pack's own data merged in the build folder")
        #expect(lines.contains { $0.contains("make-language-pack.sh \(packData) ") }, "the pack made from there")
        #expect(lines.contains { $0.contains("--adopt-pack \"\(packData)\"") }, "make install-pack adopts it from there")
    }

    @Test func theDocumentationNamesIt() throws {
        #expect(try read("README.md").contains("**Quick (Sucheng)**") && read("README.md").contains(#"`"quick5"` for Quick"#))
        #expect(try read("README.zh-CN.md").contains("**速成**") && read("README.zh-CN.md").contains(#"速成写 `"quick5"`"#))
        #expect(try read("Resources/user-guide.md").contains("## Quick (Sucheng) / 速成"))
    }
}
