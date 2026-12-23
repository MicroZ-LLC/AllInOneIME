import AllInOneIMECore
import CryptoKit
import Foundation
import Testing

enum UnpackedChinesePack {
    static let thirdParty: URL = {
        let given = ProcessInfo.processInfo.environment["ALLINONEIME_THIRDPARTY"] ?? ""
        return given.isEmpty ? BundleAuditRig.root.appendingPathComponent("ThirdParty", isDirectory: true)
            : URL(fileURLWithPath: given, isDirectory: true)
    }()

    static let data = thirdParty.appendingPathComponent("rime-data", isDirectory: true)

    static var required: Bool { ProcessInfo.processInfo.environment["ALLINONEIME_REQUIRE_RIME_DATA"] == "1" }

    static var runs: Bool { required || has("pack.json") }

    static func has(_ path: String) -> Bool { FileManager.default.fileExists(atPath: data.appendingPathComponent(path).path) }

    static func bytes(_ path: String) -> Data? { try? Data(contentsOf: data.appendingPathComponent(path)) }
}

enum PackPin {
    static let makefile = BundleAuditRig.root.appendingPathComponent("Makefile")

    static func settings(of name: String) throws -> [String] {
        try String(contentsOf: makefile, encoding: .utf8).components(separatedBy: "\n").filter {
            $0.range(of: #"^\s*((override|export|private)\s+)*"# + name + #"\s*(:|::|\?|\+|!)?="#, options: .regularExpression) != nil
        }
    }

    static func value(_ name: String) throws -> String {
        let found = try settings(of: name)
        let only: String? = found.count == 1 ? found[0] : nil
        let line = try #require(only, "the Makefile should set \(name) once, not \(found.count) times: \(found)")
        let equals = try #require(line.firstIndex(of: "="), "\(line)")
        return line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces)
    }
}

struct PublishedPackRig {
    struct Pack {
        let version: String
        let archive: URL
        let sha256: String
        let files: [String: Data]
        let times: [String: Date]
    }

    struct FileState: Equatable {
        let bytes: Data
        let modified: Date
    }

    enum Stop: String, CaseIterable, Sendable {
        case fails, killed, runStopped, runKilled
    }

    static let list = "Scripts/rime-ice-files.sha256"
    static let listScript = "Scripts/rime-ice-sha256.sh"
    static let quickFiles: [String] = PinyinScheme.quickData
        + ["rime-quick/LICENSE", "rime-quick/AUTHORS", "rime-cangjie/LICENSE", "rime-cangjie/AUTHORS", ShapeCode.cangjie.tablePath]
    static let packFiles: [String] = quickFiles
        + ["default.yaml", "default.custom.yaml", "rime_ice.schema.yaml", "rime_ice.dict.yaml", "build/rime_ice.table.bin",
           "lua/date_translator.lua", "lua/cold_word_drop/filter.lua", "lua/lunar.db", "lua/LICENSE", "LICENSE"]
    static let appFiles: [String] = ["librime/dist/lib/librime.1.dylib", "opencc/TSCharacters.ocd2", "rime-zhuyin/rime-essay/AUTHORS",
                                     "rime-wubi/AUTHORS", "rime-aux-code/aux_code/moqi_aux_code.txt", "rime-aux-code/rime-wubi/AUTHORS"]
        + PinyinScheme.zhuyinData.map { "rime-zhuyin/\($0)" } + PinyinScheme.wubiData.map { "rime-wubi/\($0)" }

    let folder: URL
    let listed: String

    var checkout: URL { folder.appendingPathComponent("checkout", isDirectory: true) }
    var thirdParty: URL { folder.appendingPathComponent("ThirdParty", isDirectory: true) }
    var data: URL { thirdParty.appendingPathComponent("rime-data", isDirectory: true) }
    var downloads: URL { folder.appendingPathComponent("downloads", isDirectory: true) }
    var tools: URL { folder.appendingPathComponent("tools", isDirectory: true) }

    init() throws {
        folder = TestScratch.temporary("published-pack-\(UUID().uuidString)", isDirectory: true)
        listed = try Self.release(listedIn: BundleAuditRig.root)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        try addCheckout(checkout)
        for path in Self.appFiles { try BundleAuditRig.write("the app's \(path)\n", to: thirdParty.appendingPathComponent(path)) }
        for (name, script) in [("curl", Self.curl), ("tar", Self.tar), ("mv", Self.mv)] {
            let tool = tools.appendingPathComponent(name)
            try BundleAuditRig.write(script, to: tool)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
        }
    }

    static func release(listedIn checkout: URL) throws -> String {
        let lines = try String(contentsOf: checkout.appendingPathComponent(list), encoding: .utf8).components(separatedBy: "\n")
        let second = try #require(lines.dropFirst().first, "\(list) has no second line")
        let name = try #require(second.range(of: #"(?<=rime-ice-).+(?=-full\.zip)"#, options: .regularExpression),
                                "line 2 of \(list) doesn't name rime-ice's release zip: \(second)")
        return String(second[name])
    }

    static func sha256(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    func addCheckout(_ checkout: URL) throws {
        for path in ["Makefile", "Resources/Info.plist", Self.list, Self.listScript] {
            let copy = checkout.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: BundleAuditRig.root.appendingPathComponent(path), to: copy)
        }
    }

    func pack(_ version: String, holding inside: String? = nil, madeFrom upstream: String? = nil) throws -> Pack {
        let source = folder.appendingPathComponent("pack-\(UUID().uuidString)", isDirectory: true)
        let manifest = #"{"id":"zh-pinyin","upstream":"\#(upstream ?? "rime-ice \(listed)")","version":"\#(inside ?? version)"}"#
        var files = ["pack.json": Data("\(manifest)\n".utf8)]
        for path in Self.packFiles + ["only-in-\(version).yaml"] { files[path] = Data("\(path) of \(source.lastPathComponent)\n".utf8) }
        var times: [String: Date] = [:]
        for (index, file) in files.sorted(by: { $0.key < $1.key }).enumerated() {
            let url = source.appendingPathComponent(file.key), time = Date(timeIntervalSince1970: 1_780_000_000 + Double(index) * 60)
            try BundleAuditRig.write(file.value, to: url)
            try FileManager.default.setAttributes([.modificationDate: time], ofItemAtPath: url.path)
            times[file.key] = time
        }
        let archive = downloads.appendingPathComponent("zh-pinyin-\(version).tar.xz")
        let made = try BundleAuditRig.run(URL(fileURLWithPath: "/usr/bin/tar"), ["-cJf", archive.path, "-C", source.path, "."],
                                          environment: ["COPYFILE_DISABLE": "1"])
        try #require(made.status == 0, "the stand-in pack \(version): \(made.output)")
        return Pack(version: version, archive: archive, sha256: Self.sha256(try Data(contentsOf: archive)), files: files, times: times)
    }

    func pin(_ pack: Pack, in other: URL? = nil) throws {
        let makefile = (other ?? checkout).appendingPathComponent("Makefile")
        let lines = try String(contentsOf: makefile, encoding: .utf8).components(separatedBy: "\n").map { line -> String in
            if line.hasPrefix("PACK_VERSION ") { return "PACK_VERSION := \(pack.version)" }
            if line.hasPrefix("PACK_SHA256 ") { return "PACK_SHA256  := \(pack.sha256)" }
            return line
        }
        try Data(lines.joined(separator: "\n").utf8).write(to: makefile)
    }

    @discardableResult
    func make(_ target: String, in other: URL? = nil, sourceLocation: SourceLocation = #_sourceLocation) throws -> BundleAuditRig.Run {
        let here = other ?? checkout
        let environment = ["PATH": "\(tools.path):/usr/bin:/bin:/usr/sbin:/sbin", "PACK_RIG": tools.path,
                           "ALLINONEIME_THIRDPARTY": thirdParty.path]
        let run = try BundleAuditRig.run(URL(fileURLWithPath: "/usr/bin/make"), ["-C", here.path, target], in: here, environment: environment)
        let unprepared = log("unprepared")
        #expect(unprepared.isEmpty, "make \(target) downloads what no test prepared: \(unprepared)", sourceLocation: sourceLocation)
        return run
    }

    func install(_ pack: Pack, sourceLocation: SourceLocation = #_sourceLocation) throws {
        try pin(pack)
        let run = try make("deps", sourceLocation: sourceLocation)
        try #require(run.status == 0, "make deps with pack \(pack.version): \(run.output.suffix(1500))", sourceLocation: sourceLocation)
        try letAnHourPass()
    }

    func letAnHourPass() throws {
        for (name, file) in try Self.files(in: thirdParty) where file.modified > Date().addingTimeInterval(-600) {
            try FileManager.default.setAttributes([.modificationDate: file.modified.addingTimeInterval(-3600)],
                                                  ofItemAtPath: thirdParty.appendingPathComponent(name).path)
        }
    }

    func log(_ name: String) -> [String] {
        let text = (try? String(contentsOf: tools.appendingPathComponent("\(name).log"), encoding: .utf8)) ?? ""
        return text.split(separator: "\n").map(String.init)
    }

    func stop(_ tool: String, _ how: Stop) throws { try BundleAuditRig.write(how.rawValue, to: tools.appendingPathComponent("\(tool).stops")) }

    func goOn(_ tool: String) throws { try FileManager.default.removeItem(at: tools.appendingPathComponent("\(tool).stops")) }

    func listRimeIce(_ release: String) throws {
        let source = folder.appendingPathComponent("rime-ice-\(release)", isDirectory: true)
        for path in ["default.yaml", "rime_ice.schema.yaml", "lua/date_translator.lua"] {
            try BundleAuditRig.write("rime-ice \(release)'s \(path)\n", to: source.appendingPathComponent(path))
        }
        let zip = folder.appendingPathComponent("rime-ice-\(release)-full.zip")
        let zipped = try BundleAuditRig.run(URL(fileURLWithPath: "/usr/bin/zip"), ["-q", "-r", zip.path, "."], in: source)
        try #require(zipped.status == 0, "the stand-in for rime-ice's zip: \(zipped.output)")
        let listed = try BundleAuditRig.run(URL(fileURLWithPath: "/bin/bash"), ["-c", #""$0" "$1" >"$2""#, Self.listScript, zip.path, Self.list],
                                            in: checkout)
        try #require(listed.status == 0, "\(Self.listScript): \(listed.output)")
        try #require(try Self.release(listedIn: checkout) == release, "\(Self.listScript) writes the release in line 2")
    }

    static func files(in folder: URL) throws -> [String: FileState] {
        let names = (try? FileManager.default.subpathsOfDirectory(atPath: folder.path)) ?? []
        return try names.reduce(into: [:]) { found, name in
            let path = folder.appendingPathComponent(name).path
            let attributes = try FileManager.default.attributesOfItem(atPath: path)
            guard attributes[.type] as? FileAttributeType == .typeRegular else { return }
            found[name] = FileState(bytes: try Data(contentsOf: URL(fileURLWithPath: path)),
                                    modified: attributes[.modificationDate] as? Date ?? .distantPast)
        }
    }

    func inUse() throws -> [String: FileState] {
        try Self.files(in: thirdParty).filter { file in
            ["rime-data/", "rime-quick/", "rime-aux-code/", "rime-zhuyin/", "rime-wubi/"].contains { file.key.hasPrefix($0) }
        }
    }

    func expectAsBefore(_ before: [String: FileState], _ what: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let now = try inUse()
        let changed = Set(before.keys).union(now.keys).filter { before[$0] != now[$0] }.sorted()
        #expect(!before.isEmpty && changed.isEmpty, "\(what): changed or gone: \(changed.prefix(12))", sourceLocation: sourceLocation)
    }

    func expectInPlace(_ pack: Pack, sourceLocation: SourceLocation = #_sourceLocation) throws {
        var expected = pack.files
        for (folder, names) in [("rime-zhuyin", PinyinScheme.zhuyinData), ("rime-wubi", PinyinScheme.wubiData)] {
            for name in names { expected[name] = try Data(contentsOf: thirdParty.appendingPathComponent("\(folder)/\(name)")) }
        }
        let found = try Self.files(in: data)
        let wrong = Set(expected.keys).union(found.keys).filter { expected[$0] != found[$0]?.bytes }.sorted()
        #expect(wrong.isEmpty, "rime-data isn't pack \(pack.version) and the app's Zhuyin and Wubi files: \(wrong.prefix(12))",
                sourceLocation: sourceLocation)
        let left = try FileManager.default.contentsOfDirectory(atPath: thirdParty.path).filter { $0.hasPrefix("rime-data") && $0 != "rime-data" }
        #expect(left.isEmpty, "left beside rime-data: \(left)", sourceLocation: sourceLocation)
        try expectMadeFrom(pack, sourceLocation: sourceLocation)
    }

    func expectMadeFrom(_ pack: Pack, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let quick = try Self.files(in: thirdParty.appendingPathComponent("rime-quick"))
        let other = Set(Self.quickFiles).union(quick.keys).filter { quick[$0]?.bytes != pack.files[$0] || pack.files[$0] == nil }.sorted()
        #expect(other.isEmpty, "rime-quick isn't made of pack \(pack.version)'s files: \(other)", sourceLocation: sourceLocation)
        let table = ShapeCode.cangjie.tablePath
        let beside = try? Data(contentsOf: thirdParty.appendingPathComponent("rime-aux-code/\(table)"))
        #expect(beside == pack.files[table], "rime-aux-code/\(table) isn't pack \(pack.version)'s", sourceLocation: sourceLocation)
    }
}

extension PublishedPackRig {
    private static let curl = #"""
        #!/bin/sh
        printf '%s\n' "$*" >>"$PACK_RIG/curl.log"
        for word in "$@"; do
            [ "$last" != -o ] || to=$word
            case "$word" in https://*) file=$PACK_RIG/../downloads/${word##*/} ;; esac
            last=$word
        done
        [ -f "$file" ] && [ -n "$to" ] || { printf '%s\n' "$*" >>"$PACK_RIG/unprepared.log"; exit 22; }
        [ ! -f "$PACK_RIG/curl.stops" ] || { head -c 64 "$file" >"$to"; exit 18; }
        cp "$file" "$to"

        """#

    private static let tar = #"""
        #!/bin/sh
        printf '%s\n' "$*" >>"$PACK_RIG/tar.log"
        [ -f "$PACK_RIG/tar.stops" ] || exec /usr/bin/tar "$@"
        /usr/bin/tar "$@"
        for to in "$@"; do :; done
        rm -rf "$to/build" "$to/lua"
        echo half >"$to/half-unpacked"
        case "$(cat "$PACK_RIG/tar.stops")" in
        killed) kill -9 $$ ;;
        runStopped) kill -TERM "$PPID" ;;
        runKilled) kill -9 "$PPID" ;;
        esac
        exit 1

        """#

    private static let mv = #"""
        #!/bin/sh
        for to in "$@"; do :; done
        case "$to" in
        */rime-data)
            if how=$(cat "$PACK_RIG/mv.stops" 2>/dev/null); then
                rm -f "$PACK_RIG/mv.stops"
                [ "$how" != runKilled ] || kill -9 "$PPID"
                exit 1
            fi ;;
        esac
        exec /bin/mv "$@"

        """#
}
