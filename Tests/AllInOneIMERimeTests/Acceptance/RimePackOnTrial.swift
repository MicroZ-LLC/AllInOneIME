import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime

struct RimePackOnTrial: Sendable {
    enum Step: Equatable, Sendable { case asks(String), reloads(String) }

    typealias Scenario = @Sendable (URL) throws -> Void
    typealias Change = (URL) throws -> Void

    static let pack = LanguagePack.chinesePinyin
    static let needs: Comment = "needs the Chinese pack's data, Zhuyin's, Wubi's, Quick's and OpenCC's (make deps)"
    static var runs: Bool { RimeWorker.scenario == nil && (dataAvailable || RimeWorker.required) }

    private static let appData = [("rime-zhuyin", PinyinScheme.zhuyinData), ("rime-wubi", PinyinScheme.wubiData),
                                  ("rime-quick", PinyinScheme.quickData)]
    private static var dataAvailable: Bool {
        let folders = ["rime-zhuyin", "rime-wubi", "rime-quick", "opencc"].map { RimeFixture.thirdParty.appendingPathComponent($0).path }
        return RimeWorker.dataAvailable && folders.allSatisfy(FileManager.default.fileExists(atPath:))
    }

    let root: URL
    let scheme: PinyinScheme
    let store: LanguagePackStore
    let user: URL
    private let scripts: URL

    var live: URL { store.folder(Self.pack) }
    var version: String { store.installed(Self.pack)?.version ?? "none" }

    init(_ root: URL, _ scheme: PinyinScheme = .full) throws {
        let files = FileManager.default
        (self.root, self.scheme) = (root, scheme)
        store = LanguagePackStore(directory: root.appendingPathComponent("LanguagePacks", isDirectory: true))
        user = root.appendingPathComponent("Rime", isDirectory: true)
        scripts = root.appendingPathComponent("rime-lua", isDirectory: true)
        for folder in [store.directory, user, scripts] { try files.createDirectory(at: folder, withIntermediateDirectories: true) }
        let script = RemovedCandidatesFilterRimeTests.script, place = scripts.appendingPathComponent(script.lastPathComponent)
        if !files.fileExists(atPath: place.path) { try files.copyItem(at: script, to: place) }
    }

    static func run(_ scenarios: String...) throws {
        let root = TestScratch.temporary("pack-on-trial-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        for scenario in scenarios { try RimeWorker.run(scenario, root: root) }
    }

    static func endTheProcess(_ scenario: String) -> Never {
        print("RIME_WORKER_FINISHED:\(scenario)")
        exit(0)
    }

    static func started(_ root: URL, _ scheme: PinyinScheme = .full, with change: Change = { _ in }) throws -> RimePackOnTrial {
        let rime = try RimePackOnTrial(root, scheme), old = try rime.make("1.1.0", change)
        try JSONEncoder().encode(record("1.1.0")).write(to: old.appendingPathComponent("install.json"))
        try FileManager.default.moveItem(at: old, to: rime.live)
        try rime.prepare()
        try rime.start(fullCheck: true)
        try #require(RimeService.shared.deploymentStatus == .succeeded, "the pack installed first isn't deployed")
        return rime
    }

    func startWithOnlyTheDateOfThePackToSayThatItChanged() throws {
        let files = FileManager.default, date = try #require(try files.attributesOfItem(atPath: live.path)[.modificationDate])
        try prepare()
        try files.setAttributes([.modificationDate: date], ofItemAtPath: live.path)
        try files.setAttributes([.modificationDate: Date() - 86_400], ofItemAtPath: user.path)
        try start(fullCheck: false)
    }

    private func start(fullCheck: Bool) throws {
        try RimeService.shared.start(sharedDataDir: live, userDataDir: user, logDir: root.appendingPathComponent("logs", isDirectory: true),
                                     fullCheck: fullCheck, openCCDir: TraditionalChineseRimeTests.openCC)
        try waitUntilReady()
    }

    func waitUntilReady() throws {
        try #require(RimeService.shared.waitUntilReady(timeout: 180), "librime still deploys after 180 s")
    }

    func takes(_ version: String, onTrial: Bool = true, changed change: Change = { _ in },
               at step: @escaping @Sendable (Step) throws -> Void = { _ in }) throws -> Bool {
        let before = self.version, folder = try make(version, change), problems = Locked<[String]>(initialState: [])
        let entry = LanguagePackIndex.Entry(id: Self.pack.id, version: version, url: "", sha256: "", size: 1)
        let prepared = PreparedLanguagePack(entry: entry, work: folder, folder: folder, record: Self.record(version), unpackedSize: 1)
        var shell = shell(step) { problem in problems.withLock { $0.append(problem) } }
        if !onTrial { shell.types = nil }
        let change = LanguagePackSwitch(pack: Self.pack, store: store, shell: shell)
        var isTaken = true
        do {
            _ = try Self.wait { try await change.putInPlace(prepared, asUpgrade: true, now: Date()) }
        } catch LanguagePackError.doesNotType {
            isTaken = false
        }
        try waitUntilReady()
        #expect(problems.withLock { $0 } == [])
        #expect(self.version == (isTaken ? version : before))
        return isTaken
    }

    private func shell(_ step: @escaping @Sendable (Step) throws -> Void, _ report: @escaping @Sendable (String) -> Void) -> LanguagePackShell {
        LanguagePackShell(config: { nil }, untilQuiet: { false }, types: { [self] in
            do {
                try waitUntilReady()
                try step(.asks(version))
            } catch { report("\(error)") }
            let answer = RimeService.shared.types(scheme)
            if answer == nil { report("no answer whether \(version) types") }
            return answer == true
        }, reload: { [self] in
            do {
                try step(.reloads(version))
                try prepare()
            } catch { report("\(error)") }
            RimeService.shared.redeploy()
        })
    }

    private func prepare() throws {
        try store.linkCode(Self.pack, from: scripts, userDir: user)
        for (folder, names) in Self.appData {
            try store.linkData(Self.pack, from: RimeFixture.thirdParty.appendingPathComponent(folder), names: names)
        }
        _ = try FuzzyPinyin.apply([], characters: .simplified, scheme: scheme, schema: live.appendingPathComponent("rime_ice.schema.yaml"),
                                  userDir: user)
        _ = try PinyinScheme.applySchemaList(scheme, userDir: user, sharedData: live)
    }

    func session() throws -> RimeSession {
        let session = try #require(RimeService.shared.makeSession(), "no session")
        try #require(session.selectSchema(scheme.schema), "\(scheme.schema) isn't deployed")
        return session
    }

    func shown(_ keys: String) throws -> [String] {
        let session = try session()
        type(keys, into: session)
        defer { session.clearComposition() }
        return session.snapshot().candidates.map(\.text)
    }

    private static func wait<T: Sendable>(_ body: @escaping @Sendable () async throws -> T) throws -> T {
        let done = DispatchSemaphore(value: 0), result = Locked<Result<T, any Error>?>(initialState: nil)
        Task {
            let ended: Result<T, any Error>
            do { ended = .success(try await body()) } catch { ended = .failure(error) }
            result.withLock { $0 = ended }
            done.signal()
        }
        done.wait()
        return try #require(result.withLock { $0 }).get()
    }
}

extension RimePackOnTrial {
    private static let written = Locked(initialState: 1_750_000_000.0)

    private static func record(_ version: String) -> LanguagePackRecord {
        LanguagePackRecord(id: pack.id, version: version, source: .library, sha256: String(repeating: "0", count: 64))
    }

    private func make(_ version: String, _ change: Change) throws -> URL {
        let files = FileManager.default, made = root.appendingPathComponent("made-\(version)", isDirectory: true)
        try files.copyItem(at: RimeFixture.sharedData.resolvingSymlinksInPath(), to: made)
        try? files.removeItem(at: made.appendingPathComponent("install.json"))
        try Self.write(#"{"id":"\#(Self.pack.id)","version":"\#(version)"}"#, to: "pack.json", of: made)
        try change(made)
        return made
    }

    static func write(_ text: String, to path: String, of folder: URL) throws {
        let files = FileManager.default, file = folder.appendingPathComponent(path)
        try files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? files.removeItem(at: file)
        try Data(text.utf8).write(to: file)
        let second = written.withLock { last -> Double in
            last += 1
            return last
        }
        try files.setAttributes([.modificationDate: Date(timeIntervalSince1970: second)], ofItemAtPath: file.path)
    }

    static func edit(_ path: String, of folder: URL, _ old: String, _ new: String) throws {
        let text = try String(contentsOf: folder.appendingPathComponent(path), encoding: .utf8)
        try #require(text.contains(old), "\(path) of the pack has no \(old)")
        try write(text.replacingOccurrences(of: old, with: new), to: path, of: folder)
    }

    static func namingAMissingDictionary(_ scheme: PinyinScheme) -> Change {
        { try edit("\(scheme.schema).schema.yaml", of: $0, "\ntranslator:\n  dictionary: rime_ice", "\ntranslator:\n  dictionary: not_in_this_pack") }
    }

    static func withFilter(_ name: String, _ script: String, words: String) -> Change {
        { pack in
            try edit("rime_ice.schema.yaml", of: pack, "\n  filters:\n", "\n  filters:\n    - lua_filter@*\(name)\n")
            try write(script, to: "lua/\(name).lua", of: pack)
            try write(words, to: "lua/trial_words.lua", of: pack)
        }
    }
}
