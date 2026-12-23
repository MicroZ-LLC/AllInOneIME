import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime
#if canImport(Darwin)
import Darwin
#endif

protocol RimeBeforeTheTrial {}

extension RimeBeforeTheTrial where Self == RimeService {
    func handBack(_ session: RimeSession) {}
    func types(_ scheme: PinyinScheme) -> Bool? { nil }
}

extension RimeService: RimeBeforeTheTrial {}

enum PackSwitchRime {
    typealias Scenario = @Sendable (URL) throws -> Void

    static let workerKey = "ALLINONEIME_PACKSWITCH_RIME_WORKER"
    static let rootKey = "ALLINONEIME_PACKSWITCH_RIME_ROOT"
    static let needs: Comment = "needs the Chinese pack's data with its Lua, and the app's scripts (make deps)"
    static var worker: String? { ProcessInfo.processInfo.environment[workerKey] }
    static var runs: Bool { worker == nil && (dataAvailable || RimeFixture.dataRequired) }

    static let appScripts = [
        RimeFixture.root.appendingPathComponent("Resources/rime/lua/\(RemovedCandidates.luaFilter).lua"),
        RimeFixture.thirdParty.appendingPathComponent("rime-aux-code/lua/\(ShapeCode.luaFilter).lua"),
    ]

    static var dataAvailable: Bool {
        let files = ["build/rime_ice.table.bin", "rime_ice.schema.yaml", "symbols_v.yaml", "lua/lunar.db"]
        return (files.map { RimeFixture.sharedData.appendingPathComponent($0) } + appScripts)
            .allSatisfy { FileManager.default.fileExists(atPath: $0.path) }
    }

    static let scenarios: [String: Scenario] = [PackHandBackRimeAcceptanceTests.scenarios, PackTypesRimeAcceptanceTests.scenarios,
                                                PackLuaDataRimeAcceptanceTests.scenarios, PackUserDataRimeAcceptanceTests.scenarios]
        .reduce(into: [:]) { all, some in all.merge(some) { first, _ in first } }

    static func run(_ scenarios: String...) throws {
        let root = TestScratch.temporary("pack-switch-rime-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        for scenario in scenarios { try run(scenario, in: root) }
    }

    static func output(of scenario: String) throws -> String {
        let root = TestScratch.temporary("pack-switch-rime-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        return try launch(scenario, in: root).said
    }

    private static func run(_ scenario: String, in root: URL) throws {
        let (process, said) = try launch(scenario, in: root)
        try #require(process.terminationReason == .exit, "\(scenario): signal \(process.terminationStatus) ended the process:\n\(told(said))")
        try #require(process.terminationStatus == 0, "\(scenario):\n\(told(said))")
        try #require(said.contains("PACKSWITCH_RIME_FINISHED:\(scenario)"), "\(scenario) didn't run:\n\(told(said))")
    }

    private static func launch(_ scenario: String, in root: URL) throws -> (process: Process, said: String) {
        let output = root.appendingPathComponent("\(scenario).txt")
        FileManager.default.createFile(atPath: output.path, contents: nil)
        let handle = try FileHandle(forWritingTo: output)
        defer { try? handle.close() }
        let process = Process(), suite = "PackSwitchRimeAcceptanceWorker"
        process.executableURL = URL(fileURLWithPath: try #require(CommandLine.arguments.first))
        if let bundle = CommandLine.arguments.firstIndex(of: "--test-bundle-path"), bundle + 1 < CommandLine.arguments.count {
            let path = CommandLine.arguments[bundle + 1]
            process.arguments = ["--test-bundle-path", path, "--filter", suite, path, "--testing-library", "swift-testing"]
        } else {
            process.arguments = ["--testing-library", "swift-testing", "--filter", suite]
        }
        process.environment = ProcessInfo.processInfo.environment.merging(
            [workerKey: scenario, rootKey: root.path, "ALLINONEIME_THIRDPARTY": RimeFixture.thirdParty.path]) { _, new in new }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(300)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        let late = process.isRunning
        if late { kill(process.processIdentifier, SIGKILL) }
        process.waitUntilExit()
        let said = (try? String(contentsOf: output, encoding: .utf8)) ?? ""
        try #require(!late, "\(scenario) still ran after 300 s:\n\(told(said))")
        return (process, said)
    }

    private static func told(_ output: String) -> String {
        let lines = output.split(separator: "\n")
        return (lines.filter { $0.contains("recorded an issue") || $0.contains("↳") || $0.contains("Caught error") } + ["…"] + lines.suffix(6))
            .joined(separator: "\n")
    }
}

@Suite(.serialized, .enabled(if: PackSwitchRime.worker != nil))
struct PackSwitchRimeAcceptanceWorker {
    @Test func runScenario() throws {
        let scenario = try #require(PackSwitchRime.worker)
        let root = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment[PackSwitchRime.rootKey]))
        let run = try #require(PackSwitchRime.scenarios[scenario], "unknown scenario \(scenario)")
        try run(root)
        print("PACKSWITCH_RIME_FINISHED:\(scenario)")
    }
}

struct RimeWithPacks {
    let root: URL
    let store: LanguagePackStore
    let user: URL
    let appLua: URL
    var live: URL { store.folder(.chinesePinyin) }

    init(_ root: URL) throws {
        let fm = FileManager.default
        self.root = root
        store = LanguagePackStore(directory: root.appendingPathComponent("LanguagePacks", isDirectory: true))
        user = root.appendingPathComponent("Rime", isDirectory: true)
        appLua = root.appendingPathComponent("App.app/Contents/SharedSupport/rime-lua", isDirectory: true)
        for folder in [store.directory, user, appLua] { try fm.createDirectory(at: folder, withIntermediateDirectories: true) }
        for script in PackSwitchRime.appScripts {
            let place = appLua.appendingPathComponent(script.lastPathComponent)
            if !fm.fileExists(atPath: place.path) { try fm.copyItem(at: script, to: place) }
        }
    }

    static func started(_ root: URL, _ scheme: PinyinScheme = .full) throws -> RimeWithPacks {
        let rime = try RimeWithPacks(root)
        try rime.putIn(rime.make("1.1.0"))
        try rime.start(scheme)
        try #require(RimeService.shared.deploymentStatus == .succeeded, "librime didn't deploy the healthy pack")
        return rime
    }

    func make(_ version: String, change: (URL) throws -> Void = { _ in }) throws -> URL {
        let fm = FileManager.default
        let made = root.appendingPathComponent("made", isDirectory: true)
        try fm.createDirectory(at: made, withIntermediateDirectories: true)
        let pack = made.appendingPathComponent("\(version)-\(UUID().uuidString)", isDirectory: true)
        try fm.copyItem(at: RimeFixture.sharedData.resolvingSymlinksInPath(), to: pack)
        let record = LanguagePackRecord(id: LanguagePack.chinesePinyin.id, version: version, source: .library,
                                        sha256: String(repeating: "0", count: 64))
        try Self.write(Data(#"{"id":"zh-pinyin","version":"\#(version)","upstream":"rime-ice"}"#.utf8), to: "pack.json", of: pack)
        try Self.write(JSONEncoder().encode(record), to: "install.json", of: pack)
        try change(pack)
        return pack
    }

    static func write(_ data: Data, to path: String, of pack: URL) throws {
        let file = pack.appendingPathComponent(path)
        try? FileManager.default.removeItem(at: file)
        try data.write(to: file)
    }

    @discardableResult
    func putIn(_ pack: URL) throws -> URL {
        let fm = FileManager.default
        let aside = root.appendingPathComponent("aside-\(UUID().uuidString)", isDirectory: true)
        if fm.fileExists(atPath: live.path) { try fm.moveItem(at: live, to: aside) }
        try fm.moveItem(at: pack, to: live)
        return aside
    }

    func start(_ scheme: PinyinScheme = .full) throws {
        try prepare(scheme)
        let logs = root.appendingPathComponent("logs", isDirectory: true)
        try RimeService.shared.start(sharedDataDir: live, userDataDir: user, logDir: logs, fullCheck: true,
                                     openCCDir: RimeFixture.thirdParty.appendingPathComponent("opencc"))
        try waitUntilReady()
    }

    func redeploy(_ scheme: PinyinScheme = .full) throws {
        try prepare(scheme)
        RimeService.shared.redeploy()
        try waitUntilReady()
    }

    func waitUntilReady() throws {
        try #require(RimeService.shared.waitUntilReady(timeout: 180), "librime still deploys after 180 s")
    }

    private func prepare(_ scheme: PinyinScheme) throws {
        try store.linkCode(.chinesePinyin, from: appLua, userDir: user)
        for (folder, names) in [("rime-zhuyin", PinyinScheme.zhuyinData), ("rime-wubi", PinyinScheme.wubiData),
                                ("rime-quick", PinyinScheme.quickData)] {
            try store.linkData(.chinesePinyin, from: RimeFixture.thirdParty.appendingPathComponent(folder), names: names)
        }
        _ = try PinyinScheme.applySchemaList(scheme, userDir: user, sharedData: live)
        _ = try? FuzzyPinyin.apply([], characters: .simplified, scheme: scheme, schema: live.appendingPathComponent("rime_ice.schema.yaml"),
                                   userDir: user)
    }

    func learnedWords() throws -> [String] {
        let fm = FileManager.default, sync = user.appendingPathComponent("sync", isDirectory: true)
        try #require(RimeService.shared.syncUserData(), "librime isn't ready for a sync")
        try waitUntilReady()
        let snapshots = try fm.subpathsOfDirectory(atPath: sync.path).filter { $0.hasSuffix(".userdb.txt") }
        try #require(!snapshots.isEmpty, "the sync wrote no list of learned words")
        return try snapshots.flatMap { try String(contentsOf: sync.appendingPathComponent($0), encoding: .utf8).split(separator: "\n") }
            .filter { !$0.hasPrefix("#") }.map(String.init)
    }
}

enum RimeTyping {
    static func session() throws -> RimeSession { try #require(RimeService.shared.makeSession(), "no session") }

    static func candidates(_ keys: String, in session: RimeSession, pages: Int = 3) -> [String] {
        session.clearComposition()
        defer { session.clearComposition() }
        type(keys, into: session)
        var page = session.snapshot(), all = page.candidates.map(\.text)
        for _ in 1..<pages where !page.isLastPage && !page.candidates.isEmpty {
            _ = session.processKey(RimeKey.pageDown, mask: 0)
            page = session.snapshot()
            all += page.candidates.map(\.text)
        }
        return all
    }

    static func pick(_ text: String, in session: RimeSession) throws {
        for _ in 0..<30 {
            let page = session.snapshot()
            if let row = page.candidates.firstIndex(where: { $0.text == text }) {
                try #require(session.selectCandidate(onPage: row), "\(text) couldn't be picked")
                return
            }
            guard !page.isLastPage, !page.candidates.isEmpty else { break }
            _ = session.processKey(RimeKey.pageDown, mask: 0)
        }
        Issue.record("\(text) isn't among the candidates of \(session.rawInput)")
    }

    static func put(_ words: [String], typing keys: String, in session: RimeSession) throws {
        session.clearComposition()
        type(keys, into: session)
        for word in words { try pick(word, in: session) }
        let put = session.takeCommit()
        #expect(put == words.joined(), "\(keys): \(put ?? "nothing") was put in")
    }

    static func expectClean(_ session: RimeSession, _ before: String) {
        let shown = session.snapshot()
        #expect(!shown.isComposing && shown.preedit.isEmpty && shown.candidates.isEmpty, "\(before): \(shown.preedit) is still open")
        #expect(session.rawInput.isEmpty, "\(before): the keys \(session.rawInput) are still there")
        let waiting = session.takeCommit()
        #expect(waiting == nil, "\(before): \(waiting ?? "") still waited to be put in")
        #expect(session.learns, "\(before): it doesn't learn")
    }
}
