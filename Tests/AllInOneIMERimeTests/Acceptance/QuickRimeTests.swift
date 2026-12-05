import AllInOneIMECore
@testable import AllInOneIMERime
import Foundation
import Testing
#if canImport(Darwin)
import Darwin
#endif

// Real librime acceptance for 速成 (Quick, issue #234, owner approved 2026-12-04), independent of the implementation
// (AGENTS.md rule 11); mirrors WubiRimeTests.
// Assumed API (the spec's): PinyinScheme.quick (schema "quick5"); FuzzyPinyin.apply(_:characters:scheme:schema:userDir:)
// writes its patch, `quick5.custom.yaml`, from rime-quick's schema beside rime-ice's, as it writes Wubi's; and
// PinyinScheme.applySchemaList(.quick, userDir:) lists the schema. `make deps` puts rime-quick's quick5.schema.yaml,
// quick5.dict.yaml and quick5.supplement.dict.yaml (pinned 207d1efcc0dc9574510b61be861544edcf993736) and rime-cangjie's
// cangjie5.base.dict.yaml (pinned fcb3d7dd94ac1304663d575727d24d8107f6b082) beside rime-ice's data in ThirdParty/rime-data,
// as it does Wubi's, or in ThirdParty/rime-quick; quick5's dictionary weighs its words with rime-essay's essay.txt, which
// Zhuyin's data already puts there. Each scenario has its own process and temporary Rime folders, never the user's Rime
// data.
//
// Every code below was typed into librime 1.16.1 (the app's) on that data with the spec's patch, on this Mac
// (2026-12-04): a 日 曰 (those two only); ab 明 first; of 你 first (Hong Kong's 你 無 係 焦 偽 …; Simplified 你 无 系 焦 伪 …);
// hi 的 first, 我 second; x 的; z 我; ofhi 你的 first (你得 你我 …); on 們 first (Simplified 们); `ni 你 first (looked up in
// rime-ice's dictionary). Note for the implementer: quick5's schema tags what is typed for its reverse lookup too
// (`abc_segmentor/extra_tags: [reverse_lookup]`); with the lookup on rime-ice's dictionary that mixes pinyin readings
// into every code (a: 日 曰 啊 阿 吖 锕 腌, x: 的 下 小 想 …, 540 in all). The spec's codes (a: two candidates, as Wubi's lookup
// is only after its "z") are librime's with that tag cleared, the lookup only after "`".

private enum QuickRime {
    static let workerKey = "ALLINONEIME_QUICK_ACCEPTANCE_WORKER"
    static let rootKey = "ALLINONEIME_QUICK_ACCEPTANCE_ROOT"
    static var worker: String? { ProcessInfo.processInfo.environment[workerKey] }
    /// rime-quick's files and the Cangjie table its dictionary imports, as the spec lists them.
    static let quickFiles = ["quick5.schema.yaml", "quick5.dict.yaml", "quick5.supplement.dict.yaml", "cangjie5.base.dict.yaml"]

    /// Where Quick's data is: beside rime-ice's, or in a folder of its own.
    static var quickData: URL? {
        [RimeFixture.sharedData, RimeFixture.thirdParty.appendingPathComponent("rime-quick")].first { folder in
            quickFiles.allSatisfy { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) }
        }
    }

    static var dataAvailable: Bool {
        quickData != nil && ["rime_ice.schema.yaml", "build/rime_ice.table.bin", "essay.txt"].allSatisfy {
            FileManager.default.fileExists(atPath: RimeFixture.sharedData.appendingPathComponent($0).path)
        } && FileManager.default.fileExists(atPath: RimeFixture.thirdParty.appendingPathComponent("opencc/t2hk.json").path)
    }

    static func run(_ scenario: String) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("quick-rime-\(UUID().uuidString)")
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
            process.arguments = ["--test-bundle-path", path, "--filter", "QuickRimeAcceptanceWorker", path,
                                 "--testing-library", "swift-testing"]
        } else {
            process.arguments = ["--testing-library", "swift-testing", "--filter", "QuickRimeAcceptanceWorker"]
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
        try #require(report.contains("QUICK_WORKER_FINISHED:\(scenario)"), "\(scenario) didn't run:\n\(report)")
    }

    /// The shared folder as the app has it: rime-ice's data and Quick's, linked, and in `lua/` rime-ice's scripts with the
    /// app's filter of the candidates removed beside them.
    static func shared(_ root: URL) throws -> URL {
        let fm = FileManager.default
        let shared = root.appendingPathComponent("shared")
        let lua = shared.appendingPathComponent("lua")
        try fm.createDirectory(at: lua, withIntermediateDirectories: true)
        for item in try fm.contentsOfDirectory(atPath: RimeFixture.sharedData.path) where item != "lua" {
            try fm.createSymbolicLink(at: shared.appendingPathComponent(item),
                                      withDestinationURL: RimeFixture.sharedData.appendingPathComponent(item))
        }
        let quick = try #require(quickData, "Quick's data (make deps)")
        if quick.path != RimeFixture.sharedData.path {
            // Its files (a folder in it holds a repository's licenses), unless rime-ice's data has one of the name.
            for item in try fm.contentsOfDirectory(atPath: quick.path) where !fm.fileExists(atPath: shared.appendingPathComponent(item).path) {
                var folder: ObjCBool = false
                guard fm.fileExists(atPath: quick.appendingPathComponent(item).path, isDirectory: &folder), !folder.boolValue else { continue }
                try fm.createSymbolicLink(at: shared.appendingPathComponent(item), withDestinationURL: quick.appendingPathComponent(item))
            }
        }
        let iceLua = RimeFixture.sharedData.appendingPathComponent("lua")
        for item in (try? fm.contentsOfDirectory(atPath: iceLua.path)) ?? [] {
            try fm.createSymbolicLink(at: lua.appendingPathComponent(item), withDestinationURL: iceLua.appendingPathComponent(item))
        }
        let filter = RimeFixture.root.appendingPathComponent("Resources/rime/lua/\(RemovedCandidates.luaFilter).lua")
        try fm.createSymbolicLink(at: lua.appendingPathComponent(filter.lastPathComponent), withDestinationURL: filter)
        return shared
    }

    /// librime started as the app starts it with Quick picked: its patch (for `characters`; Hong Kong's are what picking
    /// Quick chooses for one who never chose) and the schema list written by the app, a full check, no error logged about
    /// Quick's schema or the Cangjie table it imports.
    static func start(_ root: URL, characters: ChineseCharacters = .hongkong) throws {
        let fm = FileManager.default
        let shared = try shared(root)
        let user = root.appendingPathComponent("Rime")
        try fm.createDirectory(at: user, withIntermediateDirectories: true)
        _ = try FuzzyPinyin.apply([], characters: characters, scheme: .quick,
                                  schema: shared.appendingPathComponent("rime_ice.schema.yaml"), userDir: user)
        #expect(fm.fileExists(atPath: user.appendingPathComponent("quick5.custom.yaml").path), "Quick's own patch")
        #expect(try PinyinScheme.applySchemaList(.quick, userDir: user) == .written)
        let logs = root.appendingPathComponent("logs")
        try fm.createDirectory(at: logs, withIntermediateDirectories: true)
        try RimeService.shared.start(sharedDataDir: shared, userDataDir: user, logDir: logs, fullCheck: true,
                                     openCCDir: RimeFixture.thirdParty.appendingPathComponent("opencc"))
        try #require(RimeService.shared.waitUntilReady(timeout: 180), "librime didn't deploy")
        #expect(RimeService.shared.deploymentStatus == .succeeded)
        for name in try fm.contentsOfDirectory(atPath: logs.path) where name.contains(".INFO") {
            let text = try String(contentsOf: logs.appendingPathComponent(name), encoding: .utf8)
            let errors = text.split(separator: "\n").filter {
                $0.range(of: #"^E\d{8} "#, options: .regularExpression) != nil && ($0.contains("quick5") || $0.contains("cangjie5"))
            }
            #expect(errors.isEmpty, "\(errors.prefix(5))")
        }
    }

    static func session() throws -> RimeSession {
        let session = try #require(RimeService.shared.makeSession())
        try #require(session.selectSchema("quick5"), "couldn't select quick5")
        #expect(session.schema == "quick5")
        return session
    }

    static func type(_ keys: String, in session: RimeSession) -> EngineSnapshot {
        session.clearComposition()
        for key in keys.utf8 { _ = session.processKey(Int32(key), mask: 0) }
        return session.snapshot()
    }

    /// `keys` typed: composed, nothing put in yet, `word` the first candidate.
    static func expectFirst(_ keys: String, in session: RimeSession, _ word: String,
                            sourceLocation: SourceLocation = #_sourceLocation) {
        let snapshot = type(keys, in: session)
        #expect(snapshot.isComposing, "\(keys)", sourceLocation: sourceLocation)
        #expect(session.rawInput == keys, sourceLocation: sourceLocation)
        #expect(session.takeCommit() == nil, "\(keys) put in by itself", sourceLocation: sourceLocation)
        #expect(snapshot.candidates.first?.text == word, "\(keys) → \(snapshot.candidates.prefix(5).map(\.text))",
                sourceLocation: sourceLocation)
    }

    /// The candidates of `keys` on its first `pages` pages (fewer where there are fewer). Cleared after.
    static func candidates(_ keys: String, in session: RimeSession, pages: Int = 3) -> [String] {
        var snapshot = type(keys, in: session)
        var all = snapshot.candidates.map(\.text)
        for _ in 1..<pages where !snapshot.isLastPage {
            _ = session.processKey(RimeKey.pageDown, mask: 0)
            snapshot = session.snapshot()
            all += snapshot.candidates.map(\.text)
        }
        session.clearComposition()
        return all
    }

    /// The panel's line for `keys` typed in a composer typing Quick over `session`: the Latin letters typed (the
    /// delimiters librime puts between the parts it reads aside), never Rime's radicals (日, 人火).
    static func expectLettersInThePanel(_ keys: String, in session: RimeSession, sourceLocation: SourceLocation = #_sourceLocation) {
        session.clearComposition()
        let composer = Composer(engine: session, actionKey: .enter)
        composer.pinyinScheme = .quick
        for character in keys { _ = composer.handleKeyDown(key(character)) }
        let line = SessionText.panelInput(composer)?.text ?? ""
        #expect(line.filter { !delimiters.contains($0) } == keys, "\(keys): the panel shows \"\(line)\"",
                sourceLocation: sourceLocation)
        #expect(!line.containsHan, "\(keys): no radicals in the panel: \"\(line)\"", sourceLocation: sourceLocation)
        composer.engine?.clearComposition()
    }

    /// What librime's line puts between the parts it reads ("of hi", "of'hi"): no letters.
    static let delimiters: Set<Character> = [" ", "'"]

    static let scenarios: [String: @Sendable (URL) throws -> Void] = [
        "codes": { root in
            try start(root)
            let session = try session()
            for (keys, word) in [("a", "日"), ("ab", "明"), ("of", "你"), ("hi", "的"), ("x", "的"), ("z", "我"), ("ofhi", "你的")] {
                expectFirst(keys, in: session, word)
            }
            // a: those two only (one page, the last).
            let a = type("a", in: session)
            #expect(a.candidates.map(\.text) == ["日", "曰"] && a.isLastPage && a.pageNumber == 0, "a → \(a.candidates.map(\.text))")
            #expect(type("hi", in: session).candidates.prefix(2).map(\.text) == ["的", "我"])
            #expect(type("ofhi", in: session).candidates.contains { $0.text == "你的" })
            // Space puts the first in; then a new code starts.
            _ = type("of", in: session)
            #expect(session.processKey(RimeKey.space, mask: 0))
            #expect(session.takeCommit() == "你")
            #expect(!session.snapshot().isComposing)
            // A code with one candidate waits for a pick.
            _ = type("x", in: session)
            #expect(session.takeCommit() == nil && session.snapshot().isComposing)
            #expect(session.processKey(RimeKey.space, mask: 0))
            #expect(session.takeCommit() == "的")
            // A digit picks its row.
            _ = type("hi", in: session)
            #expect(session.processKey(0x32, mask: 0))
            #expect(session.takeCommit() == "我")
            // A phrase as Rime gives it.
            _ = type("ofhi", in: session)
            #expect(session.processKey(RimeKey.space, mask: 0))
            #expect(session.takeCommit() == "你的")
            // The panel shows the letters typed, as Wubi's.
            for keys in ["a", "of", "ofhi"] { expectLettersInThePanel(keys, in: session) }
        },
        "delimiter": { root in
            try start(root)
            let session = try session()
            // "'" parts a code, as Wubi's; ";" is punctuation after a code (日 put in, then the punctuation), not a delimiter.
            expectFirst("of'hi", in: session, "你的")
            _ = type("a", in: session)
            _ = session.processKey(0x3B, mask: 0)
            let put = session.takeCommit() ?? ""
            #expect(put.hasPrefix("日") && put.count > 1 && !session.rawInput.contains(";"), "a; → \(put), \(session.rawInput)")
        },
        "simplified": { root in
            try start(root, characters: .simplified)
            let session = try session()
            let on = candidates("on", in: session)
            #expect(on.contains("们") && !on.contains("們"), "on → \(on)")
            expectFirst("of", in: session, "你")
            expectFirst("ab", in: session, "明")
            let of = candidates("of", in: session)
            #expect(of.contains("伪") && !of.contains("僞") && !of.contains("偽"), "of → \(of)")
        },
        "hongkong": { root in
            try start(root, characters: .hongkong)
            let session = try session()
            let of = candidates("of", in: session)
            #expect(of.contains("偽") && !of.contains("僞"), "of → \(of)")
            let on = candidates("on", in: session)
            #expect(on.first == "們" && !on.contains("们"), "on → \(on)")
            expectFirst("of", in: session, "你")
        },
        "taiwan": { root in
            try start(root, characters: .taiwan)
            let session = try session()
            let of = candidates("of", in: session)
            #expect(of.contains("偽") && !of.contains("僞"), "of → \(of)")
            let on = candidates("on", in: session)
            #expect(on.first == "們" && !on.contains("们"), "on → \(on)")
            expectFirst("hi", in: session, "的")
        },
        "switch": { root in
            try start(root)
            let session = try session()
            expectFirst("of", in: session, "你")
            session.clearComposition()
            #expect(session.selectSchema("rime_ice"))
            #expect(type("nihao", in: session).candidates.prefix(5).contains { $0.text == "你好" })
            session.clearComposition()
            #expect(session.selectSchema("quick5"))
            expectFirst("ab", in: session, "明")
        },
        "removed": { root in
            try start(root)
            let session = try session()
            let before = type("of", in: session).candidates.map(\.text)
            #expect(before.first == "你" && before.count > 1, "\(before)")
            session.clearComposition()
            session.setRemovedCandidates(["你"])
            let filtered = type("of", in: session)
            #expect(!filtered.candidates.contains { $0.text == "你" }, "removed candidate returned: \(filtered.candidates.map(\.text))")
            #expect(filtered.candidates.first?.text == before[1])
        },
        "shift": { root in
            try start(root)
            let session = try session()
            // A tap of Shift puts in what is composed, converted (as Wubi's), not the code typed, and goes to Latin.
            expectFirst("of", in: session, "你")
            _ = session.processKey(RimeKey.shiftL, mask: 0)
            _ = session.processKey(RimeKey.shiftL, mask: RimeKey.releaseMask)
            #expect(session.takeCommit() == "你")
            let after = session.snapshot()
            #expect(after.isAsciiMode && !after.isComposing && session.rawInput.isEmpty)
        },
        "lookup": { root in
            try start(root)
            let session = try session()
            // "`" then pinyin: looked up in rime-ice's dictionary (the app has no luna_pinyin).
            let found = type("`ni", in: session)
            #expect(found.isComposing && found.candidates.contains { $0.text == "你" }, "`ni → \(found.candidates.map(\.text))")
            session.clearComposition()
        },
    ]
}

@Suite(.serialized, .enabled(if: QuickRime.worker != nil))
struct QuickRimeAcceptanceWorker {
    @Test func runScenario() throws {
        let scenario = try #require(QuickRime.worker)
        let root = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment[QuickRime.rootKey]))
        let run = try #require(QuickRime.scenarios[scenario], "unknown scenario \(scenario)")
        try run(root)
        print("QUICK_WORKER_FINISHED:\(scenario)")
    }
}

@Suite(.serialized, .enabled(if: QuickRime.worker == nil),
       .enabled(if: QuickRime.dataAvailable || RimeFixture.dataRequired, "needs rime-ice, rime-quick's data and OpenCC's (make deps)"))
struct QuickRimeTests {
    @Test func quick5DeploysAndTypesItsCodes() throws { try QuickRime.run("codes") }
    @Test func apostropheDelimitsAndSemicolonIsPunctuation() throws { try QuickRime.run("delimiter") }
    @Test func simplifiedCharacters() throws { try QuickRime.run("simplified") }
    @Test func hongKongCharacters() throws { try QuickRime.run("hongkong") }
    @Test func taiwanCharacters() throws { try QuickRime.run("taiwan") }
    @Test func switchesWithFullPinyin() throws { try QuickRime.run("switch") }
    @Test func removedCandidateStaysRemoved() throws { try QuickRime.run("removed") }
    @Test func shiftTapPutsInTheCandidate() throws { try QuickRime.run("shift") }
    @Test func backtickLooksUpPinyinInRimeIce() throws { try QuickRime.run("lookup") }
}
