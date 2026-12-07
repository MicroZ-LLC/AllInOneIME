import Foundation
import Testing

// Independent acceptance contract for "the bundle licence audit stops every file of rime-ice, not only those its list
// names" (AllInOneIME 0.7.7, the review of 0.7.7/gpl-out-of-app, its audit gap 1 and 2; the spec's R4(b): a file, or its
// folder, that comes from a repository THIRD_PARTY_NOTICES.md lists as GPL-only fails), written from the review's text by
// a separate agent; the implementer doesn't edit it (AGENTS.md rule 11).
//
// The review found, with fixtures, that `Scripts/check-bundle-licenses.sh` let these through (exit 0) once in the app:
// rime-ice's Shuangpin, English and T9 schemas and dictionaries (double_pinyin_flypy.schema.yaml, melt_eng.dict.yaml,
// t9.schema.yaml), the table librime builds from rime-ice's dictionary (build/rime_ice.table.bin), rime-ice's `opencc/`,
// a renamed copy of one of rime-ice's Lua scripts or of its lunar database, and a file whose only mention of the GPL is a
// lowercase gnu.org link (gpl-3.0). Each must fail (exit 1, the file named); the LGPL still passes, and so do the app's own
// files of the same kinds (librime's OpenCC, Zhuyin's and Wubi's LGPL data). The way is the implementer's (the review
// suggests the sha256 of every file of the pinned rime-ice zip, which also stops a renamed copy, or a rule for each of
// rime-ice's top-level items): a renamed copy can only be told by its content, the others are checked by name, with
// content of their own, small.
//
// How it is checked: BundleLicenseAuditAcceptanceTests' clean app (as `make app` lays one out, with the repository's
// THIRD_PARTY_NOTICES.md), one file added at a time (its `expectRefused` / `expectAllowed`). A renamed copy is of rime-ice's
// real file, from `make deps`' ThirdParty ($ALLINONEIME_THIRDPARTY, else the repository's), as rime-ice 2026.06.30's
// full.zip has it.

private enum RimeIceFiles {
    static let thirdParty: URL = {
        if let given = ProcessInfo.processInfo.environment["ALLINONEIME_THIRDPARTY"], !given.isEmpty {
            return URL(fileURLWithPath: given, isDirectory: true)
        }
        return BundleAuditRig.root.appendingPathComponent("ThirdParty", isDirectory: true)
    }()

    /// rime-ice's data as `make deps` unpacks it (its full.zip, with the other schemas' data beside it).
    static let rimeData = thirdParty.appendingPathComponent("rime-data", isDirectory: true)

    static func real(_ path: String) -> Data? { try? Data(contentsOf: rimeData.appendingPathComponent(path)) }

    static var available: Bool { real("lua/date_translator.lua") != nil && real("lua/lunar.db") != nil }

    /// `make test` sets it: there, rime-ice's data missing is a failure, not a skip.
    static var required: Bool { ProcessInfo.processInfo.environment["ALLINONEIME_REQUIRE_RIME_DATA"] == "1" }

    static func text(_ text: String) -> Data { Data(text.utf8) }
}

@Suite("The bundle licence audit stops all of rime-ice", .serialized)
struct BundleAuditAllOfRimeIceAcceptanceTests {
    typealias Audit = BundleLicenseAuditAcceptanceTests

    /// rime-ice's files the review found passing, by their names, where an app before 0.7.6 bundled rime-ice's data
    /// (Contents/SharedSupport/rime): its Shuangpin schema, its English dictionary, its T9 schema, the table librime builds
    /// from its dictionary, a file of its `opencc/`. Each fails and is named.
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

    /// A copy of one of rime-ice's Lua scripts (its real text, which names no licence) under another name fails, and so
    /// does its lunar database renamed: told by their content.
    @Test(.enabled(if: RimeIceFiles.available || RimeIceFiles.required, "needs rime-ice's Lua from `make deps`"))
    func aRenamedCopyOfRimeIcesFileFails() throws {
        let script = try #require(RimeIceFiles.real("lua/date_translator.lua"), "rime-ice's date_translator.lua isn't in \(RimeIceFiles.rimeData.path)")
        try Audit.expectRefused("Contents/SharedSupport/rime-lua/dates.lua", script, "rime-ice's date_translator.lua renamed")
        let database = try #require(RimeIceFiles.real("lua/lunar.db"), "rime-ice's lunar.db isn't in \(RimeIceFiles.rimeData.path)")
        try Audit.expectRefused("Contents/SharedSupport/rime-lua/calendar.bin", database, "rime-ice's lunar.db renamed")
    }

    /// A file whose only mention of the GPL is the lowercase link to its text on gnu.org fails.
    @Test func aLowercaseGPLLinkFails() throws {
        try Audit.expectRefused("Contents/SharedSupport/rime-lua/linked.lua",
                                RimeIceFiles.text("-- https://www.gnu.org/licenses/gpl-3.0.html\nlocal M = {}\nreturn M\n"),
                                "a Lua file naming the GPL by its lowercase link")
        try Audit.expectRefused("Contents/Resources/link-only.txt",
                                RimeIceFiles.text("https://www.gnu.org/licenses/gpl-3.0.txt\n"),
                                "a file holding only the GPL's lowercase link")
    }

    /// What may stay still passes: a file under the LGPL only (its lowercase link; its SPDX tag), librime's OpenCC
    /// configuration (Apache-2.0) beside where rime-ice's opencc/ would be, and Zhuyin's and Wubi's LGPL data, whose
    /// names are of the same kinds as rime-ice's (`*.dict.yaml`, `*.schema.yaml`).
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
