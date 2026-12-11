import Foundation
import Testing

// Independent acceptance contract for "nothing GPL in the app bundle: rime-ice's Lua leaves the app for the Chinese pack"
// and "the Chinese pack updates itself" (AllInOneIME 0.7.7, owner decisions 2026-12-05): the build and the docs (R1, R2,
// R4, R5; the spec's T2), written from the spec's text by a separate agent; the implementer doesn't edit it (AGENTS.md
// rule 11).
//
// The spec: `make app` puts none of rime-ice's Lua and no `lunar.db` in the bundle (the app keeps only its own
// aux_code.lua and allinoneime_removed.lua) and runs Scripts/check-bundle-licenses.sh at its end, so that `make install`
// and `make dmg` fail on a GPL file; `make pack` (Scripts/make-language-pack.sh) puts `lua/` in the Chinese pack: the
// scripts, `lunar.db`, rime-ice's LICENSE beside them. THIRD_PARTY_NOTICES.md lists every Lua file and `lunar.db` with
// its licence and where it goes; the READMEs say what the app and the pack carry; the disk image copies no licence file of
// what is no longer in the app; a changelog fragment says what changed.
//
// How the build is checked without the network: `make -n app` (every variable expanded, nothing run) from an empty
// ThirdParty and build folder, its copies into the bundle read; `make pack` run for real from a ThirdParty made here, every
// file `make deps` would fetch stood in for (so nothing is fetched), and its archive read; make-language-pack.sh run on a
// data folder made here. Variable and rule names are the implementer's: only what goes where is asserted.
// Assumed beyond the spec's words: rime-ice's licence beside the scripts is a file in the pack's `lua/` (any name) with
// the text of rime-ice's LICENSE; the disk image's rime-ice licence (LICENSE-rime-ice-GPL-3.0.txt, rime-ice's LICENSE)
// is one of "the licence files that no longer exist in the app".

/// `make -n` output read as the shell would run it: its statements in order, each a command and its words.
private struct DryRun {
    struct Statement {
        let words: [String]
        var command: String { (words.first.map { ($0 as NSString).lastPathComponent }) ?? "" }
    }

    let statements: [Statement]

    init(_ output: String) {
        var lines: [String] = [], current = ""
        for line in output.components(separatedBy: "\n") {
            if line.hasSuffix("\\") { current += String(line.dropLast()) + " " } else { lines.append(current + line); current = "" }
        }
        var statements: [Statement] = []
        for line in lines { statements += Self.expand(Self.split(line).map(Self.words)) }
        self.statements = statements.filter { !$0.words.isEmpty }
    }

    /// `for V in A B; do BODY; done`: BODY once for each value, $V put in; the shell's keywords taken off the front.
    private static func expand(_ parts: [[String]]) -> [Statement] {
        var out: [Statement] = [], index = 0
        func plain(_ words: [String]) -> [String] {
            var words = words
            while let first = words.first, ["do", "then", "else", "{", "(", "!", "if", "elif", "while", "until", "done", "fi", "}", ")"].contains(first) {
                words.removeFirst()
            }
            return words
        }
        while index < parts.count {
            let words = plain(parts[index])
            guard words.count >= 3, words[0] == "for", words[2] == "in" else { out.append(Statement(words: words)); index += 1; continue }
            var body: [[String]] = [], end = index + 1, depth = 1
            while end < parts.count {
                if parts[end].first == "for" { depth += 1 }
                if parts[end].first == "done" { depth -= 1; if depth == 0 { break } }
                body.append(parts[end]); end += 1
            }
            let variable = words[1]
            for value in words.dropFirst(3) {
                let substituted = body.map { $0.map { $0.replacingOccurrences(of: "${\(variable)}", with: value).replacingOccurrences(of: "$\(variable)", with: value) } }
                out += expand(substituted)
            }
            index = end + 1
        }
        return out
    }

    /// A line cut at `;`, `&&`, `||` and `|` outside quotes and `$(…)`.
    private static func split(_ line: String) -> [String] {
        var parts: [String] = [], current = "", quote: Character?, depth = 0
        let chars = Array(line)
        var index = 0
        while index < chars.count {
            let char = chars[index], next: Character? = index + 1 < chars.count ? chars[index + 1] : nil
            if let open = quote {
                if char == open { quote = nil }
                current.append(char); index += 1; continue
            }
            if char == "'" || char == "\"" { quote = char; current.append(char); index += 1; continue }
            if char == "$", next == "(" { depth += 1; current += "$("; index += 2; continue }
            if char == ")", depth > 0 { depth -= 1; current.append(char); index += 1; continue }
            if depth == 0, char == ";" || char == "|" || (char == "&" && next == "&") {
                parts.append(current); current = ""
                index += (char == "&" || (char == "|" && next == "|")) ? 2 : 1
                continue
            }
            current.append(char); index += 1
        }
        parts.append(current)
        return parts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// A statement's words, quotes taken off, redirections dropped.
    private static func words(_ statement: String) -> [String] {
        var words: [String] = [], current = "", inWord = false, quote: Character?
        for char in statement {
            if let open = quote {
                if char == open { quote = nil } else { current.append(char) }
                continue
            }
            if char == "'" || char == "\"" { quote = char; inWord = true; continue }
            if char == " " || char == "\t" {
                if inWord { words.append(current); current = ""; inWord = false }
                continue
            }
            current.append(char); inWord = true
        }
        if inWord { words.append(current) }
        var kept: [String] = [], skip = false
        for word in words {
            if skip { skip = false; continue }
            if [">", ">>", "<", "2>", "2>&1", "&>", "1>"].contains(word) { skip = word != "2>&1"; continue }
            if word.hasPrefix(">") || word.hasPrefix("2>") || word.hasPrefix("1>") { continue }
            kept.append(word)
        }
        return kept
    }

    /// A copy's sources and destination (cp, ditto, rsync, install, mv, ln; tar's extraction with -C), else nil.
    static func copy(_ statement: Statement) -> (sources: [String], destination: String)? {
        let args = Array(statement.words.dropFirst())
        switch statement.command {
        case "cp", "ditto", "install", "mv", "ln", "rsync":
            var operands: [String] = [], index = 0
            while index < args.count {
                let arg = args[index]
                if ["--exclude", "--include", "--filter", "-e", "-m", "-o", "-g"].contains(arg) { index += 2; continue }
                if !arg.hasPrefix("-") { operands.append(arg) }
                index += 1
            }
            guard operands.count >= 2, let last = operands.last else { return nil }
            return (Array(operands.dropLast()), last)
        case "tar":
            guard let flag = args.firstIndex(where: { $0 == "-C" || $0 == "--directory" }), flag + 1 < args.count else { return nil }
            return (args.enumerated().filter { $0.offset != flag && $0.offset != flag + 1 }.map(\.element), args[flag + 1])
        default:
            return nil
        }
    }
}

/// What a change told its readers: its fragment (changes/<slug>.md) before a release, else the newest dated section of
/// the changelog `changelog` names (a release writes the fragments there and removes them).
enum ReleaseNotes {
    static func text(fragment: String, changelog: String, root: URL) throws -> String {
        if let text = try? String(contentsOf: root.appendingPathComponent("changes/\(fragment)"), encoding: .utf8) { return text }
        let log = try String(contentsOf: root.appendingPathComponent(changelog), encoding: .utf8)
        let sections = log.components(separatedBy: "\n## ").dropFirst()
        let dated = sections.first { $0.prefix { $0 != "\n" }.range(of: #"\d{4}-\d{2}-\d{2}"#, options: .regularExpression) != nil }
        return try #require(dated, "\(changelog) has no dated section")
    }
}

@Suite("GPL out of the app bundle: the build and the docs", .serialized)
struct GPLOutOfAppRepositoryAcceptanceTests {
    static var root: URL { BundleAuditRig.root }

    private func read(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
    }

    /// `make -n TARGET` from an empty ThirdParty and build folder in `sandbox`.
    private static func dryRun(_ target: String, sandbox: URL) throws -> DryRun {
        let make = try BundleAuditRig.run(URL(fileURLWithPath: "/usr/bin/make"),
                                       ["-n", "-C", root.path, target, "ALLINONEIME_THIRDPARTY=\(sandbox.path)/ThirdParty",
                                        "BUILD_DIR=\(sandbox.path)/build"])
        try #require(make.status == 0, "make -n \(target): \(make.output.suffix(1500))")
        return DryRun(make.output)
    }

    // MARK: make app

    /// `make app` copies nothing of rime-ice's data folder (its Lua, its LICENSE) and no lunar.db into the bundle, by any
    /// path; the app's own Lua (aux_code.lua, allinoneime_removed.lua) still goes in.
    @Test func theAppTargetCopiesNoRimeIceLuaAndNoLunarDatabase() throws {
        let sandbox = try BundleAuditRig.sandbox("gpl-out-make")
        defer { try? FileManager.default.removeItem(at: sandbox) }
        let run = try Self.dryRun("app", sandbox: sandbox)
        let bundle = sandbox.path + "/build/AllInOneIME.app"
        let rimeData = sandbox.path + "/ThirdParty/rime-data"
        let intoBundle = run.statements.compactMap { statement -> (DryRun.Statement, [String], String)? in
            guard let copy = DryRun.copy(statement), copy.destination.hasPrefix(bundle) else { return nil }
            return (statement, copy.sources, copy.destination)
        }
        // The replay follows the bundle being filled (a check of this test itself).
        #expect(intoBundle.contains { $0.2.contains("/Contents/SharedSupport/") }, "make -n app fills the bundle's SharedSupport")
        let ownLua = intoBundle.flatMap(\.1).map { ($0 as NSString).lastPathComponent }
        #expect(ownLua.contains("allinoneime_removed.lua") && ownLua.contains("aux_code.lua"), "the app keeps its own Lua: \(ownLua)")

        let rimeIce = intoBundle.filter { $0.1.contains { $0 == rimeData || $0.hasPrefix(rimeData + "/") } }
        #expect(rimeIce.isEmpty, "make app copies rime-ice's data folder into the bundle: \(rimeIce.map { $0.0.words.joined(separator: " ") })")
        let lunar = intoBundle.filter { ($0.1 + [$0.2]).contains { $0.hasSuffix("lunar.db") } }
        #expect(lunar.isEmpty, "make app puts lunar.db in the bundle: \(lunar.map { $0.0.words.joined(separator: " ") })")
    }

    /// `make app` runs Scripts/check-bundle-licenses.sh on the bundle after everything is copied into it, so that what
    /// builds the app stops on a GPL file: `make install` too (and `make dmg`, through the installer's app).
    @Test(arguments: ["app", "install"])
    func theAppTargetRunsTheAuditOnTheWholeBundle(target: String) throws {
        let sandbox = try BundleAuditRig.sandbox("gpl-out-make")
        defer { try? FileManager.default.removeItem(at: sandbox) }
        let statements = try Self.dryRun(target, sandbox: sandbox).statements
        let bundle = sandbox.path + "/build/AllInOneIME.app"
        let audit = statements.lastIndex { statement in
            statement.words.first?.hasSuffix("check-bundle-licenses.sh") == true && statement.words.dropFirst().contains { $0.hasPrefix(bundle) }
        }
        let lastCopy = statements.lastIndex { DryRun.copy($0)?.destination.hasPrefix(bundle) == true }
        let found = try #require(audit, "make \(target) doesn't run Scripts/check-bundle-licenses.sh on \(bundle)")
        #expect(found > (lastCopy ?? -1), "make \(target): the audit runs after the last copy into the bundle")
    }

    // MARK: make pack

    /// A ThirdParty standing in for what `make deps` fetches, each file newer than what it is made from, so that `make pack`
    /// fetches nothing: rime-ice's data with its `lua/` and LICENSE (`licence`, its text), Quick's, and the rest.
    private static func fakeThirdParty(_ sandbox: URL, licence: String) throws {
        let deps = sandbox.appendingPathComponent("ThirdParty", isDirectory: true)
        var order = 0.0
        let start = Date()
        func put(_ path: String, _ text: String) throws {
            let url = deps.appendingPathComponent(path)
            try BundleAuditRig.write(text, to: url)
            order += 1
            try FileManager.default.setAttributes([.modificationDate: start.addingTimeInterval(order)], ofItemAtPath: url.path)
        }
        try put("librime/dist/lib/librime.1.dylib", "librime (stand-in)")
        try put("rime-data/default.yaml", "schema_list:\n  - schema: rime_ice\n")
        try put("rime-data/rime_ice.schema.yaml", "schema:\n  schema_id: rime_ice\n")
        try put("rime-data/rime_ice.dict.yaml", "---\nname: rime_ice\n...\n")
        try put("rime-data/LICENSE", licence)
        for script in BundleAuditRig.rimeIceScripts { try put("rime-data/lua/\(script)", "-- \(script) (stand-in)\n") }
        try put("rime-data/lua/lunar.db", "\u{0}lunar (stand-in)\u{0}")
        try put("rime-data/build/rime_ice.table.bin", "table")
        for name in ["bopomofo.schema.yaml", "zhuyin.yaml", "terra_pinyin.dict.yaml", "stroke.schema.yaml", "stroke.dict.yaml", "essay.txt",
                     "wubi86.schema.yaml", "wubi86.dict.yaml"] {
            try put("rime-data/\(name)", "# \(name)\n")
        }
        for name in ["s2twp.json", "s2hk.json", "s2tw.json", "STPhrases.ocd2", "STCharacters.ocd2", "TWPhrases.ocd2", "TWVariants.ocd2",
                     "HKVariants.ocd2", "t2tw.json", "t2hk.json", "t2s.json", "TSPhrases.ocd2", "TSCharacters.ocd2"] {
            try put("opencc/\(name)", "{}")
        }
        for path in ["rime-zhuyin/bopomofo.schema.yaml", "rime-wubi/wubi86.dict.yaml", "rime-aux-code/LICENSE",
                     "rime-aux-code/lua/aux_code.lua", "rime-aux-code/aux_code/moqi_aux_code.txt", "rime-aux-code/aux_code/flypy_full.txt",
                     "rime-aux-code/aux_code/wubi86-code.txt", "rime-aux-code/moqima-tables/LICENSE", "rime-aux-code/rime-wubi/LICENSE",
                     "rime-aux-code/rime-wubi/AUTHORS",
                     "rime-quick/quick5.schema.yaml", "rime-quick/quick5.dict.yaml", "rime-quick/quick5.supplement.dict.yaml",
                     "rime-quick/cangjie5.base.dict.yaml", "rime-quick/rime-quick/LICENSE", "rime-quick/rime-quick/AUTHORS",
                     "rime-quick/rime-cangjie/LICENSE", "rime-quick/rime-cangjie/AUTHORS", "rime-quick/aux_code/cangjie5_quick_code.txt"] {
            try put(path, "# \(path)\n")
        }
    }

    /// `make pack` builds the Chinese pack with `lua/` in it: rime-ice's scripts (cold_word_drop/ too), lunar.db, and
    /// rime-ice's LICENSE beside them.
    @Test func makePackPutsTheLuaInTheChinesePack() throws {
        let sandbox = try BundleAuditRig.sandbox("gpl-out-pack")
        defer { try? FileManager.default.removeItem(at: sandbox) }
        let licence = "rime-ice's LICENSE (stand-in \(UUID().uuidString))\n"
        try Self.fakeThirdParty(sandbox, licence: licence)
        let variables = ["ALLINONEIME_THIRDPARTY=\(sandbox.path)/ThirdParty", "BUILD_DIR=\(sandbox.path)/build"]
        let make = URL(fileURLWithPath: "/usr/bin/make")

        // Nothing to fetch (else this test's stand-ins lack a file `make deps` makes: a check of the test itself).
        let dry = try BundleAuditRig.run(make, ["-n", "-C", Self.root.path, "pack"] + variables)
        try #require(dry.status == 0, "make -n pack: \(dry.output.suffix(1500))")
        let fetches = dry.output.components(separatedBy: "\n").filter { $0.contains("curl ") || $0.contains("unzip ") }
        try #require(fetches.isEmpty, "make pack would fetch (the test's ThirdParty lacks something make deps makes): \(fetches)")

        let built = try BundleAuditRig.run(make, ["-C", Self.root.path, "pack"] + variables)
        try #require(built.status == 0, "make pack: \(built.output.suffix(2000))")
        let packs = sandbox.appendingPathComponent("build/packs", isDirectory: true)
        let archiveName = try #require(((try? FileManager.default.contentsOfDirectory(atPath: packs.path)) ?? [])
            .first { $0.hasPrefix("zh-pinyin-") && $0.hasSuffix(".tar.xz") }, "make pack made no zh-pinyin archive")
        let unpacked = sandbox.appendingPathComponent("unpacked", isDirectory: true)
        try FileManager.default.createDirectory(at: unpacked, withIntermediateDirectories: true)
        let tar = try BundleAuditRig.run(URL(fileURLWithPath: "/usr/bin/tar"), ["-xJf", packs.appendingPathComponent(archiveName).path, "-C", unpacked.path])
        try #require(tar.status == 0, "the archive: \(tar.output)")

        for path in ["lua/date_translator.lua", "lua/lunar.lua", "lua/search.lua", "lua/cold_word_drop/filter.lua", "lua/lunar.db",
                     "default.yaml", "rime_ice.schema.yaml", "build/rime_ice.table.bin", "quick5.schema.yaml"] {
            #expect(FileManager.default.fileExists(atPath: unpacked.appendingPathComponent(path).path), "the Chinese pack has \(path)")
        }
        let missing = BundleAuditRig.rimeIceScripts.filter { !FileManager.default.fileExists(atPath: unpacked.appendingPathComponent("lua/\($0)").path) }
        #expect(missing.isEmpty, "the Chinese pack lacks rime-ice's \(missing)")
        let lua = unpacked.appendingPathComponent("lua", isDirectory: true)
        let besideThem = ((try? FileManager.default.subpathsOfDirectory(atPath: lua.path)) ?? []).filter {
            (try? String(contentsOf: lua.appendingPathComponent($0), encoding: .utf8)) == licence
        }
        #expect(!besideThem.isEmpty, "rime-ice's LICENSE is in the pack's lua/, beside the scripts")
    }

    /// Scripts/make-language-pack.sh puts a data folder's `lua/` (scripts, nested folders, lunar.db, the LICENSE) in the
    /// archive, and still fails on other code in it, as the app would refuse it (a dylib, a shell script).
    @Test func thePackScriptCarriesLuaAndStillRefusesOtherCode() throws {
        let sandbox = try BundleAuditRig.sandbox("gpl-out-script")
        defer { try? FileManager.default.removeItem(at: sandbox) }
        func pack(_ extra: [String: String]) throws -> (BundleAuditRig.Run, URL) {
            let data = sandbox.appendingPathComponent("data-\(UUID().uuidString)", isDirectory: true)
            let files: [String: String] = ["default.yaml": "1", "rime_ice.schema.yaml": "1", "build/rime_ice.table.bin": "1",
                                           "lua/date_translator.lua": "-- date", "lua/cold_word_drop/filter.lua": "-- filter",
                                           "lua/lunar.db": "\u{0}db", "lua/LICENSE": "rime-ice's LICENSE (stand-in)"]
            for (path, text) in files.merging(extra, uniquingKeysWith: { $1 }) { try BundleAuditRig.write(text, to: data.appendingPathComponent(path)) }
            let out = sandbox.appendingPathComponent("out-\(UUID().uuidString)/zh-pinyin-1.1.0.tar.xz")
            let run = try BundleAuditRig.run(Self.root.appendingPathComponent("Scripts/make-language-pack.sh"),
                                          [data.path, "zh-pinyin", "1.1.0", "0.7.7", "rime-ice test", "https://example.com/zh-pinyin-1.1.0.tar.xz", out.path])
            return (run, out)
        }
        let (run, out) = try pack([:])
        try #require(run.status == 0, "make-language-pack.sh: \(run.output)")
        let list = try BundleAuditRig.run(URL(fileURLWithPath: "/usr/bin/tar"), ["-tJf", out.path])
        let entries = Set(list.output.components(separatedBy: "\n").map { $0.hasPrefix("./") ? String($0.dropFirst(2)) : $0 })
        for path in ["lua/date_translator.lua", "lua/cold_word_drop/filter.lua", "lua/lunar.db", "lua/LICENSE"] {
            #expect(entries.contains(path), "the archive has \(path)")
        }
        for (what, extra) in [("a dylib", ["lua/evil.dylib": "MZ"]), ("a shell script", ["lua/x.sh": "#!/bin/sh\n"])] {
            let (refused, _) = try pack(extra)
            #expect(refused.status != 0, "make-language-pack.sh packs \(what) in lua/: \(refused.output)")
        }
    }

    // MARK: The docs (R2, R5)

    /// THIRD_PARTY_NOTICES.md lists every Lua file (rime-ice's 29, its lunar.db; the app's own aux_code.lua and
    /// allinoneime_removed.lua) with its licence and where it goes.
    @Test func theNoticesListEveryLuaFile() throws {
        let notices = try read("THIRD_PARTY_NOTICES.md")
        var unlisted: [String] = []
        for script in BundleAuditRig.rimeIceScripts {
            let name = (script as NSString).lastPathComponent
            let listed = notices.contains(script) || (script.hasPrefix("cold_word_drop/") && notices.contains("cold_word_drop") && notices.contains(name))
            if !listed { unlisted.append(script) }
        }
        for name in ["lunar.db", "aux_code.lua", "allinoneime_removed.lua"] where !notices.contains(name) { unlisted.append(name) }
        #expect(unlisted.isEmpty, "THIRD_PARTY_NOTICES.md doesn't list \(unlisted)")
    }

    /// THIRD_PARTY_NOTICES.md no longer puts rime-ice's Lua in the app: its section says the pack, not
    /// `Contents/SharedSupport/rime-lua`, and its table row no longer says "Lua scripts in the app".
    @Test func theNoticesPutRimeIcesLuaInThePack() throws {
        // Booleans, not the text: a failed expectation would print the whole file.
        let notices = try read("THIRD_PARTY_NOTICES.md")
        let start = try #require(notices.range(of: "\n## rime-ice\n"), "THIRD_PARTY_NOTICES.md's rime-ice section")
        let rest = notices[start.upperBound...]
        let section = String(rest[..<(rest.range(of: "\n## ")?.lowerBound ?? rest.endIndex)])
        let sectionSaysApp = section.contains("Contents/SharedSupport/rime-lua")
        let sectionSaysPack = section.contains("pack")
        #expect(!sectionSaysApp, "THIRD_PARTY_NOTICES.md's rime-ice section still places its Lua in the app (Contents/SharedSupport/rime-lua)")
        #expect(sectionSaysPack, "THIRD_PARTY_NOTICES.md's rime-ice section says what the pack has")
        let rows = notices.components(separatedBy: "\n").filter { $0.hasPrefix("| rime-ice") && $0.contains("Lua scripts in the app") }
        #expect(rows.isEmpty, "THIRD_PARTY_NOTICES.md's table still says rime-ice's \"Lua scripts in the app\"")
    }

    /// The READMEs no longer say that a pack never has code, nor that a newer pack comes only when asked for: the Chinese
    /// pack has rime-ice's Lua now, and updates itself.
    @Test func theReadmesSayWhatThePackCarriesAndThatItUpdatesItself() throws {
        // Booleans, not the text: a failed expectation would print the whole paragraph.
        let english = try read("README.md")
        let neverCode = english.contains("A pack is data only (dictionaries, tables and schemas, never code)")
        let onlyWhenAsked = english.contains("A newer version of a pack is downloaded only when you ask")
        #expect(!neverCode, "README.md still says a pack is data only, never code (the Chinese pack has rime-ice's Lua)")
        #expect(!onlyWhenAsked, "README.md still says a newer pack is downloaded only when you ask (the Chinese pack updates itself)")
        let chinese = try read("README.zh-CN.md")
        let noCode = chinese.contains("语言包只有数据（词库、表和方案，不含代码）")
        let onlyAsked = chinese.contains("语言包的新版本只在你要的时候下载")
        #expect(!noCode, "README.zh-CN.md still says a pack has no code (不含代码)")
        #expect(!onlyAsked, "README.zh-CN.md still says a newer pack comes only when asked for (只在你要的时候下载)")
    }

    /// The disk image copies no licence of what the app no longer carries: rime-ice's (LICENSE-rime-ice-GPL-3.0.txt),
    /// and its ReadMe no longer names it or rime-ice's Lua scripts.
    @Test func theDiskImageCarriesNoRimeIceLicence() throws {
        let script = try read("Scripts/make-dmg.sh")
        let copies = script.components(separatedBy: "\n").filter {
            $0.trimmingCharacters(in: .whitespaces).hasPrefix("cp ") && ($0.contains("rime-data/LICENSE") || $0.contains("LICENSE-rime-ice"))
        }
        #expect(copies.isEmpty, "Scripts/make-dmg.sh still copies rime-ice's licence: \(copies)")
        let readme = try read("Resources/DMG-ReadMe.txt")
        let names = readme.contains("LICENSE-rime-ice") || readme.contains("rime-ice's Lua scripts")
        #expect(!names, "Resources/DMG-ReadMe.txt still names rime-ice's Lua scripts or their licence file")
    }

    /// A changelog fragment (changes/<slug>.md, rule 15; once released, 0.7.7's dated section of the changelog) says
    /// rime-ice's Lua moved to the pack, and one that the Chinese pack now updates itself.
    @Test func aChangelogFragmentSaysSo() throws {
        let folder = Self.root.appendingPathComponent("changes", isDirectory: true)
        let pending = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasSuffix(".md") && $0 != "README.md" }
            .compactMap { try? String(contentsOf: folder.appendingPathComponent($0), encoding: .utf8) }
        // Released: the fragments are in the dated section of the release that shipped them (0.7.7, this contract's), not
        // always the newest. Read both, not one or the other: other changes' fragments (rule 15) are in changes/ whenever
        // one is on its way.
        let released = try read("CHANGELOG.md").components(separatedBy: "\n## ").dropFirst()
            .filter { $0.hasPrefix("0.7.7 ") && $0.prefix { $0 != "\n" }.range(of: #"\d{4}-\d{2}-\d{2}"#, options: .regularExpression) != nil }
        let fragments = pending + released
        #expect(fragments.contains { $0.contains("Lua") }, "no changelog fragment says where rime-ice's Lua went")
        let updates = fragments.contains { text in
            text.contains("pack") && ["automatic", "itself", "in the background", "on its own", "unasked", "silently"].contains { text.contains($0) }
        }
        #expect(updates, "no changelog fragment says the Chinese pack updates itself")
    }
}
