import AllInOneIMECore
@testable import AllInOneIMERime
import Foundation
import Testing
#if canImport(Darwin)
import Darwin
#endif

// Real librime acceptance for "a Chinese pack from before (no `lua/`) types pinyin whoever owns the schema's patch"
// (AllInOneIME 0.7.7, the review of 0.7.7/gpl-out-of-app, its blocker B1; the spec's R3: "Before the pack has `lua/`
// … Chinese typing behaves as today before the pack: no crash, no Lua error in the Rime log, no broken schema"), written
// from the review's text by a separate agent; the implementer doesn't edit it (AGENTS.md rule 11) but for
// `StandInLuaRimeSeam`, below.
//
// The review: with pack 1.0.0 (no `lua/`) and the user's OWN `rime_ice.custom.yaml` (one the app didn't write: no marker
// line of the app's; `patch:` / `menu/page_size: 6`), the app leaves the file alone, so the patch that leaves the schema's
// Lua entries out never goes in: librime-lua fails to load each of rime-ice's 12 modules ("lua_gears.cc … Lua Compoment
// of initialize error"), and pinyin gives no candidate at all (nihao, zhongguo, a: []). A Shuangpin user's own
// `<schema>.custom.yaml` takes the same path. Required (the review's recommended fix, decided for this change): when the
// pack lacks rime-ice's scripts, the app supplies stand-ins of its own that do nothing (a translator that yields nothing,
// a filter that passes every candidate on, a processor that returns noop) for the missing modules, linked into the pack's
// `lua/` by module name, so that no schema patch is needed and nobody's patch matters. They are the app's, not rime-ice's
// (not GPL): no file of the app's is named as a rime-ice script is, none has a rime-ice script's text, and the bundle
// audit (Scripts/check-bundle-licenses.sh) still passes with them. They never take the place of the pack's own scripts.
//
// How it is checked: as LuaInChinesePackRimeAcceptanceTests checks it (its seam, `LuaPackRimeSeam.prepareAsTheApp`, is
// the app's preparation here too): rime-ice's data from `make deps` linked into a pack folder, its `lua/` left out (1.0.0)
// or copied in (1.1.0); the app's own Lua in a folder standing in for the app's Contents/SharedSupport/rime-lua (this
// file's seam); each librime scenario in a process of its own, its own temporary Rime folders, never the user's.

/// THE ONE PLACE this file names where the app's own Lua comes from: what `make app` puts in the app's
/// Contents/SharedSupport/rime-lua (`RimeDirectories.code`), which the app links into the pack (`LanguagePackStore.linkCode`).
/// As written, every file of the repository's Resources/rime/lua (its folders kept) and rime-lua-aux-code's filter
/// (aux_code.lua, from `make deps`). If the stand-ins come from elsewhere in the repository (or are made by the app
/// rather than carried), change THIS to lay the folder out as `make app` does, and nothing else in this file.
enum StandInLuaRimeSeam {
    static func fillAppLua(_ folder: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let ours = RimeFixture.root.appendingPathComponent("Resources/rime/lua", isDirectory: true)
        for item in try fm.contentsOfDirectory(atPath: ours.path) {
            try fm.copyItem(at: ours.appendingPathComponent(item), to: folder.appendingPathComponent(item))
        }
        let auxCode = RimeFixture.thirdParty.appendingPathComponent("rime-aux-code/lua/\(ShapeCode.luaFilter).lua")
        try fm.copyItem(at: auxCode, to: folder.appendingPathComponent(auxCode.lastPathComponent))
    }
}

private enum StandInRime {
    static let workerKey = "ALLINONEIME_STANDIN_LUA_ACCEPTANCE_WORKER"
    static let rootKey = "ALLINONEIME_STANDIN_LUA_ACCEPTANCE_ROOT"
    static var worker: String? { ProcessInfo.processInfo.environment[workerKey] }

    /// rime-ice's `lua/` as `make deps` unpacks it (its 29 scripts, lunar.db, from rime-ice 2026.06.30's full.zip).
    static let iceLua = RimeFixture.sharedData.appendingPathComponent("lua", isDirectory: true)

    static var dataAvailable: Bool {
        ["build/rime_ice.table.bin", "rime_ice.schema.yaml", "\(PinyinScheme.microsoft.schema).schema.yaml", "lua/date_translator.lua",
         "lua/cold_word_drop/filter.lua"].allSatisfy {
            FileManager.default.fileExists(atPath: RimeFixture.sharedData.appendingPathComponent($0).path)
        } && FileManager.default.fileExists(atPath: RimeFixture.thirdParty.appendingPathComponent("rime-aux-code/lua/\(ShapeCode.luaFilter).lua").path)
    }

    /// The user's own patch the review used: no marker line of the app's, one setting of the user's.
    static let usersPatch = "patch:\n  menu/page_size: 6\n"

    // MARK: rime-ice's scripts

    /// rime-ice's scripts, by their path in its `lua/` ("date_translator.lua", "cold_word_drop/filter.lua").
    static func iceScripts() throws -> [String] {
        let fm = FileManager.default
        guard let walker = fm.enumerator(atPath: iceLua.path) else { return [] }
        var scripts: [String] = []
        for case let path as String in walker where path.hasSuffix(".lua") { scripts.append(path) }
        try #require(scripts.count >= 29, "rime-ice's lua/ in \(iceLua.path) has \(scripts.count) scripts")
        return scripts.sorted()
    }

    /// Whether `relative` (a path in a Lua folder) is named as one of rime-ice's scripts or its database is: one of its
    /// top-level scripts' names anywhere, anything in a folder named as its `cold_word_drop/`, lunar.db.
    static func isNamedAsRimeIces(_ relative: String, scripts: [String]) -> Bool {
        let name = (relative as NSString).lastPathComponent
        let topLevel = Set(scripts.filter { !$0.contains("/") })
        let folders = Set(scripts.compactMap { $0.contains("/") ? $0.components(separatedBy: "/").first : nil })
        return topLevel.contains(name) || name == "lunar.db" || relative.components(separatedBy: "/").dropLast().contains { folders.contains($0) }
            || folders.contains(name)
    }

    // MARK: The pack and the app

    struct Setup {
        let store: LanguagePackStore
        let appLua: URL
        let user: URL
        let logs: URL
        var pack: URL { store.folder(.chinesePinyin) }
    }

    /// The Chinese pack installed in `root`: rime-ice's data linked in (not its `lua/`); `withLua`: rime-ice's `lua/`
    /// copied in as the pack's own folder (1.1.0), else none (1.0.0). The app's own Lua laid out by the seam.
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
        if withLua { try fm.copyItem(at: iceLua, to: pack.appendingPathComponent("lua")) }
        let appLua = root.appendingPathComponent("App.app/Contents/SharedSupport/rime-lua", isDirectory: true)
        try StandInLuaRimeSeam.fillAppLua(appLua)
        let user = root.appendingPathComponent("Rime", isDirectory: true)
        let logs = root.appendingPathComponent("logs", isDirectory: true)
        try fm.createDirectory(at: user, withIntermediateDirectories: true)
        try fm.createDirectory(at: logs, withIntermediateDirectories: true)
        return Setup(store: store, appLua: appLua, user: user, logs: logs)
    }

    /// The user's own patch of `schema` (`<schema>.custom.yaml` in the user folder), written before the app prepares.
    @discardableResult
    static func writeUsersPatch(_ setup: Setup, schema: String) throws -> URL {
        let file = setup.user.appendingPathComponent("\(schema).custom.yaml")
        try Data(usersPatch.utf8).write(to: file)
        return file
    }

    static func prepare(_ setup: Setup, scheme: PinyinScheme) throws {
        try LuaPackRimeSeam.prepareAsTheApp(store: setup.store, appLua: setup.appLua, appTables: nil, user: setup.user,
                                               scheme: scheme, shapeCode: nil)
    }

    /// The app's preparation, then librime started on the pack with a full check, as the app starts it. The deploy
    /// must succeed.
    static func start(_ setup: Setup, scheme: PinyinScheme) throws -> RimeSession {
        try prepare(setup, scheme: scheme)
        try RimeService.shared.start(sharedDataDir: setup.pack, userDataDir: setup.user, logDir: setup.logs, fullCheck: true,
                                     openCCDir: RimeFixture.thirdParty.appendingPathComponent("opencc"))
        try #require(RimeService.shared.waitUntilReady(timeout: 180), "librime didn't deploy")
        #expect(RimeService.shared.deploymentStatus == .succeeded, "the deploy succeeds")
        let session = try #require(RimeService.shared.makeSession())
        try #require(session.selectSchema(scheme.schema), "couldn't select \(scheme.schema)")
        return session
    }

    static func candidates(_ keys: String, in session: RimeSession) -> [String] {
        session.clearComposition()
        for byte in keys.utf8 { _ = session.processKey(Int32(byte), mask: 0) }
        let shown = session.snapshot().candidates.map(\.text)
        session.clearComposition()
        return shown
    }

    // MARK: What librime deployed

    /// The Lua modules (`date_translator`, `cold_word_drop.filter`, …) the schema files in `folder` name in their
    /// `lua_processor@*…`, `lua_translator@*…`, `lua_filter@*…`, `lua_segmentor@*…` entries (comments left out), as paths
    /// in a Lua folder ("cold_word_drop/filter.lua"), per schema file.
    static func luaModules(in files: [URL]) throws -> [String: Set<String>] {
        let entry = try NSRegularExpression(pattern: #"lua_(?:processor|translator|filter|segmentor)@\*([A-Za-z0-9_./-]+)"#)
        var modules: [String: Set<String>] = [:]
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for line in text.split(separator: "\n") {
                let code = String(line.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
                for match in entry.matches(in: code, range: NSRange(code.startIndex..., in: code)) {
                    guard let module = Range(match.range(at: 1), in: code) else { continue }
                    modules[file.lastPathComponent, default: []].insert(code[module].replacingOccurrences(of: ".", with: "/") + ".lua")
                }
            }
        }
        return modules
    }

    /// The deployed schemas' (the user folder's build/, every patch applied) Lua modules whose script is in neither Lua
    /// folder librime-lua reads (the pack's `lua/`, the user folder's `lua/`).
    static func luaEntriesWithoutTheirScript(_ setup: Setup) throws -> [String] {
        let fm = FileManager.default
        let build = setup.user.appendingPathComponent("build", isDirectory: true)
        let schemas = try fm.contentsOfDirectory(atPath: build.path).filter { $0.hasSuffix(".schema.yaml") }.map { build.appendingPathComponent($0) }
        var missing: [String] = []
        for (schema, modules) in try luaModules(in: schemas) {
            for module in modules {
                let candidates = [module, module.replacingOccurrences(of: ".lua", with: "/init.lua")]
                let found = [setup.pack, setup.user].contains { folder in
                    candidates.contains { fm.fileExists(atPath: folder.appendingPathComponent("lua/\($0)").path) }
                }
                if !found { missing.append("\(schema): \(module)") }
            }
        }
        return missing.sorted()
    }

    // MARK: Running a scenario in a process of its own

    /// Runs `scenario` in a process of its own, in a folder of its own, and returns librime's error and warning lines
    /// about Lua from its log files and the process's standard error (librime-lua writes there).
    @discardableResult
    static func run(_ scenario: String) throws -> [String] {
        // No "lua" in the folder's name: the lines are searched for it.
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("standin-rime-\(UUID().uuidString)")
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
            process.arguments = ["--test-bundle-path", path, "--filter", "StandInLuaRimeAcceptanceWorker", path,
                                 "--testing-library", "swift-testing"]
        } else {
            process.arguments = ["--testing-library", "swift-testing", "--filter", "StandInLuaRimeAcceptanceWorker"]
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
        // The scenario's own expectations failing: said, and its Lua errors still read below.
        #expect(process.terminationReason == .exit && process.terminationStatus == 0, "\(scenario):\n\(report.suffix(6000))")
        try #require(report.contains("STANDIN_WORKER_FINISHED:\(scenario)"), "\(scenario) didn't run:\n\(report.suffix(6000))")
        var lines = report.components(separatedBy: "\n")
        let logs = root.appendingPathComponent("logs", isDirectory: true)
        for name in (try? FileManager.default.contentsOfDirectory(atPath: logs.path)) ?? [] where name.contains(".INFO") {
            lines += ((try? String(contentsOf: logs.appendingPathComponent(name), encoding: .utf8)) ?? "").components(separatedBy: "\n")
        }
        return luaErrors(in: lines, paths: [root.path, root.resolvingSymlinksInPath().path, RimeFixture.thirdParty.path])
    }

    /// glog's error, fatal and warning lines ("E20261205 19:06:33.007 … lua_gears.cc:131] …") that are about Lua, `paths`
    /// taken out of them first, one of each.
    static func luaErrors(in lines: [String], paths: [String]) -> [String] {
        var seen = Set<String>(), errors: [String] = []
        for line in lines {
            var text = line.trimmingCharacters(in: .whitespaces)
            guard text.range(of: #"^[EWF]\d{8} "#, options: .regularExpression) != nil else { continue }
            for path in paths where !path.isEmpty { text = text.replacingOccurrences(of: path, with: "<test>") }
            guard text.range(of: "lua", options: .caseInsensitive) != nil else { continue }
            let message = text.split(separator: "]", maxSplits: 1).last.map(String.init) ?? text
            if seen.insert(message).inserted { errors.append(text) }
        }
        return errors
    }

    // MARK: Scenarios

    static let scenarios: [String: @Sendable (URL) throws -> Void] = [
        // Pack 1.0.0 and the user's own rime_ice.custom.yaml: the deploy succeeds, pinyin has its candidates, the user's
        // file is as they wrote it (and its setting deployed), every Lua entry of the deployed schemas finds a script.
        "users-own-rime-ice-patch": { root in
            let setup = try setUp(root, withLua: false)
            let patch = try writeUsersPatch(setup, schema: "rime_ice")
            let session = try start(setup, scheme: .full)

            let nihao = candidates("nihao", in: session)
            #expect(nihao.prefix(3).contains("你好"), "nihao → \(nihao)")
            let zhongguo = candidates("zhongguo", in: session)
            #expect(zhongguo.prefix(3).contains("中国"), "zhongguo → \(zhongguo)")
            let a = candidates("a", in: session)
            #expect(!a.isEmpty, "a → no candidates")

            #expect((try? String(contentsOf: patch, encoding: .utf8)) == usersPatch, "the user's rime_ice.custom.yaml is left as they wrote it")
            let deployed = (try? String(contentsOf: setup.user.appendingPathComponent("build/rime_ice.schema.yaml"), encoding: .utf8)) ?? ""
            #expect(deployed.contains("page_size: 6"), "the user's patch is deployed (menu/page_size: 6)")
            let missing = try luaEntriesWithoutTheirScript(setup)
            #expect(missing.isEmpty, "the deployed schemas name Lua the pack's lua/ has no script for: \(missing)")
        },

        // Pack 1.0.0, Microsoft Shuangpin, and the user's own double_pinyin_mspy.custom.yaml: the same.
        "users-own-shuangpin-patch": { root in
            let setup = try setUp(root, withLua: false)
            let schema = PinyinScheme.microsoft.schema
            let patch = try writeUsersPatch(setup, schema: schema)
            let session = try start(setup, scheme: .microsoft)
            #expect(session.schema == schema)

            // ni hao in Microsoft Shuangpin: n i, h ao (k).
            let nihao = candidates("nihk", in: session)
            #expect(nihao.prefix(3).contains("你好"), "nihk → \(nihao)")
            // zhong guo: v s, g uo (o).
            let zhongguo = candidates("vsgo", in: session)
            #expect(zhongguo.prefix(3).contains("中国"), "vsgo → \(zhongguo)")

            #expect((try? String(contentsOf: patch, encoding: .utf8)) == usersPatch, "the user's \(schema).custom.yaml is left as they wrote it")
            let built = setup.user.appendingPathComponent("build/\(schema).schema.yaml")
            #expect(FileManager.default.fileExists(atPath: built.path), "\(schema) was deployed")
            let missing = try luaEntriesWithoutTheirScript(setup)
            #expect(missing.isEmpty, "the deployed schemas name Lua the pack's lua/ has no script for: \(missing)")
        },
    ]
}

@Suite(.serialized, .enabled(if: StandInRime.worker != nil))
struct StandInLuaRimeAcceptanceWorker {
    @Test func runScenario() throws {
        let scenario = try #require(StandInRime.worker)
        let root = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment[StandInRime.rootKey]))
        let run = try #require(StandInRime.scenarios[scenario], "unknown scenario \(scenario)")
        try run(root)
        print("STANDIN_WORKER_FINISHED:\(scenario)")
    }
}

@Suite("A pack without lua/ types whoever owns the schema's patch: the app's stand-ins", .serialized,
       .enabled(if: StandInRime.worker == nil),
       .enabled(if: StandInRime.dataAvailable || RimeFixture.dataRequired,
                "needs rime-ice's data with its Lua, and rime-lua-aux-code's filter (make deps)"))
struct RimeIceLuaStandInsRimeAcceptanceTests {
    /// Pack 1.0.0 with the user's own rime_ice.custom.yaml (`patch:` / `menu/page_size: 6`, no marker of the app's):
    /// nihao → 你好, zhongguo → 中国, a has candidates; no Lua error in the Rime log or on standard error; every Lua
    /// entry of the deployed schemas finds a script; the user's file is left as it is.
    @Test func aPackWithoutLuaAndTheUsersOwnRimeIcePatchTypesPinyin() throws {
        let errors = try StandInRime.run("users-own-rime-ice-patch")
        #expect(errors.isEmpty, "Lua errors in the Rime log: \(errors.prefix(5))")
    }

    /// Pack 1.0.0, Microsoft Shuangpin, the user's own double_pinyin_mspy.custom.yaml: nihk → 你好, vsgo → 中国, no Lua
    /// error, every Lua entry finds a script, the user's file left as it is.
    @Test func aPackWithoutLuaAndTheUsersOwnShuangpinPatchTypes() throws {
        let errors = try StandInRime.run("users-own-shuangpin-patch")
        #expect(errors.isEmpty, "Lua errors in the Rime log: \(errors.prefix(5))")
    }

    /// Without librime: after the app's preparation of pack 1.0.0 (the user's own patches in place), every Lua module the
    /// schemas the app may deploy name (rime-ice's and each Shuangpin scheme's) is a script in the pack's `lua/`, and none
    /// of those scripts is rime-ice's (its text) or names the GPL: the app's stand-ins.
    @Test func thePackWithoutLuaGetsAStandInForEveryModule() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("standin-static-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let setup = try StandInRime.setUp(root, withLua: false)
        try StandInRime.writeUsersPatch(setup, schema: "rime_ice")
        let schemes = PinyinScheme.allCases.filter { $0.schema == "rime_ice" || $0.schema.hasPrefix("double_pinyin") }
        for scheme in schemes where scheme != .full { try StandInRime.writeUsersPatch(setup, schema: scheme.schema) }
        try StandInRime.prepare(setup, scheme: .full)

        let schemaFiles = Set(schemes.map(\.schema) + ["rime_ice"]).map { setup.pack.appendingPathComponent("\($0).schema.yaml") }
        let modules = try StandInRime.luaModules(in: schemaFiles).values.reduce(into: Set<String>()) { $0.formUnion($1) }
        try #require(modules.count >= 12, "rime-ice's schemas name \(modules.count) Lua modules: \(modules.sorted())")
        let lua = setup.pack.appendingPathComponent("lua", isDirectory: true)
        let missing = modules.filter { !FileManager.default.fileExists(atPath: lua.appendingPathComponent($0).path) }.sorted()
        #expect(missing.isEmpty, "the pack has no lua/ and the app supplied no stand-in for \(missing.count) of \(modules.count) modules: \(missing)")

        for module in modules.sorted() {
            let url = lua.appendingPathComponent(module)
            guard let text = try? Data(contentsOf: url) else { continue }
            let rimeIce = try? Data(contentsOf: StandInRime.iceLua.appendingPathComponent(module))
            #expect(rimeIce == nil || text != rimeIce, "the stand-in for \(module) is rime-ice's own script (GPL-3.0)")
            let header = String(decoding: text.prefix(20480), as: UTF8.self)
            #expect(header.range(of: #"(^|[^A-Za-z])A?GPL([^A-Za-z]|v[0-9]|$)|General Public License"#, options: .regularExpression) == nil
                    || header.contains("Lesser"), "the stand-in for \(module) names the GPL")
        }
    }

    /// The app's own Lua (what `make app` carries, the stand-ins with it): no file named as one of rime-ice's scripts or
    /// its database is, none with the text of one, and the bundle audit passes an app holding it.
    @Test func theAppsOwnLuaIsNotRimeIces() throws {
        let fm = FileManager.default
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("standin-app-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: root) }
        let app = root.appendingPathComponent("AllInOneIME.app", isDirectory: true)
        let appLua = app.appendingPathComponent("Contents/SharedSupport/rime-lua", isDirectory: true)
        try StandInLuaRimeSeam.fillAppLua(appLua)

        let scripts = try StandInRime.iceScripts()
        var iceTexts: [Data: String] = [:]
        for script in scripts { if let data = try? Data(contentsOf: StandInRime.iceLua.appendingPathComponent(script)) { iceTexts[data] = script } }
        if let database = try? Data(contentsOf: StandInRime.iceLua.appendingPathComponent("lunar.db")) { iceTexts[database] = "lunar.db" }
        let files = (fm.enumerator(atPath: appLua.path)?.allObjects as? [String] ?? []).filter { path in
            var folder: ObjCBool = false
            return fm.fileExists(atPath: appLua.appendingPathComponent(path).path, isDirectory: &folder) && !folder.boolValue
        }
        try #require(!files.isEmpty, "the app's Lua folder is empty")
        let named = files.filter { StandInRime.isNamedAsRimeIces($0, scripts: scripts) }
        #expect(named.isEmpty, "files of the app's Lua named as rime-ice's are: \(named)")
        let copied = files.compactMap { path in
            (try? Data(contentsOf: appLua.appendingPathComponent(path))).flatMap { iceTexts[$0] }.map { "\(path) (rime-ice's \($0))" }
        }
        #expect(copied.isEmpty, "files of the app's Lua with the text of rime-ice's: \(copied)")

        // The audit, on an app holding the app's Lua, with the notices the app ships.
        let notices = app.appendingPathComponent("Contents/Resources/THIRD_PARTY_NOTICES.md")
        try fm.createDirectory(at: notices.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.copyItem(at: RimeFixture.root.appendingPathComponent("THIRD_PARTY_NOTICES.md"), to: notices)
        let script = RimeFixture.root.appendingPathComponent("Scripts/check-bundle-licenses.sh")
        try #require(fm.isExecutableFile(atPath: script.path), "Scripts/check-bundle-licenses.sh is missing")
        let output = root.appendingPathComponent("audit.txt")
        fm.createFile(atPath: output.path, contents: nil)
        let handle = try FileHandle(forWritingTo: output)
        let process = Process()
        process.executableURL = script
        process.arguments = [app.path]
        process.currentDirectoryURL = RimeFixture.root
        process.standardOutput = handle
        process.standardError = handle
        process.standardInput = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        try handle.close()
        let report = (try? String(contentsOf: output, encoding: .utf8)) ?? ""
        #expect(process.terminationStatus == 0, "the audit fails the app's own Lua: \(report.suffix(1500))")
    }

    /// The new pack (its own `lua/`, rime-ice's scripts): after the app's preparation every script of rime-ice's in it is
    /// still the pack's own file with rime-ice's text, none replaced by a stand-in or linked to the app's.
    @Test func theStandInsNeverReplaceThePacksOwnScripts() throws {
        let fm = FileManager.default
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("standin-new-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: root) }
        let setup = try StandInRime.setUp(root, withLua: true)
        try StandInRime.prepare(setup, scheme: .full)
        let lua = setup.pack.appendingPathComponent("lua", isDirectory: true)
        var replaced: [String] = []
        for script in try StandInRime.iceScripts() {
            let url = lua.appendingPathComponent(script)
            let linked = (try? fm.destinationOfSymbolicLink(atPath: url.path)) != nil
            if linked || (try? Data(contentsOf: url)) != (try? Data(contentsOf: StandInRime.iceLua.appendingPathComponent(script))) {
                replaced.append(script)
            }
        }
        #expect(replaced.isEmpty, "scripts of the pack's own replaced: \(replaced)")
    }
}
