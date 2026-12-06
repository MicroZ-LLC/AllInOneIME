import Foundation
import Testing

/// Edges of the bundle licence audit (Scripts/check-bundle-licenses.sh) beyond its acceptance tests
/// (BundleLicenseAuditAcceptanceTests, BundleAuditAllOfRimeIceAcceptanceTests, whose clean app and checks these use): text
/// in UTF-16, the GPL named after the LGPL, a shape code that reads "gpl", the LGPL's own text, what librime builds from
/// rime-ice by its prefix.
@Suite(.serialized)
struct BundleLicenseAuditEdgeTests {
    typealias Audit = BundleLicenseAuditAcceptanceTests

    static func utf16(_ text: String, bigEndian: Bool, mark: Bool) -> Data {
        var data = Data(mark ? (bigEndian ? [0xFE, 0xFF] : [0xFF, 0xFE]) : [])
        for unit in text.utf16 {
            data += bigEndian ? [UInt8(unit >> 8), UInt8(unit & 0xFF)] : [UInt8(unit & 0xFF), UInt8(unit >> 8)]
        }
        return data
    }

    /// UTF-16 text (with its byte-order mark, or without) is read as text: the GPL in it fails, the LGPL passes.
    @Test func utf16TextIsRead() throws {
        let gpl = "-- This file is under the GNU General Public License, version 3.\nreturn {}\n"
        try Audit.expectRefused("Contents/SharedSupport/rime-lua/marked.lua", Self.utf16(gpl, bigEndian: false, mark: true), "UTF-16LE with its mark")
        try Audit.expectRefused("Contents/Resources/unmarked.txt", Self.utf16("License: GPL-3.0\n", bigEndian: true, mark: false), "UTF-16BE without a mark")
        try Audit.expectAllowed("Contents/SharedSupport/rime-wubi/notes.txt",
                                Self.utf16("License: LGPL-3.0\nGNU Lesser General Public License\n", bigEndian: false, mark: true),
                                "the LGPL in UTF-16")
    }

    /// Each name counts: the LGPL named first, then the GPL, fails; the LGPL's own text (its title first), which names
    /// the GPL it adds to, passes.
    @Test func theGPLAfterTheLGPLFails() throws {
        try Audit.expectRefused("Contents/SharedSupport/rime-wubi/mixed.dict.yaml",
                                Data("# License: LGPL-3.0\n# Its table from a project under the GPL-3.0\n---\nname: mixed\n...\n".utf8),
                                "the GPL after the LGPL")
        try Audit.expectRefused("Contents/SharedSupport/rime-wubi/mixed.lua",
                                Data("-- GNU Lesser General Public License; parts: GNU General Public License\nreturn {}\n".utf8),
                                "the GPL's full name after the LGPL's")
        let lgplText = """
                               GNU LESSER GENERAL PUBLIC LICENSE
                                   Version 3, 29 June 2007

              This version of the GNU Lesser General Public License incorporates
            the terms and conditions of version 3 of the GNU General Public
            License, supplemented by the additional permissions listed below.
              As used herein, "this License" refers to version 3 of the GNU Lesser
            General Public License, and the "GNU GPL" refers to version 3 of the GNU
            General Public License.
            """
        try Audit.expectAllowed("Contents/SharedSupport/rime-zhuyin/rime-stroke/LICENSE", Data(lgplText.utf8), "the LGPL-3.0's own text")
    }

    /// Lowercase: a versioned name fails (gplv3, gpl-2.0-only), a shape code that reads "gpl" passes (rime-lua-aux-code's
    /// Wubi table has 珲=gpl).
    @Test func lowercaseNamesAndCodes() throws {
        try Audit.expectRefused("Contents/Resources/lower.txt", Data("licensed gplv3\n".utf8), "gplv3")
        try Audit.expectRefused("Contents/Resources/spdx.txt", Data("spdx: gpl-2.0-only\n".utf8), "a lowercase SPDX tag")
        try Audit.expectAllowed("Contents/SharedSupport/rime-aux-code/aux_code/wubi86-code.txt", Data("珲=gpl\n鱼=qgf\n".utf8),
                                "a shape code that reads gpl")
    }

    /// What librime builds from rime-ice, by its name's prefix, in a build/ folder: fails; the same prefix elsewhere passes.
    @Test func whatLibrimeBuildsFromRimeIceFails() throws {
        try Audit.expectRefused("Contents/SharedSupport/rime/build/melt_eng.prism.bin", Data("Rime::Prism/3.0".utf8) + Data(count: 64),
                                "melt_eng's prism")
        try Audit.expectRefused("Contents/SharedSupport/rime/build/double_pinyin_flypy.schema.yaml", Data("schema: {}\n".utf8),
                                "a Shuangpin schema built")
        try Audit.expectAllowed("Contents/SharedSupport/rime-zhuyin/melt_eng.notes.txt", Data("notes\n".utf8), "the prefix outside build/")
    }
}
