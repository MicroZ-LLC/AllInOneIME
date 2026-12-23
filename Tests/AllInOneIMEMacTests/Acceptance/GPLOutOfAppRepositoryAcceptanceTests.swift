import Foundation
import Testing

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

    private static func dryRun(_ target: String, sandbox: URL) throws -> DryRun {
        let make = try BundleAuditRig.run(URL(fileURLWithPath: "/usr/bin/make"),
                                       ["-n", "-C", root.path, target, "ALLINONEIME_THIRDPARTY=\(sandbox.path)/ThirdParty",
                                        "BUILD_DIR=\(sandbox.path)/build"])
        try #require(make.status == 0, "make -n \(target): \(make.output.suffix(1500))")
        return DryRun(make.output)
    }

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
        #expect(intoBundle.contains { $0.2.contains("/Contents/SharedSupport/") }, "make -n app fills the bundle's SharedSupport")
        let ownLua = intoBundle.flatMap(\.1).map { ($0 as NSString).lastPathComponent }
        #expect(ownLua.contains("allinoneime_removed.lua") && ownLua.contains("aux_code.lua"), "the app keeps its own Lua: \(ownLua)")

        let rimeIce = intoBundle.filter { $0.1.contains { $0 == rimeData || $0.hasPrefix(rimeData + "/") } }
        #expect(rimeIce.isEmpty, "make app copies rime-ice's data folder into the bundle: \(rimeIce.map { $0.0.words.joined(separator: " ") })")
        let lunar = intoBundle.filter { ($0.1 + [$0.2]).contains { $0.hasSuffix("lunar.db") } }
        #expect(lunar.isEmpty, "make app puts lunar.db in the bundle: \(lunar.map { $0.0.words.joined(separator: " ") })")
    }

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

    @Test(.enabled(if: UnpackedChinesePack.runs, "needs the Chinese pack (make deps)"))
    func theChinesePackHasRimeIcesLua() throws {
        for path in ["lua/date_translator.lua", "lua/lunar.lua", "lua/search.lua", "lua/cold_word_drop/filter.lua", "lua/lunar.db",
                     "default.yaml", "rime_ice.schema.yaml", "build/rime_ice.table.bin", "quick5.schema.yaml"] {
            #expect(UnpackedChinesePack.has(path), "the Chinese pack has \(path)")
        }
        let missing = BundleAuditRig.rimeIceScripts.filter { !UnpackedChinesePack.has("lua/\($0)") }
        #expect(missing.isEmpty, "the Chinese pack lacks rime-ice's \(missing)")
        let licence = try #require(UnpackedChinesePack.bytes("LICENSE"), "rime-ice's LICENSE is in the pack")
        let lua = UnpackedChinesePack.data.appendingPathComponent("lua", isDirectory: true)
        let besideThem = ((try? FileManager.default.subpathsOfDirectory(atPath: lua.path)) ?? []).filter {
            (try? Data(contentsOf: lua.appendingPathComponent($0))) == licence
        }
        #expect(!besideThem.isEmpty, "rime-ice's LICENSE is in the pack's lua/, beside the scripts")
    }

    @Test func theNoticesListEveryLuaFileOfTheAppAndStopRimeIces() throws {
        let sandbox = try BundleAuditRig.sandbox("gpl-out-notices")
        defer { try? FileManager.default.removeItem(at: sandbox) }
        let notices = try read("THIRD_PARTY_NOTICES.md"), bundle = sandbox.path + "/build/AllInOneIME.app"
        let copied = try Self.dryRun("app", sandbox: sandbox).statements.compactMap(DryRun.copy).filter { $0.destination.hasPrefix(bundle) }
        let lua = Set(copied.flatMap { $0.sources }.filter { $0.hasSuffix(".lua") }.map { ($0 as NSString).lastPathComponent })
        try #require(lua.isSuperset(of: ["aux_code.lua", "allinoneime_removed.lua"]), "make -n app copies the app's own Lua: \(lua)")
        let unlisted = lua.filter { !notices.contains("\n| `\($0)` | ") }.sorted()
        #expect(unlisted.isEmpty, "THIRD_PARTY_NOTICES.md has no row for the app's \(unlisted)")

        let list = try #require(notices.components(separatedBy: "```bundle-licenses\n").last?.components(separatedBy: "\n```").first)
        let stopped = Set(list.components(separatedBy: "\n").map { $0.split(separator: " ").map(String.init) }
            .filter { $0.count > 1 && $0[0] == "GPL-3.0" }.map { $0[1] })
        let named = BundleAuditRig.rimeIceScripts.map { $0.hasPrefix("cold_word_drop/") ? "*/cold_word_drop/" : "*/\($0)" } + ["*/lunar.db"]
        let letIn = named.filter { !stopped.contains($0) }
        #expect(letIn.isEmpty, "the audit's list in THIRD_PARTY_NOTICES.md lets rime-ice's \(letIn) into the app")
        let pointsThere = notices.contains("https://github.com/MicroZ-LLC/AllInOneIME-languages/blob/main/NOTICES.md")
        #expect(pointsThere, "THIRD_PARTY_NOTICES.md says where the Chinese pack's scripts are listed")
    }

    @Test func theNoticesPutRimeIcesLuaInThePack() throws {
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

    @Test func theReadmesSayWhatThePackCarriesAndThatItUpdatesItself() throws {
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

    @Test func aChangelogFragmentSaysSo() throws {
        let folder = Self.root.appendingPathComponent("changes", isDirectory: true)
        let pending = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasSuffix(".md") && $0 != "README.md" }
            .compactMap { try? String(contentsOf: folder.appendingPathComponent($0), encoding: .utf8) }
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
