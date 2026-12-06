import AllInOneIMECore
@testable import AllInOneIMERime
import Foundation
import Testing
#if canImport(Darwin)
import Darwin
#endif

// Real librime acceptance for "nothing GPL in the app bundle: rime-ice's Lua leaves the app for the Chinese pack"
// (AllInOneIME 0.7.7, owner decision 2026-12-05, R1 and R3), written from the spec's text by a separate agent; the
// implementer doesn't edit it (AGENTS.md rule 11) but for `prepareAsTheApp`, below.
//
// The spec: rime-ice's 29 Lua scripts and `lua/lunar.db` are the Chinese pack's (its `lua/`, a real folder in the pack,
// librime's shared data), no longer the app's. The app keeps only its own Lua that isn't GPL (`aux_code.lua`, MIT;
// `allinoneime_removed.lua`, ours) and links it into the pack's `lua/` file by file. librime-lua finds the scripts in the
// pack's folder as today, and `lua/lunar.db` is still copied into the user folder from the pack's copy
// (`RimeService.prepareLunarDatabase`). With a pack from before (1.0.0: no `lua/`), Chinese types as before the pack had
// it: the deploy succeeds, no Lua error in the Rime log, the schema loads no Lua entry whose script isn't there, pinyin's
// candidates come, and the app's own filters (the candidates removed, the shape codes) work when their files are there:
// the spec lets the app's own scripts be linked into a real `lua/` folder for such a pack, or skipped (T4); linked, they
// must work (as they do today with that pack); skipped, the schema must not name them.
//
// How the pack is made here: rime-ice's data from `make deps` (ThirdParty/rime-data) linked in, its `lua/` either copied
// in as a real folder (the new pack) or left out (1.0.0). The app's own Lua: Resources/rime/lua/allinoneime_removed.lua
// and rime-lua-aux-code's aux_code.lua (ThirdParty/rime-aux-code), in a folder standing in for the app's. Each scenario
// has its own process (librime starts once per process) and its own temporary Rime folders, never the user's.

/// The one place this file names how the app gets the pack ready before librime starts (`RimeStartup.start`): its own
/// Lua linked into the pack (the spec: `LanguagePackStore.linkCode`, changed to link file by file), the shape codes'
/// tables beside the pack's (`linkData`), the patches the settings write (`FuzzyPinyin.apply`) and the schema list
/// (`PinyinScheme.applySchemaList`, for a Shuangpin scheme), which is where the
/// spec suggests leaving out the schema's Lua entries whose script is missing ("patch the schema list, as the other
/// patches in rime_ice.custom.yaml are written, or any clean way"). If the implementation does that, or the linking, by
/// another call, add or change that call HERE, and nowhere else in this file.
enum LuaPackRimeSeam {
    static func prepareAsTheApp(store: LanguagePackStore, appLua: URL, appTables: URL?, user: URL, scheme: PinyinScheme,
                                shapeCode: ShapeCode?) throws {
        try store.linkCode(.chinesePinyin, from: appLua)
        if let appTables { try store.linkData(.chinesePinyin, from: appTables, names: ShapeCode.appTables) }
        let pack = store.folder(.chinesePinyin)
        _ = try FuzzyPinyin.apply([], characters: .simplified, scheme: scheme, shapeCode: shapeCode,
                                  schema: pack.appendingPathComponent("rime_ice.schema.yaml"), userDir: user)
        _ = try PinyinScheme.applySchemaList(scheme, userDir: user, sharedData: pack)
    }
}

private enum LuaPackRime {
    static let workerKey = "ALLINONEIME_LUAPACK_ACCEPTANCE_WORKER"
    static let rootKey = "ALLINONEIME_LUAPACK_ACCEPTANCE_ROOT"
    static var worker: String? { ProcessInfo.processInfo.environment[workerKey] }

    static let iceLua = RimeFixture.sharedData.appendingPathComponent("lua")
    static let removedFilter = RimeFixture.root.appendingPathComponent("Resources/rime/lua/\(RemovedCandidates.luaFilter).lua")
    static let auxCode = RimeFixture.thirdParty.appendingPathComponent("rime-aux-code")
    static let auxCodeFilter = auxCode.appendingPathComponent("lua/\(ShapeCode.luaFilter).lua")

    static var dataAvailable: Bool {
        ["build/rime_ice.table.bin", "rime_ice.schema.yaml", "lua/date_translator.lua", "lua/lunar.lua", "lua/lunar.db"].allSatisfy {
            FileManager.default.fileExists(atPath: RimeFixture.sharedData.appendingPathComponent($0).path)
        } && FileManager.default.fileExists(atPath: auxCodeFilter.path)
            && FileManager.default.fileExists(atPath: auxCode.appendingPathComponent(ShapeCode.moqi.tablePath).path)
    }

    // MARK: Running a scenario in a process of its own

    /// Runs `scenario` in a process of its own, in a folder of its own, and returns librime's error and warning lines
    /// about Lua (`luaErrors`) from both places librime and its plugins write them: the Rime log files in the scenario's
    /// `logs`, and the process's standard error (librime-lua's own messages go there).
    @discardableResult
    static func run(_ scenario: String) throws -> [String] {
        // No "lua" in the folder's name: the lines are searched for it.
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("gpl-out-rime-\(UUID().uuidString)")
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
            process.arguments = ["--test-bundle-path", path, "--filter", "LuaPackRimeAcceptanceWorker", path,
                                 "--testing-library", "swift-testing"]
        } else {
            process.arguments = ["--testing-library", "swift-testing", "--filter", "LuaPackRimeAcceptanceWorker"]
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
        try #require(report.contains("LUAPACK_WORKER_FINISHED:\(scenario)"), "\(scenario) didn't run:\n\(report)")
        var lines = report.components(separatedBy: "\n")
        let logs = root.appendingPathComponent("logs", isDirectory: true)
        for name in (try? FileManager.default.contentsOfDirectory(atPath: logs.path)) ?? [] where name.contains(".INFO") {
            lines += ((try? String(contentsOf: logs.appendingPathComponent(name), encoding: .utf8)) ?? "").components(separatedBy: "\n")
        }
        return luaErrors(in: lines, paths: [root.path, root.resolvingSymlinksInPath().path, RimeFixture.thirdParty.path])
    }

    /// glog's error, fatal and warning lines ("E20261205 19:06:33.007 … lua_gears.cc:17] …") that are about Lua, `paths`
    /// (the test's folders) taken out of them first.
    static func luaErrors(in lines: [String], paths: [String]) -> [String] {
        var seen = Set<String>(), errors: [String] = []
        for line in lines {
            var text = line.trimmingCharacters(in: .whitespaces)
            guard text.range(of: #"^[EWF]\d{8} "#, options: .regularExpression) != nil else { continue }
            for path in paths where !path.isEmpty { text = text.replacingOccurrences(of: path, with: "<test>") }
            guard text.range(of: "lua", options: .caseInsensitive) != nil else { continue }
            // One of each (a message repeats on every key).
            let message = text.split(separator: "]", maxSplits: 1).last.map(String.init) ?? text
            if seen.insert(message).inserted { errors.append(text) }
        }
        return errors
    }

    // MARK: The pack and the app

    struct Setup {
        let store: LanguagePackStore
        let appLua: URL
        let user: URL
        let logs: URL
        var pack: URL { store.folder(.chinesePinyin) }
    }

    /// The Chinese pack installed in `root`: rime-ice's data linked in (not its `lua/`), its pack.json and install
    /// record; `withLua`: the new pack, with rime-ice's `lua/` (the 29 scripts, `lunar.db`) copied in as the pack's own
    /// real folder, rime-ice's LICENSE beside them. The app's own Lua in a folder of its own (the two files the app keeps).
    static func setUp(_ root: URL, withLua: Bool) throws -> Setup {
        let fm = FileManager.default
        let store = LanguagePackStore(directory: root.appendingPathComponent("LanguagePacks", isDirectory: true))
        let pack = store.folder(.chinesePinyin)
        try fm.createDirectory(at: pack, withIntermediateDirectories: true)
        for item in try fm.contentsOfDirectory(atPath: RimeFixture.sharedData.path) where !["lua", "pack.json", "install.json"].contains(item) {
            try fm.createSymbolicLink(at: pack.appendingPathComponent(item), withDestinationURL: RimeFixture.sharedData.appendingPathComponent(item))
        }
        let version = withLua ? "1.1.0" : "1.0.0"
        try Data(#"{"id":"zh-pinyin","version":"\#(version)","upstream":"rime-ice"}"#.utf8).write(to: pack.appendingPathComponent("pack.json"))
        try JSONEncoder().encode(LanguagePackRecord(id: "zh-pinyin", version: version, source: .library, sha256: String(repeating: "0", count: 64)))
            .write(to: pack.appendingPathComponent("install.json"))
        if withLua {
            try fm.copyItem(at: iceLua, to: pack.appendingPathComponent("lua"))
            let license = RimeFixture.sharedData.appendingPathComponent("LICENSE")
            if fm.fileExists(atPath: license.path) && !fm.fileExists(atPath: pack.appendingPathComponent("lua/LICENSE").path) {
                try fm.copyItem(at: license, to: pack.appendingPathComponent("lua/LICENSE"))
            }
        }
        let appLua = root.appendingPathComponent("App.app/Contents/SharedSupport/rime-lua", isDirectory: true)
        try fm.createDirectory(at: appLua, withIntermediateDirectories: true)
        try fm.copyItem(at: removedFilter, to: appLua.appendingPathComponent(removedFilter.lastPathComponent))
        try fm.copyItem(at: auxCodeFilter, to: appLua.appendingPathComponent(auxCodeFilter.lastPathComponent))
        let user = root.appendingPathComponent("Rime", isDirectory: true)
        let logs = root.appendingPathComponent("logs", isDirectory: true)
        try fm.createDirectory(at: user, withIntermediateDirectories: true)
        try fm.createDirectory(at: logs, withIntermediateDirectories: true)
        return Setup(store: store, appLua: appLua, user: user, logs: logs)
    }

    /// The app's preparation (`LuaPackRimeSeam`), then librime started on the pack with a full check, as the app starts
    /// it (`RimeStartup.start`), its log in `logs`. The deploy must succeed.
    static func start(_ setup: Setup, scheme: PinyinScheme = .full, shapeCode: ShapeCode? = nil) throws -> RimeSession {
        try LuaPackRimeSeam.prepareAsTheApp(store: setup.store, appLua: setup.appLua, appTables: shapeCode == nil ? nil : auxCode,
                                               user: setup.user, scheme: scheme, shapeCode: shapeCode)
        try RimeService.shared.start(sharedDataDir: setup.pack, userDataDir: setup.user, logDir: setup.logs, fullCheck: true,
                                     openCCDir: RimeFixture.thirdParty.appendingPathComponent("opencc"))
        try #require(RimeService.shared.waitUntilReady(timeout: 180), "librime didn't deploy")
        #expect(RimeService.shared.deploymentStatus == .succeeded, "the deploy succeeds")
        let session = try #require(RimeService.shared.makeSession())
        try #require(session.selectSchema(scheme.schema), "couldn't select \(scheme.schema)")
        return session
    }

    // MARK: Typing

    static func candidates(_ keys: String, in session: RimeSession, pages: Int = 2) -> [String] {
        session.clearComposition()
        for byte in keys.utf8 { _ = session.processKey(Int32(byte), mask: 0) }
        var snapshot = session.snapshot()
        var all = snapshot.candidates.map(\.text)
        for _ in 1..<pages where !snapshot.isLastPage && !snapshot.candidates.isEmpty {
            _ = session.processKey(RimeKey.pageDown, mask: 0)
            snapshot = session.snapshot()
            all += snapshot.candidates.map(\.text)
        }
        session.clearComposition()
        return all
    }

    // MARK: What librime logged and deployed

    /// The Lua entries (`lua_translator@*date_translator`, `lua_filter@*search@radical_pinyin`, …) of the schemas librime
    /// deployed (the user folder's build/, with every patch applied) whose script is in neither Lua folder librime-lua
    /// reads (the pack's `lua/`, the user folder's `lua/`).
    static func luaEntriesWithoutTheirScript(_ setup: Setup) throws -> [String] {
        let fm = FileManager.default
        let build = setup.user.appendingPathComponent("build", isDirectory: true)
        let entry = try NSRegularExpression(pattern: #"lua_(?:processor|translator|filter|segmentor)@(\*?)([A-Za-z0-9_./-]+)"#)
        var missing: [String] = []
        for name in try fm.contentsOfDirectory(atPath: build.path) where name.hasSuffix(".schema.yaml") {
            let text = try String(contentsOf: build.appendingPathComponent(name), encoding: .utf8)
            for line in text.split(separator: "\n") {
                let code = String(line.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
                for match in entry.matches(in: code, range: NSRange(code.startIndex..., in: code)) {
                    guard let star = Range(match.range(at: 1), in: code), let module = Range(match.range(at: 2), in: code) else { continue }
                    let candidates: [String]
                    if code[star].isEmpty {
                        candidates = ["rime.lua"]  // a function of rime.lua, librime-lua's older way
                    } else {
                        let path = code[module].replacingOccurrences(of: ".", with: "/")
                        candidates = ["lua/\(path).lua", "lua/\(path)/init.lua"]
                    }
                    let found = [setup.pack, setup.user].contains { folder in
                        candidates.contains { fm.fileExists(atPath: folder.appendingPathComponent($0).path) }
                    }
                    if !found { missing.append("\(name): \(code[module])") }
                }
            }
        }
        return Array(Set(missing)).sorted()
    }

    static func day(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    // MARK: Scenarios

    static let scenarios: [String: @Sendable (URL) throws -> Void] = [
        // The new pack, with `lua/`: rime-ice's Lua features work from the pack's folder, the lunar database is copied into
        // the user folder from the pack's copy, the app's own filter works beside the pack's scripts.
        "pack-with-lua": { root in
            let setup = try setUp(root, withLua: true)
            let session = try start(setup)
            let fm = FileManager.default

            // The pack's own `lua/` stays the pack's: a real folder, its scripts its own files.
            let lua = setup.pack.appendingPathComponent("lua")
            #expect((try? fm.destinationOfSymbolicLink(atPath: lua.path)) == nil, "the pack's lua/ is a folder, not a link to the app's")
            let date = lua.appendingPathComponent("date_translator.lua")
            #expect((try? fm.destinationOfSymbolicLink(atPath: date.path)) == nil && fm.fileExists(atPath: date.path),
                    "rime-ice's date_translator.lua is the pack's own file")

            // Dates (rq), from rime-ice's date_translator.lua in the pack.
            let before = day(Date())
            let rq = candidates("rq", in: session)
            let after = day(Date())
            #expect(rq.contains(before) || rq.contains(after), "rq → \(rq.prefix(8)): no date (\(before))")
            // The calculator (cC…), from calc_translator.lua.
            let calc = candidates("cC1+2", in: session)
            #expect(calc.contains("3") || calc.contains { $0.hasSuffix("=3") }, "cC1+2 → \(calc.prefix(8))")
            // The lunar date (N + a date), from lunar.lua reading lua/lunar.db in the user folder: 2025-01-29 was the first day
            // of the first lunar month.
            let lunar = candidates("N20250129", in: session)
            #expect(lunar.contains { $0.contains("正月初一") }, "N20250129 → \(lunar.prefix(8))")

            // lunar.db supplied to the user folder from the pack's copy.
            let copied = setup.user.appendingPathComponent("lua/lunar.db")
            #expect(fm.fileExists(atPath: copied.path), "lua/lunar.db copied into the user folder")
            #expect((try? Data(contentsOf: copied)) == (try? Data(contentsOf: lua.appendingPathComponent("lunar.db"))),
                    "the user folder's lunar.db is the pack's")

            // The app's own filter of the candidates removed, linked beside the pack's scripts, works.
            let shown = candidates("nihao", in: session, pages: 1)
            #expect(shown.contains("你好"), "nihao → \(shown)")
            session.setRemovedCandidates(["你好"])
            let filtered = candidates("nihao", in: session, pages: 1)
            #expect(!filtered.contains("你好"), "a removed candidate stays removed: \(filtered)")
            session.setRemovedCandidates([])

            let missing = try luaEntriesWithoutTheirScript(setup)
            #expect(missing.isEmpty, "the deployed schemas load Lua whose script isn't there: \(missing)")
        },

        // A pack from before (1.0.0): no `lua/` of its own. The deploy succeeds, nothing about Lua goes wrong, pinyin types,
        // and the app's own filter of the candidates removed works.
        "pack-without-lua": { root in
            let setup = try setUp(root, withLua: false)
            let session = try start(setup)

            let nihao = candidates("nihao", in: session, pages: 1)
            #expect(nihao.prefix(3).contains("你好"), "nihao → \(nihao)")
            let zhongguo = candidates("zhongguo", in: session, pages: 1)
            #expect(zhongguo.prefix(3).contains("中国"), "zhongguo → \(zhongguo)")
            let a = candidates("a", in: session, pages: 1)
            #expect(!a.isEmpty, "a → no candidates")

            // The app's filter of the candidates removed, where the app linked its script into the pack.
            if FileManager.default.fileExists(atPath: setup.pack.appendingPathComponent("lua/\(RemovedCandidates.luaFilter).lua").path) {
                session.setRemovedCandidates(["你好"])
                let filtered = candidates("nihao", in: session, pages: 1)
                #expect(!filtered.contains("你好") && !filtered.isEmpty, "the app's filter of the candidates removed works: \(filtered)")
                session.setRemovedCandidates([])
            }

            let missing = try luaEntriesWithoutTheirScript(setup)
            #expect(missing.isEmpty, "the deployed schemas load Lua whose script isn't there: \(missing)")
        },

        // A pack from before with a shape code on (Moqi, a table the app carries): pinyin types, and the shape codes'
        // filter, the app's own aux_code.lua, works where it is linked into the pack.
        "pack-without-lua-shape-code": { root in
            let setup = try setUp(root, withLua: false)
            let session = try start(setup, shapeCode: .moqi)

            let yu = candidates("yu", in: session, pages: 1)
            #expect(yu.contains("鱼"), "yu → \(yu)")
            // The shape codes' filter, where the app linked its script into the pack.
            if FileManager.default.fileExists(atPath: setup.pack.appendingPathComponent("lua/\(ShapeCode.luaFilter).lua").path) {
                let fish = candidates("yu`da", in: session, pages: 1)
                #expect(fish.first == "鱼", "yu`da with Moqi → \(fish)")
            }

            let missing = try luaEntriesWithoutTheirScript(setup)
            #expect(missing.isEmpty, "the deployed schemas load Lua whose script isn't there: \(missing)")
        },

        // A pack from before with a Shuangpin scheme (Microsoft's): its schema has rime-ice's Lua entries too; the deploy
        // succeeds, it types, and loads no Lua whose script isn't there.
        "pack-without-lua-shuangpin": { root in
            let setup = try setUp(root, withLua: false)
            let session = try start(setup, scheme: .microsoft)
            #expect(session.schema == PinyinScheme.microsoft.schema)

            // ni hao in Microsoft Shuangpin: n i, h ao (k).
            let nihao = candidates("nihk", in: session, pages: 1)
            #expect(nihao.prefix(3).contains("你好"), "nihk → \(nihao)")

            let missing = try luaEntriesWithoutTheirScript(setup)
            #expect(missing.isEmpty, "the deployed schemas load Lua whose script isn't there: \(missing)")
            let built = FileManager.default.fileExists(atPath: setup.user.appendingPathComponent("build/\(PinyinScheme.microsoft.schema).schema.yaml").path)
            #expect(built, "\(PinyinScheme.microsoft.schema) was deployed")
        },
    ]
}

@Suite(.serialized, .enabled(if: LuaPackRime.worker != nil))
struct LuaPackRimeAcceptanceWorker {
    @Test func runScenario() throws {
        let scenario = try #require(LuaPackRime.worker)
        let root = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment[LuaPackRime.rootKey]))
        let run = try #require(LuaPackRime.scenarios[scenario], "unknown scenario \(scenario)")
        try run(root)
        print("LUAPACK_WORKER_FINISHED:\(scenario)")
    }
}

@Suite("rime-ice's Lua in the Chinese pack: librime", .serialized, .enabled(if: LuaPackRime.worker == nil),
       .enabled(if: LuaPackRime.dataAvailable || RimeFixture.dataRequired,
                "needs rime-ice's data with its Lua, and rime-lua-aux-code's filter and tables (make deps)"))
struct LuaInChinesePackRimeAcceptanceTests {
    /// With the new pack (its own `lua/`): dates (rq), the calculator (cC…) and the lunar date (N…) come from the pack's
    /// scripts; lunar.db is copied into the user folder from the pack's; the app's filter works; no Lua error.
    @Test func aPackWithItsLuaHasRimeIcesLuaFeatures() throws {
        let errors = try LuaPackRime.run("pack-with-lua")
        #expect(errors.isEmpty, "Lua errors in the Rime log: \(errors.prefix(5))")
    }

    /// With a pack from before (no `lua/`): the deploy succeeds, pinyin types, the app's filter of the candidates removed
    /// works where it is linked in, the deployed schemas load no Lua whose script is missing, and the Rime log has no Lua
    /// error.
    @Test func aPackWithoutLuaTypesPinyinWithoutLuaErrors() throws {
        let errors = try LuaPackRime.run("pack-without-lua")
        #expect(errors.isEmpty, "Lua errors in the Rime log: \(errors.prefix(5))")
    }

    /// With a pack from before and a shape code on: pinyin types, the shape codes' filter (the app's aux_code.lua) works
    /// where it is linked in, no Lua error.
    @Test func aPackWithoutLuaKeepsTheShapeCodeFilter() throws {
        let errors = try LuaPackRime.run("pack-without-lua-shape-code")
        #expect(errors.isEmpty, "Lua errors in the Rime log: \(errors.prefix(5))")
    }

    /// With a pack from before and a Shuangpin scheme: its schema's Lua entries are left out too; it types, no Lua error.
    @Test func aPackWithoutLuaTypesShuangpinWithoutLuaErrors() throws {
        let errors = try LuaPackRime.run("pack-without-lua-shuangpin")
        #expect(errors.isEmpty, "Lua errors in the Rime log: \(errors.prefix(5))")
    }
}
