import AllInOneIMECore
import Foundation
import Testing

@Suite("The published Chinese pack: its pin, and what is gone from here")
struct PublishedPackPinAcceptanceTests {
    typealias Rig = PublishedPackRig

    static let gone: [(what: String, pattern: String)] = [
        ("the app's option that adopted a pack", "--adopt" + "-pack"),
        ("the targets that built packs", #"\bmake (-\S+ |deps )*(packs?|coding-packs)\b(?![-_/.])"#),
        ("the target that installed one", #"(?<![-\w])install"# + #"-pack\b"#),
        ("the script that made one", "make-language" + #"-pack\.sh"#),
        ("the script that wrote their index", "build-packs" + #"-index\.swift"#),
        ("their lowest app version", "PACK_MIN" + "_APP"),
    ]
    static let history = ["docs/readme/", "CHANGELOG", "changes/"]

    private static func read(_ path: String) throws -> String {
        try String(contentsOf: BundleAuditRig.root.appendingPathComponent(path), encoding: .utf8)
    }

    private static func exists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: BundleAuditRig.root.appendingPathComponent(path).path)
    }

    @Test func theMakefilePinsOnePackAsTheReleasePipelineReadsIt() throws {
        let version = try PackPin.value("PACK_VERSION"), sha256 = try PackPin.value("PACK_SHA256")
        let lines = try Self.read("Makefile").components(separatedBy: "\n")
        #expect(lines.filter { $0 == "PACK_VERSION := \(version)" }.count == 1, "one line, PACK_VERSION := X, with nothing after the version")
        #expect(version.range(of: #"^\d+\.\d+\.\d+$"#, options: .regularExpression) != nil, "the version of a published pack: \(version)")
        #expect(sha256.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil, "PACK_SHA256 is 64 hex digits, not \(sha256)")
    }

    @Test(arguments: [("quality.yml", 2), ("health.yml", 1)])
    func ciNamesItsThirdPartyFolderFromThePin(workflow: String, places: Int) throws {
        let pinned = try PackPin.settings(of: "PACK_VERSION") + PackPin.settings(of: "PACK_SHA256")
        let greps = try Self.read(".github/workflows/\(workflow)").components(separatedBy: "\n").filter { $0.contains("grep -E '") && $0.contains("shasum") }
        #expect(greps.count == places, "\(workflow) names the ThirdParty folder from the Makefile's pins: \(greps)")
        for line in greps {
            let pattern = try #require(line.components(separatedBy: "grep -E '").last?.components(separatedBy: "'").first)
            let grep = try BundleAuditRig.run(URL(fileURLWithPath: "/usr/bin/grep"), ["-E", pattern, PackPin.makefile.path])
            let named = grep.output.components(separatedBy: "\n")
            let both = pinned.count == 2 && pinned.allSatisfy { named.contains($0) }
            #expect(both, "\(workflow): another pack must give another folder: \(pattern)")
        }
    }

    @Test func nothingNamesWhatIsGone() throws {
        let patterns = try Self.gone.map { (what: $0.what, regex: try NSRegularExpression(pattern: $0.pattern)) }
        let words = [Data("pack".utf8), Data("PACK".utf8)]
        let files = try CoreSplit079AcceptanceTests.tracked(".")
        try #require(files.contains("Makefile") && files.contains("docs/development.md"))
        var found: [String] = []
        for path in files where !Self.history.contains(where: { path.hasPrefix($0) }) {
            guard let data = try? Data(contentsOf: BundleAuditRig.root.appendingPathComponent(path)),
                  words.contains(where: { data.range(of: $0) != nil }), let text = String(data: data, encoding: .utf8) else { continue }
            for (index, line) in text.components(separatedBy: "\n").enumerated() {
                let whole = NSRange(line.startIndex..., in: line)
                for pattern in patterns where pattern.regex.firstMatch(in: line, range: whole) != nil {
                    found.append("\(path):\(index + 1) names \(pattern.what)")
                }
            }
        }
        #expect(found.isEmpty, "packs are built and published in MicroZ-LLC/AllInOneIME-languages now: \(found)")
    }

    @Test(arguments: ["pack", "packs", "install" + "-pack", "coding-packs"])
    func makeHasNoTargetForPacks(target: String) throws {
        let run = try BundleAuditRig.run(URL(fileURLWithPath: "/usr/bin/make"), ["-n", "-C", BundleAuditRig.root.path, target])
        #expect(run.status != 0 && run.output.contains("No rule to make target"), "make \(target): \(run.output.suffix(800))")
    }

    @Test func thePackBuildsFilesAreGone() {
        for path in ["Scripts/make-language" + "-pack.sh", "Scripts/build-packs" + "-index.swift", "Resources/rime/default.custom.yaml"] {
            let left = Self.exists(path)
            #expect(!left, "\(path) belongs to the languages repository now")
        }
    }

    @Test func theAppHasNoOptionThatAdoptsAPack() throws {
        let main = try Self.read("Sources/AllInOneIME/main.swift")
        try #require(main.contains(#"case "--install-pack":"#), "main.swift reads the app's options")
        let adopts = main.contains("--adopt" + "-pack")
        #expect(!adopts, "main.swift still has the option that adopted a pack built here")
        let unknown = try #require(main.range(of: #"case let flag? where flag.hasPrefix("--"):"#), "main.swift has no answer to an unknown option")
        let answer = main[unknown.upperBound...].prefix(120)
        #expect(answer.contains("unknown option") && answer.contains("exit(2)"), "an unknown option is an error: \(answer)")
    }

    @Test(.enabled(if: UnpackedChinesePack.runs, "needs the Chinese pack (make deps)"))
    func theTestsTypeWithThePinnedPack() throws {
        let bytes = try #require(UnpackedChinesePack.bytes("pack.json"), "no pack.json in \(UnpackedChinesePack.data.path)")
        let manifest = try JSONDecoder().decode(LanguagePackManifest.self, from: bytes)
        let version = try PackPin.value("PACK_VERSION"), release = try Rig.release(listedIn: BundleAuditRig.root)
        #expect(manifest.id == LanguagePack.chinesePinyin.id && manifest.version == version, "rime-data is \(manifest), the Makefile pins \(version)")
        #expect(manifest.upstream == "rime-ice \(release)", "rime-data is \(manifest), the licence audit lists rime-ice \(release)")
    }

    @Test(.enabled(if: UnpackedChinesePack.runs, "needs the Chinese pack (make deps)"))
    func theAuditsListIsOfTheFilesInThePack() throws {
        let listed = try Self.read(Rig.list).components(separatedBy: "\n").filter { !$0.hasPrefix("#") && !$0.isEmpty }
            .reduce(into: [String: String]()) { files, line in files[String(line.dropFirst(66))] = String(line.prefix(64)) }
        try #require(listed.count > 50, "\(Rig.list) lists rime-ice's files")
        let other = listed.filter { path, sha256 in UnpackedChinesePack.bytes(path).map(Rig.sha256) != sha256 }.keys.sorted()
        #expect(other.isEmpty, "the pack's rime-ice files aren't those the audit stops by content: \(other.prefix(12))")
        let lua = try Rig.files(in: UnpackedChinesePack.data.appendingPathComponent("lua")).keys.map { "lua/\($0)" }.filter { $0 != "lua/LICENSE" }
        let unlisted = lua.filter { listed[$0] == nil }.sorted()
        #expect(!lua.isEmpty && unlisted.isEmpty, "code in the pack that the audit doesn't know: \(unlisted)")
    }

    @Test(.enabled(if: UnpackedChinesePack.runs, "needs the Chinese pack (make deps)"))
    func theFoldersBesideItHoldTheSameBytes() throws {
        let folders: [(String, [String])] = [("rime-quick", Rig.quickFiles), ("rime-aux-code", [ShapeCode.cangjie.tablePath]),
                                             ("rime-zhuyin", PinyinScheme.zhuyinData), ("rime-wubi", PinyinScheme.wubiData)]
        for (folder, names) in folders {
            let different = names.filter { name in
                let beside = try? Data(contentsOf: UnpackedChinesePack.thirdParty.appendingPathComponent("\(folder)/\(name)"))
                return beside == nil || beside != UnpackedChinesePack.bytes(name)
            }
            #expect(different.isEmpty, "\(folder) and rime-data have other bytes for \(different)")
        }
    }
}
