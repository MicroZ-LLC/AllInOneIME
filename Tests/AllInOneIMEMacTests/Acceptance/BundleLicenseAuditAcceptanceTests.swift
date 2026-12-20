import Foundation
import Testing

enum BundleAuditRig {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static var script: URL { root.appendingPathComponent("Scripts/check-bundle-licenses.sh") }

    static let gplOnlyRepositoryFile = "Contents/SharedSupport/rime-lua/date_translator.lua"

    static let rimeIceScripts = ["autocap_filter", "calc_translator", "cn_en_spacer", "convert_ar_num_to_zh", "corrector",
                                 "date_translator", "debuger", "en_spacer", "force_gc", "is_in_user_dict", "long_word_filter",
                                 "lunar", "number_translator", "pin_cand_filter", "reduce_english_filter", "search",
                                 "select_character", "t9_preedit", "unicode", "uuid", "v_filter"].map { "\($0).lua" }
        + ["drop_words", "filter", "hide_words", "logger", "metatable", "processor", "reduce_freq_words", "string"]
        .map { "cold_word_drop/\($0).lua" }

    struct Run {
        let status: Int32
        let output: String
    }

    static func run(_ executable: URL, _ arguments: [String], in directory: URL = root, environment extra: [String: String] = [:]) throws -> Run {
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("gpl-audit-run-\(UUID().uuidString)")
        FileManager.default.createFile(atPath: scratch.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let handle = try FileHandle(forWritingTo: scratch)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = directory
        var environment = ProcessInfo.processInfo.environment
        for key in ["MAKEFLAGS", "MFLAGS", "MAKELEVEL", "MAKEOVERRIDES", "GNUMAKEFLAGS", "ALLINONEIME_THIRDPARTY"] { environment[key] = nil }
        process.environment = environment.merging(extra) { $1 }
        process.standardOutput = handle
        process.standardError = handle
        process.standardInput = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return Run(status: process.terminationStatus, output: (try? String(contentsOf: scratch, encoding: .utf8)) ?? "")
    }

    static func audit(_ app: URL) throws -> Run {
        try #require(FileManager.default.isExecutableFile(atPath: script.path),
                     "Scripts/check-bundle-licenses.sh is missing or not executable")
        return try run(script, [app.path])
    }

    static func sandbox(_ name: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("\(name)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    static func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }

    static func write(_ text: String, to url: URL) throws { try write(Data(text.utf8), to: url) }
}

@Suite("The bundle licence audit (Scripts/check-bundle-licenses.sh)", .serialized)
struct BundleLicenseAuditAcceptanceTests {

    static func machO(fileType: UInt8) -> Data {
        Data([0xCF, 0xFA, 0xED, 0xFE, 0x0C, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, fileType, 0x00, 0x00, 0x00]) + Data(count: 4080)
    }

    static let lgpl3 = """
                           GNU LESSER GENERAL PUBLIC LICENSE
                               Version 3, 29 June 2007

         Copyright (C) 2007 Free Software Foundation, Inc. <https://fsf.org/>
         Everyone is permitted to copy and distribute verbatim copies
         of this license document, but changing it is not allowed.


          This version of the GNU Lesser General Public License incorporates
        the terms and conditions of version 3 of the GNU General Public
        License, supplemented by the additional permissions listed below.

        """

    static let gpl3 = """
                            GNU GENERAL PUBLIC LICENSE
                               Version 3, 29 June 2007

         Copyright (C) 2007 Free Software Foundation, Inc. <https://fsf.org/>
         Everyone is permitted to copy and distribute verbatim copies
         of this license document, but changing it is not allowed.

                                    Preamble

          The GNU General Public License is a free, copyleft license for
        software and other kinds of works.

        """

    static let lgpl2 = """
                      GNU LIBRARY GENERAL PUBLIC LICENSE
                               Version 2, June 1991

         Copyright (C) 1991 Free Software Foundation, Inc.
                            51 Franklin Street, Fifth Floor, Boston, MA  02110-1301  USA
         Everyone is permitted to copy and distribute verbatim copies
         of this license document, but changing it is not allowed.

        [This is the first released version of the library GPL.  It is
         numbered 2 because it goes with version 2 of the ordinary GPL.]

        """

    static let gplNotice = """
        -- This program is free software: you can redistribute it and/or modify
        -- it under the terms of the GNU General Public License as published by
        -- the Free Software Foundation, either version 3 of the License, or
        -- (at your option) any later version.
        local M = {}
        return M

        """

    static func cleanApp(in sandbox: URL) throws -> URL {
        let app = sandbox.appendingPathComponent("AllInOneIME.app", isDirectory: true)
        let contents = app.appendingPathComponent("Contents", isDirectory: true)
        let repo = BundleAuditRig.root
        try BundleAuditRig.write(try Data(contentsOf: repo.appendingPathComponent("Resources/Info.plist")), to: contents.appendingPathComponent("Info.plist"))
        try BundleAuditRig.write(machO(fileType: 0x02), to: contents.appendingPathComponent("MacOS/AllInOneIME"))
        try BundleAuditRig.write(machO(fileType: 0x06), to: contents.appendingPathComponent("Frameworks/librime.1.dylib"))
        for name in ["THIRD_PARTY_NOTICES.md", "LICENSE"] {
            try BundleAuditRig.write(try Data(contentsOf: repo.appendingPathComponent(name)), to: contents.appendingPathComponent("Resources/\(name)"))
        }
        try BundleAuditRig.write(try Data(contentsOf: repo.appendingPathComponent("Resources/rime/lua/allinoneime_removed.lua")),
                              to: contents.appendingPathComponent("SharedSupport/rime-lua/allinoneime_removed.lua"))
        try BundleAuditRig.write("-- aux_code.lua: rime-lua-aux-code's filter (MIT), stand-in\nlocal M = {}\nreturn M\n",
                              to: contents.appendingPathComponent("SharedSupport/rime-lua/aux_code.lua"))
        try BundleAuditRig.write(lgpl3, to: contents.appendingPathComponent("SharedSupport/rime-zhuyin/rime-bopomofo/LICENSE"))
        try BundleAuditRig.write("# Rime schema\n# encoding: utf-8\n\nschema:\n  schema_id: bopomofo\n  name: 注音\n",
                              to: contents.appendingPathComponent("SharedSupport/rime-zhuyin/bopomofo.schema.yaml"))
        return app
    }

    static func auditWith(_ path: String, _ data: Data) throws -> BundleAuditRig.Run {
        let sandbox = try BundleAuditRig.sandbox("gpl-audit")
        defer { try? FileManager.default.removeItem(at: sandbox) }
        let app = try cleanApp(in: sandbox)
        try BundleAuditRig.write(data, to: app.appendingPathComponent(path))
        return try BundleAuditRig.audit(app)
    }

    static func expectRefused(_ path: String, _ data: Data, _ why: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let run = try auditWith(path, data)
        let name = (path as NSString).lastPathComponent
        #expect(run.status == 1, "\(why): \(path) must fail the audit (exit 1), got \(run.status): \(run.output.suffix(800))",
                sourceLocation: sourceLocation)
        #expect(run.output.contains(name), "\(why): the audit names \(name): \(run.output.suffix(800))", sourceLocation: sourceLocation)
    }

    static func expectAllowed(_ path: String, _ data: Data, _ why: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let run = try auditWith(path, data)
        #expect(run.status == 0, "\(why): \(path) may stay (exit 0), got \(run.status): \(run.output.suffix(800))",
                sourceLocation: sourceLocation)
    }

    @Test func aBundleWithNothingGPLPasses() throws {
        let sandbox = try BundleAuditRig.sandbox("gpl-audit")
        defer { try? FileManager.default.removeItem(at: sandbox) }
        let run = try BundleAuditRig.audit(try Self.cleanApp(in: sandbox))
        #expect(run.status == 0, "a bundle with nothing GPL passes, got \(run.status): \(run.output.suffix(1200))")
    }

    @Test func aGPLHeaderFails() throws {
        try Self.expectRefused("Contents/SharedSupport/rime-lua/gpl_notice.lua", Data(Self.gplNotice.utf8), "the GPL's notice in a Lua file")
        try Self.expectRefused("Contents/SharedSupport/rime-aux-code/spdx_tagged.lua",
                               Data("-- SPDX-License-Identifier: GPL-3.0-or-later\nreturn {}\n".utf8), "an SPDX GPL-3.0 tag")
        let rimeHeader = (1...9).map { "# line \($0) of the header: name, version, author" }.joined(separator: "\n")
            + "\n# License: GPL\n---\nname: cangjie5\nversion: \"0.1\"\n...\n日\ta\n"
        try Self.expectRefused("Contents/SharedSupport/rime-quick/cangjie5.dict.yaml", Data(rimeHeader.utf8), "rime's \"License: GPL\" header line")
        try Self.expectRefused("Contents/Resources/gpl2_notes.txt", Data("Notes.\nThis file is licensed under the GPL-2.0.\n".utf8), "GPL-2.0")
        let late = (1...60).map { "# a long header, line \($0)" }.joined(separator: "\n") + "\n# License: GPL-3.0\nschema: {}\n"
        try Self.expectRefused("Contents/SharedSupport/rime-late/late.schema.yaml", Data(late.utf8), "GPL-3.0 within the first 20 KB")
    }

    @Test func theLGPLMayStay() throws {
        try Self.expectAllowed("Contents/SharedSupport/rime-wubi/wubi86.dict.yaml",
                               Data("# Rime dictionary\n# License: LGPL-3.0\n# GNU Lesser General Public License, version 3\n---\nname: wubi86\n...\n".utf8),
                               "an LGPL-3.0 header")
        try Self.expectAllowed("Contents/SharedSupport/rime-wubi/LICENSE", Data(Self.lgpl3.utf8), "the LGPL-3.0's text")
        try Self.expectAllowed("Contents/SharedSupport/rime-old/COPYING.LIB", Data(Self.lgpl2.utf8), "the GNU Library General Public License")
        try Self.expectRefused("Contents/SharedSupport/rime-wubi/gpl_notice.lua", Data(Self.gplNotice.utf8), "the GPL beside them")
    }

    @Test func aGPLLicenceFileFails() throws {
        try Self.expectRefused("Contents/SharedSupport/some-data/COPYING", Data(Self.gpl3.utf8), "the GPL-3.0's text as a licence file")
        try Self.expectRefused("Contents/SharedSupport/rime-lua/LICENSE", Data(Self.gpl3.utf8), "rime-ice's licence (the GPL-3.0) where 0.7.6 had it")
    }

    @Test func aFileFromAGPLOnlyRepositoryFails() throws {
        try Self.expectRefused(BundleAuditRig.gplOnlyRepositoryFile,
                               Data("local function translator(input, seg, env)\nend\nreturn translator\n".utf8),
                               "a file of a repository the notices list as GPL-only")
        try Self.expectRefused("Contents/SharedSupport/rime-lua/lunar.db", Data([0x00, 0x01, 0x02]) + Data(count: 2048) + Data("lunar".utf8),
                               "rime-ice's lunar database")
    }

    @Test func aBinaryWithoutItsNoticeFails() throws {
        try Self.expectRefused("Contents/Frameworks/libunlisted-example.dylib", Self.machO(fileType: 0x06), "a dylib the notices don't list")
        try Self.expectRefused("Contents/Frameworks/rime-plugins/librime-unlisted-example.dylib", Self.machO(fileType: 0x06),
                               "a librime plugin the notices don't list")
    }

    @Test func theBuiltAppPassesTheAudit() throws {
        try #require(FileManager.default.isExecutableFile(atPath: BundleAuditRig.script.path),
                     "Scripts/check-bundle-licenses.sh is missing or not executable")
        let app = BundleAuditRig.root.appendingPathComponent("build/AllInOneIME.app", isDirectory: true)
        func modified(_ url: URL) -> Date? { (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate }
        guard let built = modified(app.appendingPathComponent("Contents/Info.plist")),
              let rules = [BundleAuditRig.root.appendingPathComponent("Makefile"), BundleAuditRig.script].compactMap(modified).max(),
              built > rules else { return }
        let run = try BundleAuditRig.audit(app)
        #expect(run.status == 0, "the built app fails the audit: \(run.output.suffix(2000))")
        let files = (FileManager.default.enumerator(atPath: app.path)?.allObjects as? [String]) ?? []
        let rimeIce = Set(BundleAuditRig.rimeIceScripts.map { ($0 as NSString).lastPathComponent }).subtracting(["filter.lua", "string.lua", "logger.lua"])
        let found = files.filter { rimeIce.contains(($0 as NSString).lastPathComponent) || $0.hasSuffix("lunar.db") || $0.contains("cold_word_drop") }
        #expect(found.isEmpty, "rime-ice's Lua in the built app: \(found)")
    }
}
