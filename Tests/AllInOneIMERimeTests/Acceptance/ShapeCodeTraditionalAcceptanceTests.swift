import AllInOneIMECore
import AllInOneIMETestSupport
@testable import AllInOneIMERime
import Foundation
import Testing
#if canImport(Darwin)
import Darwin
#endif

private enum TraditionalShapeCodeAdapter {
    static let shipped = ["moqi", "flypy", "wubi86", "cangjie"]

    static func set(_ table: String, characters: ChineseCharacters, scheme: PinyinScheme, in config: inout Config) {
        config.shapeCode = table
        config.chineseCharacters = characters
        config.pinyinScheme = scheme.setting
    }

    static let data = RimeFixture.thirdParty.appendingPathComponent("rime-aux-code")
    static let openCC = RimeFixture.thirdParty.appendingPathComponent("opencc")

    static var dataAvailable: Bool {
        FileManager.default.fileExists(atPath: data.appendingPathComponent("lua/aux_code.lua").path)
            && FileManager.default.fileExists(atPath: data.appendingPathComponent("aux_code").path)
            && FileManager.default.fileExists(atPath: openCC.appendingPathComponent("s2twp.json").path)
    }

    static func install(store: LanguagePackStore, code: URL) throws {
        let lua = code.appendingPathComponent("aux_code.lua")
        if !FileManager.default.fileExists(atPath: lua.path) {
            try FileManager.default.copyItem(at: data.appendingPathComponent("lua/aux_code.lua"), to: lua)
        }
        try store.linkData(.chinesePinyin, from: data, names: ["aux_code"])
    }

    static func writePatches(_ config: Config, pack: URL, user: URL) throws -> FuzzyPinyin.Outcome {
        try FuzzyPinyin.apply(config.fuzzyPinyin, characters: config.typedChinese, scheme: config.typedPinyin,
                              shapeCode: config.shapeCode.flatMap(ShapeCode.init(rawValue:)),
                              schema: pack.appendingPathComponent("rime_ice.schema.yaml"), userDir: user)
    }
}

private struct TraditionalTableCase: Sendable {
    let table: String
    let traditional: String
    let simplified: String
}

private let traditionalTableCases = [
    TraditionalTableCase(table: "moqi", traditional: "dh", simplified: "da"),
    TraditionalTableCase(table: "flypy", traditional: "da", simplified: "da"),
    TraditionalTableCase(table: "wubi86", traditional: "qg", simplified: "qg"),
    TraditionalTableCase(table: "cangjie", traditional: "nf", simplified: "nm"),
]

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

    struct Folders {
        let root: URL
        let pack: URL
        let user: URL
        var store: LanguagePackStore { LanguagePackStore(directory: root.appendingPathComponent("LanguagePacks")) }
    }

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

    static func start(_ folders: Folders, _ config: Config) throws {
        _ = try TraditionalShapeCodeAdapter.writePatches(config, pack: folders.pack, user: folders.user)
        _ = try PinyinScheme.applySchemaList(config.typedPinyin, userDir: folders.user)
        try RimeService.shared.start(sharedDataDir: folders.pack, userDataDir: folders.user, logDir: nil, fullCheck: true,
                                     openCCDir: TraditionalShapeCodeAdapter.openCC)
        try #require(RimeService.shared.waitUntilReady(timeout: 180), "librime didn't deploy")
        try #require(RimeService.shared.deploymentStatus == .succeeded)
    }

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
        try change(folders, to: config(table.table, scheme: .microsoft, characters: .simplified))
        let session = try session("rime_ice")
        for scheme in [PinyinScheme.full, .microsoft] {
            try #require(session.selectSchema(scheme.schema))
            try narrowsAndCommits(table, code: table.simplified, glyph: "鱼", characters: .simplified, scheme: scheme,
                                  session: session)
        }
    }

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
    @Test func everyTableShippedHasACase() {
        #expect(Set(TraditionalShapeCodeAdapter.shipped) == Set(traditionalTableCases.map(\.table)))
    }

    @Test(arguments: TraditionalShapeCodeAdapter.shipped)
    func eachTableFindsTheTraditionalGlyph(_ table: String) throws {
        try TraditionalShapeCodeRime.run(table)
    }
}
