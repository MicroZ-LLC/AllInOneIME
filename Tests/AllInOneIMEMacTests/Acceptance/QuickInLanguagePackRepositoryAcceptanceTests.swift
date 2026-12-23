import AllInOneIMECore
import Darwin
import Foundation
import Testing

private final class BuildReplay {
    struct PackCommand {
        let text: String
        let environment: [String: String]
        let arguments: [String]
        let files: [String: String]
    }

    let root: String
    private(set) var files: [String: String] = [:]
    private(set) var directories: Set<String> = []
    private(set) var landed: [(path: String, label: String)] = []
    private(set) var packCommand: PackCommand?
    private var cwd: String

    init(root: String) {
        self.root = root
        cwd = root
    }

    static func name(of label: String) -> String {
        String(label.split(separator: "/").last ?? Substring(label))
    }

    static func logicalLines(_ output: String) -> [String] {
        var lines: [String] = [], current = ""
        for line in output.components(separatedBy: "\n") {
            if line.hasSuffix("\\") {
                current += String(line.dropLast()) + " "
            } else {
                lines.append(current + line)
                current = ""
            }
        }
        if !current.isEmpty { lines.append(current) }
        return lines.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private static func closing(_ chars: [Character], from start: Int) -> Int {
        var depth = 0, index = start, quote: Character?
        while index < chars.count {
            let char = chars[index]
            if let open = quote {
                if char == "\\", open == "\"" { index += 2; continue }
                if char == open { quote = nil }
            } else if char == "'" || char == "\"" {
                quote = char
            } else if char == "(" {
                depth += 1
            } else if char == ")" {
                depth -= 1
                if depth == 0 { return index }
            }
            index += 1
        }
        return chars.count - 1
    }

    static func statements(_ line: String) -> [String] {
        let chars = Array(line)
        var result: [String] = [], current = "", quote: Character?, index = 0
        func flush() {
            let trimmed = current.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty { result.append(trimmed) }
            current = ""
        }
        while index < chars.count {
            let char = chars[index]
            let next: Character? = index + 1 < chars.count ? chars[index + 1] : nil
            if let open = quote {
                if char == "\\", open == "\"", let next { current += String([char, next]); index += 2; continue }
                if char == "$", next == "(", open == "\"" {
                    let end = closing(chars, from: index + 1)
                    current += String(chars[index...end]); index = end + 1; continue
                }
                if char == open { quote = nil }
                current.append(char); index += 1; continue
            }
            switch char {
            case "\\":
                current.append(char)
                if let next { current.append(next) }
                index += 2
            case "'", "\"":
                quote = char; current.append(char); index += 1
            case "$" where next == "(":
                let end = closing(chars, from: index + 1)
                current += String(chars[index...end]); index = end + 1
            case ";":
                flush(); index += 1
            case "&" where next == "&":
                flush(); index += 2
            case "|":
                flush(); index += next == "|" ? 2 : 1
            default:
                current.append(char); index += 1
            }
        }
        flush()
        return result
    }

    static func words(_ statement: String) -> [String] {
        let chars = Array(statement)
        var words: [String] = [], current = "", inWord = false, quote: Character?, index = 0
        while index < chars.count {
            let char = chars[index]
            let next: Character? = index + 1 < chars.count ? chars[index + 1] : nil
            if char == "$", next == "(", quote != "'" {
                let end = closing(chars, from: index + 1)
                current += String(chars[index...end]); inWord = true; index = end + 1; continue
            }
            if quote == "'" {
                if char == "'" { quote = nil } else { current.append(char) }
                index += 1; continue
            }
            if quote == "\"" {
                if char == "\\", let next, "\"\\$`".contains(next) { current.append(next); index += 2; continue }
                if char == "\"" { quote = nil } else { current.append(char) }
                index += 1; continue
            }
            if char == " " || char == "\t" {
                if inWord { words.append(current); current = ""; inWord = false }
            } else if char == "'" || char == "\"" {
                quote = char; inWord = true
            } else if char == "\\" {
                if let next { current.append(next) }
                inWord = true; index += 1
            } else {
                current.append(char); inWord = true
            }
            index += 1
        }
        if inWord { words.append(current) }
        var kept: [String] = [], skipNext = false
        for word in words {
            if skipNext { skipNext = false; continue }
            if [">", ">>", "<", "1>", "2>", "2>>", "&>"].contains(word) { skipNext = true; continue }
            if word.hasPrefix(">") || word.hasPrefix("<") || word.hasPrefix("2>") || word.hasPrefix("1>") || word.hasPrefix("&>") { continue }
            kept.append(word)
        }
        return kept
    }

    private func resolve(_ path: String) -> String {
        let absolute = path.hasPrefix("/") ? path : cwd + "/" + path
        var parts: [Substring] = []
        for part in absolute.split(separator: "/") {
            if part == "." { continue }
            if part == ".." { _ = parts.popLast(); continue }
            parts.append(part)
        }
        return "/" + parts.joined(separator: "/")
    }

    private func isDirectory(_ path: String) -> Bool {
        if directories.contains(path) || files.keys.contains(where: { $0.hasPrefix(path + "/") }) { return true }
        var isDir: ObjCBool = false
        return path.hasPrefix(root + "/") && FileManager.default.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue
    }

    private func label(of path: String) -> String? {
        if let label = files[path] { return label }
        var isDir: ObjCBool = false
        guard path.hasPrefix(root + "/"), FileManager.default.fileExists(atPath: path, isDirectory: &isDir), !isDir.boolValue
        else { return nil }
        return "repo:" + path.dropFirst(root.count)
    }

    private func subtree(_ path: String) -> [(relative: String, label: String)] {
        var tree: [(relative: String, label: String)] = files.filter { $0.key.hasPrefix(path + "/") }
            .map { (relative: String($0.key.dropFirst(path.count + 1)), label: $0.value) }
        if tree.isEmpty, path.hasPrefix(root + "/"), let walker = FileManager.default.enumerator(atPath: path) {
            for case let relative as String in walker {
                var isDir: ObjCBool = false
                if FileManager.default.fileExists(atPath: path + "/" + relative, isDirectory: &isDir), !isDir.boolValue {
                    tree.append((relative, "repo:" + path.dropFirst(root.count) + "/" + relative))
                }
            }
        }
        return tree.sorted { $0.relative < $1.relative }
    }

    private func put(_ path: String, _ label: String) {
        for key in files.keys where key.hasPrefix(path + "/") { files[key] = nil }
        files[path] = label
        landed.append((path, label))
    }

    private func remove(_ pattern: String) {
        let glob = pattern.contains("*") || pattern.contains("?") || pattern.contains("[")
        for key in Array(files.keys) {
            let hit = glob ? fnmatch(pattern, key, 0) == 0 : key == pattern || key.hasPrefix(pattern + "/")
            if hit { files[key] = nil }
        }
        directories = directories.filter { !(glob ? fnmatch(pattern, $0, 0) == 0 : $0 == pattern || $0.hasPrefix(pattern + "/")) }
    }

    func replay(_ output: String) {
        for line in Self.logicalLines(output) { run(Self.statements(line)) }
    }

    private func run(_ statements: [String]) {
        var index = 0
        while index < statements.count {
            let statement = statements[index]
            guard statement.hasPrefix("for ") else { perform(statement); index += 1; continue }
            let header = Self.words(statement)
            var body: [String] = [], depth = 1, end = index + 1
            while end < statements.count {
                var item = statements[end]
                if item.hasPrefix("for ") { depth += 1 }
                if item == "done" || item.hasPrefix("done ") { depth -= 1; if depth == 0 { break } }
                if body.isEmpty, item.hasPrefix("do ") { item = String(item.dropFirst(3)) }
                body.append(item)
                end += 1
            }
            if header.count >= 3, header[2] == "in" {
                let variable = NSRegularExpression.escapedPattern(for: header[1])
                for value in header.dropFirst(3) {
                    run(body.map {
                        $0.replacingOccurrences(of: "\\$\\{\(variable)\\}|\\$\(variable)(?![A-Za-z0-9_])", with: value,
                                                options: .regularExpression)
                    })
                }
            }
            index = end + 1
        }
    }

    private func perform(_ statement: String) {
        var words = Self.words(statement)
        while let first = words.first, ["then", "else", "do", "{", "(", "!", "if", "elif", "while", "until"].contains(first) {
            words.removeFirst()
        }
        var environment: [String: String] = [:]
        while let first = words.first, let equals = first.firstIndex(of: "="),
              first[..<equals].allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }), !first[..<equals].isEmpty {
            environment[String(first[..<equals])] = String(first[first.index(after: equals)...])
            words.removeFirst()
        }
        guard let command = words.first else { return }
        let args = Array(words.dropFirst())
        switch (command as NSString).lastPathComponent {
        case "mkdir": for path in args where !path.hasPrefix("-") { directories.insert(resolve(path)) }
        case "rm": for path in args where !path.hasPrefix("-") { remove(resolve(path)) }
        case "touch": for path in args where !path.hasPrefix("-") && files[resolve(path)] == nil { put(resolve(path), "touch:/" + path) }
        case "cd": if let path = args.first { cwd = resolve(path) }
        case "curl": download(args)
        case "cp", "install": copy(args, merge: false)
        case "ditto": if !args.contains(where: { ["-c", "-x", "-k", "-ck", "-xk"].contains($0) }) { copy(args, merge: true) }
        case "mv":
            let operands = args.filter { !$0.hasPrefix("-") }
            copy(["-R"] + operands, merge: false)
            for source in operands.dropLast() { remove(resolve(source)) }
        case "rsync": rsync(args)
        case "tar": untar(args)
        default:
            if command.hasSuffix("make-language-pack.sh"), args.count >= 7, args[1] == LanguagePack.chinesePinyin.id {
                packCommand = PackCommand(text: statement, environment: environment, arguments: args, files: files)
            }
        }
    }

    private func download(_ args: [String]) {
        var output: String?, url: String?, index = 0
        while index < args.count {
            if args[index] == "-o" || args[index] == "--output", index + 1 < args.count {
                output = args[index + 1]; index += 2; continue
            }
            if url == nil, args[index].contains("://") { url = args[index] }
            index += 1
        }
        if let output, let url { put(resolve(output), "url:" + url) }
    }

    private func copy(_ args: [String], merge: Bool) {
        var flags = "", operands: [String] = []
        for arg in args {
            if operands.isEmpty, arg.hasPrefix("-"), arg != "-" { flags += arg; continue }
            operands.append(arg)
        }
        guard operands.count >= 2, let last = operands.last else { return }
        let destination = resolve(last)
        let existed = isDirectory(destination)
        let intoFolder = existed || last.hasSuffix("/") || operands.count > 2
        let recursive = merge || flags.contains("R") || flags.contains("r") || flags.contains("a")
        for raw in operands.dropLast() {
            let source = resolve(raw)
            if let label = label(of: source) {
                put(intoFolder ? destination + "/" + (source as NSString).lastPathComponent : destination, label)
                continue
            }
            guard recursive else { continue }
            let base = merge || raw.hasSuffix("/") || !existed ? destination : destination + "/" + (source as NSString).lastPathComponent
            for (relative, label) in subtree(source) { put(base + "/" + relative, label) }
        }
    }

    private func rsync(_ args: [String]) {
        var excluded: [String] = [], operands: [String] = [], index = 0
        while index < args.count {
            let arg = args[index]
            if arg == "--exclude" || arg == "--include" || arg == "--filter" || arg == "-e", index + 1 < args.count {
                if arg == "--exclude" { excluded.append(args[index + 1]) }
                index += 2; continue
            }
            if arg.hasPrefix("--exclude=") { excluded.append(String(arg.dropFirst("--exclude=".count))) }
            if !arg.hasPrefix("-") { operands.append(arg) }
            index += 1
        }
        guard operands.count >= 2, let last = operands.last else { return }
        let destination = resolve(last)
        func skipped(_ relative: String) -> Bool {
            excluded.contains { pattern in
                pattern.contains("/") ? fnmatch(pattern, relative, 0) == 0
                    : relative.split(separator: "/").contains { fnmatch(pattern, String($0), 0) == 0 }
            }
        }
        for raw in operands.dropLast() {
            let source = resolve(raw)
            let name = (source as NSString).lastPathComponent
            if let label = label(of: source) {
                if !skipped(name) { put(isDirectory(destination) || last.hasSuffix("/") ? destination + "/" + name : destination, label) }
                continue
            }
            let base = raw.hasSuffix("/") ? destination : destination + "/" + name
            for (relative, label) in subtree(source) where !skipped(raw.hasSuffix("/") ? relative : name + "/" + relative) {
                put(base + "/" + relative, label)
            }
        }
    }

    private func untar(_ args: [String]) {
        var extract = false, archive: String?, directory = cwd, strip = 0, members: [String] = [], index = 0
        while index < args.count {
            let arg = args[index]
            let value: String? = index + 1 < args.count ? args[index + 1] : nil
            if arg == "-C" || arg == "--directory" { directory = resolve(value ?? "."); index += 2; continue }
            if arg.hasPrefix("--directory=") { directory = resolve(String(arg.dropFirst("--directory=".count))) }
            if arg == "--strip-components" { strip = Int(value ?? "") ?? 0; index += 2; continue }
            if arg.hasPrefix("--strip-components=") { strip = Int(arg.dropFirst("--strip-components=".count)) ?? 0 }
            if arg == "-f" || arg == "--file" { archive = value; index += 2; continue }
            if arg == "--exclude" || arg == "--include" { index += 2; continue }
            if arg == "--extract" || arg == "--get" { extract = true }
            if arg.hasPrefix("--") { index += 1; continue }
            let letters = arg.drop { $0 == "-" }
            if (arg.hasPrefix("-") || index == 0), !letters.isEmpty, letters.allSatisfy(\.isLetter) {
                if letters.contains("c") || letters.contains("t") || letters.contains("O") { return }
                if letters.contains("x") { extract = true }
                if letters.contains("f") { archive = value; index += 2; continue }
                index += 1; continue
            }
            members.append(arg)
            index += 1
        }
        guard extract, let archive else { return }
        let name = (archive as NSString).lastPathComponent
        for member in members {
            let parts = member.split(separator: "/")
            guard parts.count > strip else { continue }
            put(directory + "/" + parts.dropFirst(strip).joined(separator: "/"), "tar:\(name)!/\(member)")
        }
    }
}

@Suite("GPL-header data in the Chinese pack, not the app: the build and the docs")
struct QuickInLanguagePackRepositoryAcceptanceTests {
    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    static let quickFiles = ["quick5.schema.yaml", "quick5.dict.yaml", "quick5.supplement.dict.yaml", "cangjie5.base.dict.yaml"]
    static var cangjieTable: String { ShapeCode.cangjie.table + ".txt" }
    static var cangjieTableInPack: String { ShapeCode.folder + "/" + cangjieTable }
    static var moved: Set<String> { Set(quickFiles + [cangjieTable]) }

    private func read(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
    }

    private struct Run {
        let status: Int32
        let output: String
        let errors: String
    }

    private static func run(_ executable: String, _ arguments: [String], in directory: URL, sandbox: URL,
                            environment extra: [String: String] = [:]) throws -> Run {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.currentDirectoryURL = directory
        var environment = ProcessInfo.processInfo.environment
        for key in ["MAKEFLAGS", "MFLAGS", "MAKELEVEL", "MAKEOVERRIDES", "GNUMAKEFLAGS", "ALLINONEIME_THIRDPARTY"] {
            environment[key] = nil
        }
        process.environment = environment.merging(extra) { $1 }
        let id = UUID().uuidString
        let out = sandbox.appendingPathComponent("\(id).out"), err = sandbox.appendingPathComponent("\(id).err")
        FileManager.default.createFile(atPath: out.path, contents: nil)
        FileManager.default.createFile(atPath: err.path, contents: nil)
        let outHandle = try FileHandle(forWritingTo: out), errHandle = try FileHandle(forWritingTo: err)
        defer { try? outHandle.close(); try? errHandle.close() }
        process.standardOutput = outHandle
        process.standardError = errHandle
        process.standardInput = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return Run(status: process.terminationStatus, output: try String(contentsOf: out, encoding: .utf8),
                   errors: try String(contentsOf: err, encoding: .utf8))
    }

    private static func sandbox() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("quickpack-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static func replay(_ target: String, sandbox: URL) throws -> BuildReplay {
        let make = try run("/usr/bin/make", ["-n", "-C", root.path, target,
                                             "ALLINONEIME_THIRDPARTY=\(sandbox.path)/ThirdParty", "BUILD_DIR=\(sandbox.path)/build"],
                           in: root, sandbox: sandbox)
        try #require(make.status == 0, "make -n \(target): \(make.errors)")
        let replay = BuildReplay(root: root.standardizedFileURL.path)
        replay.replay(make.output)
        return replay
    }

    private static func inBundle(_ path: String) -> Bool {
        path.split(separator: "/").contains { $0.hasSuffix(".app") }
    }

    @Test(arguments: ["app", "install"])
    func theAppBundleCarriesNoGPLHeaderData(target: String) throws {
        let sandbox = try Self.sandbox()
        defer { try? FileManager.default.removeItem(at: sandbox) }
        let replay = try Self.replay(target, sandbox: sandbox)
        let bundled = replay.landed.filter { Self.inBundle($0.path) }
        #expect(bundled.contains { $0.path.hasSuffix(".app/Contents/Info.plist") }, "the replay sees \(target) fill the bundle")
        #expect(bundled.contains { $0.label.hasPrefix("url:") || $0.label.hasPrefix("tar:") },
                "the replay sees the bundle take downloaded data (the shape codes' filter, Zhuyin's, OpenCC's…)")
        for name in Self.moved.sorted() {
            let found = bundled.filter { BuildReplay.name(of: $0.label) == name }.map { $0.path }
            #expect(found.isEmpty, "make \(target) puts \(name) (a GPL header, or what only it is for) in the bundle: \(found)")
        }
    }

    @Test func theChinesePackCarriesTheMovedFiles() throws {
        let sandbox = try Self.sandbox()
        defer { try? FileManager.default.removeItem(at: sandbox) }
        let replay = try Self.replay("pack", sandbox: sandbox)
        let pack = try #require(replay.packCommand, "make pack runs Scripts/make-language-pack.sh for \(LanguagePack.chinesePinyin.id)")

        let excluded = Set((pack.environment["EXCLUDE"] ?? "").split(separator: " ").map(String.init))
        #expect(excluded.isDisjoint(with: Self.moved), "make pack EXCLUDEs \(excluded.intersection(Self.moved).sorted())")

        let data = pack.arguments[0]
        for (path, label) in pack.files where path.hasPrefix(sandbox.path + "/") {
            let url = URL(fileURLWithPath: path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(label.utf8).write(to: url)
        }
        for name in LanguagePack.chinesePinyin.requiredFiles where name != "pack.json" {
            let url = URL(fileURLWithPath: data).appendingPathComponent(name)
            guard !FileManager.default.fileExists(atPath: url.path) else { continue }
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("rime-ice".utf8).write(to: url)
        }
        let script = try Self.run("/bin/sh", ["-c", pack.text], in: Self.root, sandbox: sandbox)
        try #require(script.status == 0, "the pack's script: \(script.errors)")
        let unpacked = sandbox.appendingPathComponent("unpacked", isDirectory: true)
        try FileManager.default.createDirectory(at: unpacked, withIntermediateDirectories: true)
        let tar = try Self.run("/usr/bin/tar", ["-xJf", pack.arguments[6], "-C", unpacked.path], in: sandbox, sandbox: sandbox)
        try #require(tar.status == 0, "the pack's archive: \(tar.errors)")

        func origin(_ relative: String) -> String? {
            try? String(contentsOf: unpacked.appendingPathComponent(relative), encoding: .utf8)
        }
        for name in Self.quickFiles {
            let label = origin(name)
            #expect(label.map(BuildReplay.name(of:)) == name, "the pack has \(name) at its top, from upstream (found: \(label ?? "nothing"))")
        }
        let table = origin(Self.cangjieTableInPack)
        #expect(table.map(BuildReplay.name(of:)) == Self.cangjieTable,
                "the pack has \(Self.cangjieTableInPack), from rime-lua-aux-code (found: \(table ?? "nothing"))")

        let walker = FileManager.default.enumerator(atPath: unpacked.path)
        let origins = (walker?.allObjects as? [String] ?? []).compactMap(origin)
        for repository in ["rime-quick", "rime-cangjie"] {
            for file in ["LICENSE", "AUTHORS"] {
                #expect(origins.contains { $0.contains(repository) && $0.hasSuffix("/" + file) }, "the pack has \(repository)'s \(file)")
            }
        }
    }

    @Test func theChinesePacksVersionGoesUp() throws {
        let sandbox = try Self.sandbox()
        defer { try? FileManager.default.removeItem(at: sandbox) }
        let pack = try #require(try Self.replay("pack", sandbox: sandbox).packCommand)
        let version = pack.arguments[2]
        #expect(SemVer.compare(version, "1.0.0") > 0, "the Chinese pack's version is \(version): above 0.7.6's 1.0.0")
        #expect(pack.arguments[5].contains("\(LanguagePack.chinesePinyin.id)-\(version)"), "its URL names it: \(pack.arguments[5])")
        #expect(pack.arguments[6].contains("\(LanguagePack.chinesePinyin.id)-\(version)"), "its archive names it: \(pack.arguments[6])")
    }

    @Test func theDiskImagesQuickLicenseComesFromWhatDepsFetches() throws {
        let sandbox = try Self.sandbox()
        defer { try? FileManager.default.removeItem(at: sandbox) }
        let replay = try Self.replay("deps", sandbox: sandbox)
        let script = try DiskImageScripts.copies().flatMap { $0.copies }.joined(separator: "\n")
        let copy = try NSRegularExpression(pattern: #"cp "\$thirdparty/([^"]+)" "\$stage/([^"]+)""#)
        let range = NSRange(script.startIndex..., in: script)
        let thirdParty = sandbox.appendingPathComponent("ThirdParty").path
        for match in copy.matches(in: script, range: range) {
            guard let source = Range(match.range(at: 1), in: script), let staged = Range(match.range(at: 2), in: script),
                  script[staged].contains("Quick") else { continue }
            let label = replay.files[thirdParty + "/" + script[source]]
            #expect(label?.hasSuffix("/LICENSE") == true, "\(script[staged]) is copied from \(script[source]), which make deps must fetch")
        }
        let readme = try read("Resources/DMG-ReadMe.txt")
        let named = try NSRegularExpression(pattern: #"LICENSE-[A-Za-z0-9.-]*Quick[A-Za-z0-9.-]*\.txt"#)
        for match in named.matches(in: readme, range: NSRange(readme.startIndex..., in: readme)) {
            guard let name = Range(match.range, in: readme) else { continue }
            #expect(script.contains("\"$stage/\(readme[name])\""), "the ReadMe names \(readme[name]): the disk image has it")
        }
    }

    @Test func theNoticesSayTheyAreInThePack() throws {
        let notices = try read("THIRD_PARTY_NOTICES.md")
        let inTheApp = notices.contains("Contents/SharedSupport/rime-quick")
        #expect(!inTheApp, "THIRD_PARTY_NOTICES.md still says Quick's data is in the app (Contents/SharedSupport/rime-quick)")
        let paragraphs = notices.components(separatedBy: "\n\n").flatMap { paragraph in
            paragraph.hasPrefix("|") ? paragraph.components(separatedBy: "\n") : [paragraph]
        }
        let header = paragraphs.filter {
            !$0.hasPrefix("|") && $0.contains("cangjie5.base.dict.yaml") && $0.contains(#"says "License: GPL""#)
        }
        let headerNoted = !header.isEmpty, headerSaysPack = header.contains { $0.contains("pack") }
        #expect(headerNoted, "THIRD_PARTY_NOTICES.md: the note on cangjie5.base.dict.yaml's header (\"License: GPL\") stays")
        #expect(headerSaysPack, "THIRD_PARTY_NOTICES.md: Quick's note says where the files are now: the Chinese pack")
        let table = "`\(Self.cangjieTable)`"
        let rowsInTheApp = notices.components(separatedBy: "\n")
            .filter { $0.hasPrefix("|") && $0.contains(table) && $0.contains("rime-aux-code/aux_code") }.count
        #expect(rowsInTheApp == 0, "THIRD_PARTY_NOTICES.md's table still places \(Self.cangjieTable) in the app's rime-aux-code/aux_code")
        let tableSaysPack = paragraphs.contains { $0.contains(table) && $0.contains("pack") }
        #expect(tableSaysPack, "THIRD_PARTY_NOTICES.md says the Cangjie table (\(Self.cangjieTable)) is in the pack")
    }

    @Test func theReadmesNoLongerSayTheAppCarriesQuick() throws {
        let english = try read("README.md").components(separatedBy: "\n").filter { $0.hasPrefix("- **Quick (Sucheng)**") }
        try #require(english.count == 1, "README.md's paragraph on Quick")
        let englishSaysApp = english[0].contains("the app carries")
        let englishSaysPack = english[0].contains("Chinese pack") || english[0].contains("Chinese language pack")
        #expect(!englishSaysApp, "README.md still says the app carries Quick's data (\"the app carries\")")
        #expect(englishSaysPack, "README.md: Quick's data comes with the Chinese pack")

        let chinese = try read("README.zh-CN.md").components(separatedBy: "\n").filter { $0.hasPrefix("- **速成**") }
        try #require(chinese.count == 1, "README.zh-CN.md's paragraph on Quick")
        let chineseSaysApp = chinese[0].contains("随 App 一起带着")
        let chineseSaysPack = chinese[0].contains("中文语言包")
        #expect(!chineseSaysApp, "README.zh-CN.md still says the app carries Quick's data (\"随 App 一起带着\")")
        #expect(chineseSaysPack, "README.zh-CN.md: Quick's data comes with the Chinese pack (中文语言包)")
    }

    @Test func theReleaseChecklistPublishesTheNewPack() throws {
        let readme = try read("README.md")
        let start = try #require(readme.range(of: "Releasing a version"), "README.md's release checklist")
        let rest = readme[start.upperBound...]
        let end = rest.range(of: "\n#")?.lowerBound ?? rest.endIndex
        let checklist = rest[..<end]
        for step in ["make pack", LanguagePack.chinesePinyin.id, "packs.json"] {
            let named = checklist.contains(step)
            #expect(named, "README.md's release checklist (\"Releasing a version\") doesn't name \(step)")
        }
    }
}
