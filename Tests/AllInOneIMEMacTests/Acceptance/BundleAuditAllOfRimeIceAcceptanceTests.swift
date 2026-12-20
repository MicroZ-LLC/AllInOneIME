import Foundation
import Testing

private enum RimeIceFiles {
    static let thirdParty: URL = {
        if let given = ProcessInfo.processInfo.environment["ALLINONEIME_THIRDPARTY"], !given.isEmpty {
            return URL(fileURLWithPath: given, isDirectory: true)
        }
        return BundleAuditRig.root.appendingPathComponent("ThirdParty", isDirectory: true)
    }()

    static let rimeData = thirdParty.appendingPathComponent("rime-data", isDirectory: true)

    static func real(_ path: String) -> Data? { try? Data(contentsOf: rimeData.appendingPathComponent(path)) }

    static var available: Bool { real("lua/date_translator.lua") != nil && real("lua/lunar.db") != nil }

    static var required: Bool { ProcessInfo.processInfo.environment["ALLINONEIME_REQUIRE_RIME_DATA"] == "1" }

    static func text(_ text: String) -> Data { Data(text.utf8) }
}

@Suite("The bundle licence audit stops all of rime-ice", .serialized)
struct BundleAuditAllOfRimeIceAcceptanceTests {
    typealias Audit = BundleLicenseAuditAcceptanceTests

    @Test func rimeIcesFilesByTheirNamesFail() throws {
        try Audit.expectRefused("Contents/SharedSupport/rime/double_pinyin_flypy.schema.yaml",
                                RimeIceFiles.text("# Rime schema\nschema:\n  schema_id: double_pinyin_flypy\n  name: 小鹤双拼\n"),
                                "rime-ice's Xiaohe Shuangpin schema")
        try Audit.expectRefused("Contents/SharedSupport/rime/melt_eng.dict.yaml",
                                RimeIceFiles.text("# Rime dictionary\n---\nname: melt_eng\nversion: \"1\"\n...\nhello\thello\n"),
                                "rime-ice's English dictionary")
        try Audit.expectRefused("Contents/SharedSupport/rime/t9.schema.yaml",
                                RimeIceFiles.text("# Rime schema\nschema:\n  schema_id: t9\n  name: 九宫格\n"),
                                "rime-ice's T9 schema")
        try Audit.expectRefused("Contents/SharedSupport/rime/build/rime_ice.table.bin",
                                Data("Rime::Table/4.0".utf8) + Data(count: 4096),
                                "the table librime builds from rime-ice's dictionary")
        try Audit.expectRefused("Contents/SharedSupport/rime/opencc/emoji.json",
                                RimeIceFiles.text(#"{"name":"Emoji","segmentation":{"type":"mmseg","dict":{"type":"text","file":"emoji.txt"}}}"#),
                                "a file of rime-ice's opencc/")
    }

    @Test(.enabled(if: RimeIceFiles.available || RimeIceFiles.required, "needs rime-ice's Lua from `make deps`"))
    func aRenamedCopyOfRimeIcesFileFails() throws {
        let script = try #require(RimeIceFiles.real("lua/date_translator.lua"), "rime-ice's date_translator.lua isn't in \(RimeIceFiles.rimeData.path)")
        try Audit.expectRefused("Contents/SharedSupport/rime-lua/dates.lua", script, "rime-ice's date_translator.lua renamed")
        let database = try #require(RimeIceFiles.real("lua/lunar.db"), "rime-ice's lunar.db isn't in \(RimeIceFiles.rimeData.path)")
        try Audit.expectRefused("Contents/SharedSupport/rime-lua/calendar.bin", database, "rime-ice's lunar.db renamed")
    }

    @Test func aLowercaseGPLLinkFails() throws {
        try Audit.expectRefused("Contents/SharedSupport/rime-lua/linked.lua",
                                RimeIceFiles.text("-- https://www.gnu.org/licenses/gpl-3.0.html\nlocal M = {}\nreturn M\n"),
                                "a Lua file naming the GPL by its lowercase link")
        try Audit.expectRefused("Contents/Resources/link-only.txt",
                                RimeIceFiles.text("https://www.gnu.org/licenses/gpl-3.0.txt\n"),
                                "a file holding only the GPL's lowercase link")
    }

    @Test func whatMayStayStillPasses() throws {
        try Audit.expectAllowed("Contents/SharedSupport/rime-wubi/lgpl_link.lua",
                                RimeIceFiles.text("-- https://www.gnu.org/licenses/lgpl-3.0.html\nlocal M = {}\nreturn M\n"),
                                "a file under the LGPL only (its lowercase link)")
        try Audit.expectAllowed("Contents/SharedSupport/rime-wubi/spdx_lgpl.lua",
                                RimeIceFiles.text("-- SPDX-License-Identifier: LGPL-3.0-or-later\nreturn {}\n"),
                                "a file under the LGPL only (its SPDX tag)")
        try Audit.expectAllowed("Contents/SharedSupport/opencc/t2s.json",
                                RimeIceFiles.text(#"{"name":"Traditional Chinese to Simplified Chinese","segmentation":{"type":"mmseg","dict":{"type":"ocd2","file":"TSPhrases.ocd2"}}}"#),
                                "librime's OpenCC configuration")
        try Audit.expectAllowed("Contents/SharedSupport/rime-zhuyin/terra_pinyin.dict.yaml",
                                RimeIceFiles.text("# Rime dictionary\n---\nname: terra_pinyin\nversion: \"1\"\n...\n你\tni3\n"),
                                "Zhuyin's dictionary (LGPL-3.0)")
        try Audit.expectAllowed("Contents/SharedSupport/rime-zhuyin/stroke.schema.yaml",
                                RimeIceFiles.text("# Rime schema\nschema:\n  schema_id: stroke\n  name: 五筆畫\n"),
                                "Zhuyin's stroke schema (LGPL-3.0)")
        try Audit.expectAllowed("Contents/SharedSupport/rime-wubi/wubi86.dict.yaml",
                                RimeIceFiles.text("# Rime dictionary\n---\nname: wubi86\nversion: \"1\"\n...\n工\ta\n"),
                                "Wubi's dictionary (LGPL-3.0)")
    }
}
