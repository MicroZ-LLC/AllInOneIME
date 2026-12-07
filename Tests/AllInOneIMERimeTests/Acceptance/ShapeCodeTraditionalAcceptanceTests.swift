import AllInOneIMECore
import AllInOneIMETestSupport
@testable import AllInOneIMERime
import Foundation
import Testing
#if canImport(Darwin)
import Darwin
#endif

// Acceptance for shape codes (辅助码 / 形码筛选) with Traditional characters (Settings → Input → Chinese → Characters:
// Traditional, Taiwan or Hong Kong) on the real rime-ice data and librime, written from the spec alone, independent of
// the implementation (AGENTS.md rule 11: the implementer doesn't edit it). The spec (PR #182): with Traditional
// characters, in full pinyin and in Microsoft Shuangpin, for each table the app ships, a pinyin, "`" and that table's
// real code for a character narrows the candidates, the character's Traditional glyph is among them, and picking it
// puts it in. Before the fix, Wubi 86's and Xiaohe's (tables of Simplified glyphs) left no matching candidate: e.g.
// `yu`qg` with Taiwan's characters had no 魚.
//
// Each table runs in a process and a temporary Rime folder of its own (librime starts once per process), set up as the
// app sets it up (as ShapeCodeAcceptanceTests.swift does): the Chinese pack (rime-ice's data, linked), the app's
// scripts, what the app carries for shape codes, the patches it writes for the settings, the schema list, the app's
// OpenCC data. Taiwan first, then Hong Kong and Simplified again, each deployed again without a restart.
//
// The codes are the tables' (HowcanoeWang/rime-lua-aux-code at f9780033396f8998697c2a004d40bd543c46308b, aux_code/*.txt,
// line numbers below), checked on 2026-12-05 against rime-ice 2026.06.30, librime 1.16.1 and its OpenCC data (the
// Makefile's pins). Wubi 86's and Xiaohe's tables have no 魚, only 鱼: their code is the Simplified glyph's. Moqi's and
// Cangjie's have both, each its own code: theirs is the code of the glyph shown. Expected API is in the adapter below,
// and nowhere else.

// MARK: - Adapter: the implementation's names this file assumes (retarget here only)

private enum TraditionalShapeCodeAdapter {
    /// The tables Settings offers, by `Config.shapeCode`'s value.
    static let shipped = ["moqi", "flypy", "wubi86", "cangjie"]

    /// `config` with shape codes `table` and `characters`.
    static func set(_ table: String, characters: ChineseCharacters, scheme: PinyinScheme, in config: inout Config) {
        config.shapeCode = table
        config.chineseCharacters = characters
        config.pinyinScheme = scheme.setting
    }

    /// Where `make deps` puts what the app carries for shape codes: `lua/aux_code.lua` and the tables, `aux_code/`.
    static let data = RimeFixture.thirdParty.appendingPathComponent("rime-aux-code")
    static let openCC = RimeFixture.thirdParty.appendingPathComponent("opencc")

    static var dataAvailable: Bool {
        FileManager.default.fileExists(atPath: data.appendingPathComponent("lua/aux_code.lua").path)
            && FileManager.default.fileExists(atPath: data.appendingPathComponent("aux_code").path)
            && FileManager.default.fileExists(atPath: openCC.appendingPathComponent("s2twp.json").path)
    }

    /// The app's shape-code files where librime finds them, as `RimeStartup` puts them: the Lua among the app's scripts
    /// (`code`, which the pack's `lua/` links to), the tables' folder linked into the Chinese pack.
    static func install(store: LanguagePackStore, code: URL) throws {
        let lua = code.appendingPathComponent("aux_code.lua")
        if !FileManager.default.fileExists(atPath: lua.path) {
            try FileManager.default.copyItem(at: data.appendingPathComponent("lua/aux_code.lua"), to: lua)
        }
        try store.linkData(.chinesePinyin, from: data, names: ["aux_code"])
    }

    /// The patches the app writes for `config` (`RimeStartup` → `FuzzyPinyin.apply`), what the write came to.
    static func writePatches(_ config: Config, pack: URL, user: URL) throws -> FuzzyPinyin.Outcome {
        try FuzzyPinyin.apply(config.fuzzyPinyin, characters: config.typedChinese, scheme: config.typedPinyin,
                              shapeCode: config.shapeCode.flatMap(ShapeCode.init(rawValue:)),
                              schema: pack.appendingPathComponent("rime_ice.schema.yaml"), userDir: user)
    }
}

// MARK: - The tables' codes

/// One table's code for a character "yu" lists, as the header says.
private struct TraditionalTableCase: Sendable {
    let table: String
    /// After "yu`" with Traditional characters (Taiwan's or Hong Kong's): lists 魚, which picking puts in.
    let traditional: String
    /// After "yu`" with Simplified characters, back from Traditional ones: lists 鱼.
    let simplified: String
}

private let traditionalTableCases = [
    // moqi_aux_code.txt: 魚=dh (36736), 鱼=da (36742).
    TraditionalTableCase(table: "moqi", traditional: "dh", simplified: "da"),
    // flypy_full.txt (鹤形): 鱼=da (7185); no 魚.
    TraditionalTableCase(table: "flypy", traditional: "da", simplified: "da"),
    // wubi86-code.txt: 鱼=qgf (4730); no 魚. The spec's own case: yu`qg → 魚.
    TraditionalTableCase(table: "wubi86", traditional: "qg", simplified: "qg"),
    // cangjie5_quick_code.txt: 魚=nf (64509), 鱼=nm (64536).
    TraditionalTableCase(table: "cangjie", traditional: "nf", simplified: "nm"),
]

// MARK: - Scenarios

private enum TraditionalShapeCodeRime {
    static let workerKey = "ALLINONEIME_SHAPE_CODE_TRADITIONAL_ACCEPTANCE_WORKER"
    static let rootKey = "ALLINONEIME_SHAPE_CODE_TRADITIONAL_ACCEPTANCE_ROOT"
    static var worker: String? { ProcessInfo.processInfo.environment[workerKey] }
    static var dataAvailable: Bool {
        ["rime_ice.schema.yaml", "double_pinyin_mspy.schema.yaml", "build/rime_ice.table.bin"].allSatisfy {
            FileManager.default.fileExists(atPath: RimeFixture.sharedData.appendingPathComponent($0).path)
        } && TraditionalShapeCodeAdapter.dataAvailable
    }

    static func run(_ scenario: String) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("shape-code-tc-rime-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let output = root.appendingPathComponent("worker-output.txt")
        FileManager.default.createFile(atPath: output.path, contents: nil)
        let handle = try FileHandle(forWritingTo: output)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: try #require(CommandLine.arguments.first))
        if let index = CommandLine.arguments.firstIndex(of: "--test-bundle-path"), index + 1 < CommandLine.arguments.count {
            let path = CommandLine.arguments[index + 1]
            process.arguments = ["--test-bundle-path", path, "--filter", "ShapeCodeTraditionalRimeAcceptanceWorker", path,
                                 "--testing-library", "swift-testing"]
        } else {
            process.arguments = ["--testing-library", "swift-testing", "--filter", "ShapeCodeTraditionalRimeAcceptanceWorker"]
        }
        var environment = ProcessInfo.processInfo.environment
        environment[workerKey] = scenario
        environment[rootKey] = root.path
        environment["ALLINONEIME_THIRDPARTY"] = RimeFixture.thirdParty.path
        process.environment = environment
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(300)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        process.waitUntilExit()
        let report = (try? String(contentsOf: output, encoding: .utf8)) ?? ""
        try #require(process.terminationReason == .exit && process.terminationStatus == 0, "\(scenario):\n\(report)")
        try #require(report.contains("SHAPE_CODE_TRADITIONAL_WORKER_FINISHED:\(scenario)"), "\(scenario) didn't run:\n\(report)")
    }

    // MARK: Setting up as the app does

    struct Folders {
        let root: URL
        let pack: URL
        let user: URL
        var store: LanguagePackStore { LanguagePackStore(directory: root.appendingPathComponent("LanguagePacks")) }
    }

    /// The Chinese pack in `root` as the app has it: rime-ice's data, the app's scripts, the shape-code files.
    static func prepare(_ root: URL) throws -> Folders {
        let removed = try String(contentsOf: RemovedCandidatesFilterRimeTests.script, encoding: .utf8)
        let pack = try RemovedCandidatesFilterRimeTests.pack(root, code: "rime-lua", script: removed)
        let folders = Folders(root: root, pack: pack, user: root.appendingPathComponent("Rime"))
        try TraditionalShapeCodeAdapter.install(store: folders.store, code: root.appendingPathComponent("rime-lua"))
        return folders
    }

    static func config(_ table: String, scheme: PinyinScheme, characters: ChineseCharacters) -> Config {
        var config = Config.default
        config.setOrder([Language.chinese, .english])
        TraditionalShapeCodeAdapter.set(table, characters: characters, scheme: scheme, in: &config)
        return config
    }

    /// What the app writes for `config`, then librime started on it, in full, with the app's OpenCC data.
    static func start(_ folders: Folders, _ config: Config) throws {
        _ = try TraditionalShapeCodeAdapter.writePatches(config, pack: folders.pack, user: folders.user)
        _ = try PinyinScheme.applySchemaList(config.typedPinyin, userDir: folders.user)
        try RimeService.shared.start(sharedDataDir: folders.pack, userDataDir: folders.user, logDir: nil, fullCheck: true,
                                     openCCDir: TraditionalShapeCodeAdapter.openCC)
        try #require(RimeService.shared.waitUntilReady(timeout: 180), "librime didn't deploy")
        try #require(RimeService.shared.deploymentStatus == .succeeded)
    }

    /// The settings changed: what the app writes for `config`, deployed again when that changed anything (no restart).
    static func change(_ folders: Folders, to config: Config) throws {
        let outcome = try TraditionalShapeCodeAdapter.writePatches(config, pack: folders.pack, user: folders.user)
        let listed = try PinyinScheme.applySchemaList(config.typedPinyin, userDir: folders.user)
        if outcome != .unchanged || listed == .written {
            RimeService.shared.redeploy()
            try #require(RimeService.shared.waitUntilReady(timeout: 180), "librime didn't deploy again")
            try #require(RimeService.shared.deploymentStatus == .succeeded)
        }
    }

    static func session(_ schema: String) throws -> RimeSession {
        let session = try #require(RimeService.shared.makeSession())
        try #require(session.selectSchema(schema), "couldn't select \(schema)")
        return session
    }

    /// Every candidate's text for `keys` typed afresh, page after page.
    static func list(_ keys: String, in session: RimeSession) -> [String] {
        session.clearComposition()
        for byte in keys.utf8 { _ = session.processKey(Int32(byte), mask: 0) }
        var texts: [String] = []
        for _ in 0..<80 {
            let snapshot = session.snapshot()
            texts += snapshot.candidates.map(\.text)
            if snapshot.isLastPage || snapshot.candidates.isEmpty { break }
            _ = session.processKey(RimeKey.pageDown, mask: 0)
        }
        session.clearComposition()
        return texts
    }

    /// The app's session typing on `session` with `config`, in a field whose app types the keys let through.
    static func host(_ session: RimeSession, _ config: Config) -> FakeHost {
        let fixed = config
        var services = SessionServices(loadSettings: { fixed })
        services.levelOne = { .engine(session) }
        let host = FakeHost(services: services)
        host.appTypesKeys = true
        host.focus()
        return host
    }

    static func rows(_ host: FakeHost) -> [String] { host.panel?.rows.map(\.text) ?? [] }

    // MARK: Each table: Taiwan, Hong Kong, then Simplified again

    static func tableScenario(_ table: TraditionalTableCase, root: URL) throws {
        let folders = try prepare(root)
        try start(folders, config(table.table, scheme: .microsoft, characters: .taiwan))
        for characters in [ChineseCharacters.taiwan, .hongkong] {
            if characters != .taiwan { try change(folders, to: config(table.table, scheme: .microsoft, characters: characters)) }
            let session = try session("rime_ice")
            for scheme in [PinyinScheme.full, .microsoft] {
                try #require(session.selectSchema(scheme.schema))
                try narrowsAndCommits(table, code: table.traditional, glyph: "魚", characters: characters, scheme: scheme,
                                      session: session)
            }
        }
        // Back to Simplified: the table's code for 鱼 lists 鱼 again, nothing of the Traditional order left.
        try change(folders, to: config(table.table, scheme: .microsoft, characters: .simplified))
        let session = try session("rime_ice")
        for scheme in [PinyinScheme.full, .microsoft] {
            try #require(session.selectSchema(scheme.schema))
            try narrowsAndCommits(table, code: table.simplified, glyph: "鱼", characters: .simplified, scheme: scheme,
                                  session: session)
        }
    }

    /// "yu", "`" and `code`: fewer candidates, all of them "yu"'s, `glyph` among them; picked, it is what reaches the field.
    static func narrowsAndCommits(_ table: TraditionalTableCase, code: String, glyph: String, characters: ChineseCharacters,
                                  scheme: PinyinScheme, session: RimeSession) throws {
        let name = "\(table.table), \(characters), \(scheme)"
        let yu = list("yu", in: session)
        try #require(yu.contains(glyph), "\(name): yu → \(yu.prefix(20))")
        let narrowed = list("yu`" + code, in: session)
        #expect(!narrowed.isEmpty, "\(name): yu`\(code) lists nothing")
        #expect(narrowed.count < yu.count && Set(narrowed).isSubset(of: Set(yu)),
                "\(name): yu`\(code) narrows yu's list: \(narrowed.prefix(20))")
        #expect(narrowed.contains(glyph), "\(name): yu`\(code) lists \(glyph): \(narrowed.prefix(20))")

        // Through the app's session: the glyph on the panel, picked with its digit, alone in the field.
        let host = host(session, config(table.table, scheme: scheme, characters: characters))
        host.type("yu`" + code)
        let shown = rows(host)
        let row = try #require(shown.firstIndex(of: glyph), "\(name): yu`\(code) shows \(glyph) on the panel: \(shown)")
        #expect(host.document.isEmpty, "\(name): nothing in the field before the pick: \(host.document)")
        host.type(String(row + 1))
        #expect(host.document == glyph && session.rawInput.isEmpty, "\(name): picked \(glyph): \(host.document)")
        session.clearComposition()
    }
}

@Suite(.serialized, .enabled(if: TraditionalShapeCodeRime.worker != nil))
struct ShapeCodeTraditionalRimeAcceptanceWorker {
    @Test func runScenario() throws {
        let scenario = try #require(TraditionalShapeCodeRime.worker)
        let root = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment[TraditionalShapeCodeRime.rootKey]))
        let table = try #require(traditionalTableCases.first { $0.table == scenario }, "no case for \(scenario)")
        try TraditionalShapeCodeRime.tableScenario(table, root: root)
        print("SHAPE_CODE_TRADITIONAL_WORKER_FINISHED:\(scenario)")
    }
}

@Suite(.serialized, .enabled(if: TraditionalShapeCodeRime.worker == nil),
       .enabled(if: TraditionalShapeCodeRime.dataAvailable || RimeFixture.dataRequired,
                "needs rime-ice's data, OpenCC's and the shape-code Lua and tables (make deps)"))
struct ShapeCodeTraditionalRimeAcceptanceTests {
    /// Each table shipped has its codes here, and none is left untested.
    @Test func everyTableShippedHasACase() {
        #expect(Set(TraditionalShapeCodeAdapter.shipped) == Set(traditionalTableCases.map(\.table)))
    }

    /// Per table, with Taiwan's and Hong Kong's characters, in full pinyin and Microsoft Shuangpin: "yu`" and the
    /// table's code narrows the list to 魚 among a few, and picking it puts 魚 in; Simplified again, 鱼 as before.
    @Test(arguments: TraditionalShapeCodeAdapter.shipped)
    func eachTableFindsTheTraditionalGlyph(_ table: String) throws {
        try TraditionalShapeCodeRime.run(table)
    }
}
