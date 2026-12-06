import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime

/// The app's stand-ins for the Lua modules a Chinese pack from before 1.1.0 has no script for (`LuaStandIn`), with
/// librime: a script of the user's own of a module's name (the Rime user folder's `lua/`, which librime-lua reads first)
/// still wins over the stand-in; once the pack has rime-ice's scripts (the automatic update), the next deployment in the
/// same process loads them, the stand-ins being kept out of Lua's module cache; and a module only the user's own patch
/// names (one of rime-ice's optional ones) gets a stand-in too. Each in a process of its own (`RimeWorker`): librime
/// starts once per process.
struct LuaStandInRimeTests {
    let root = TestScratch.temporary("rime-standin-\(UUID().uuidString)")

    static var runs: Bool { RimeWorker.scenario == nil && (dataAvailable || RimeWorker.required) }
    static var dataAvailable: Bool {
        RimeWorker.dataAvailable && FileManager.default.fileExists(atPath: iceLua.appendingPathComponent("date_translator.lua").path)
    }
    static let iceLua = RimeFixture.sharedData.appendingPathComponent("lua", isDirectory: true)

    @Test(.enabled(if: runs)) func aUsersOwnScriptWinsOverTheStandIn() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try RimeWorker.run("standin-users-own-script", root: root)
    }

    @Test(.enabled(if: runs)) func thePacksScriptsAreLoadedAtTheNextDeployment() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try RimeWorker.run("standin-then-the-packs-scripts", root: root)
    }

    /// Pack 1.0.0 and the user's own rime_ice.custom.yaml adding one of rime-ice's optional modules as its script says
    /// (`engine/filters/@next: lua_filter@*cn_en_spacer`), which no schema of the pack's names (the review's B4): it gets
    /// a stand-in too, so pinyin has its candidates (nihao → 你好) and librime logs no Lua error.
    @Test(.enabled(if: runs)) func aModuleTheUsersPatchAddsGetsAStandIn() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try RimeWorker.run("standin-users-patch-adds-a-module", root: root)
        let errors = Self.luaErrors(in: root)
        #expect(errors.isEmpty, "Lua errors in the Rime log: \(errors.prefix(5))")
    }

    /// glog's error, warning and fatal lines about Lua ("E20261206 … lua_gears.cc:83] … module 'x' not found") that a
    /// scenario run in `root` left on its standard error (`RimeWorker`'s output.txt) and in its log folder (`logs`), the
    /// test's own folders taken out of them first (their paths may have "lua" in them).
    static func luaErrors(in root: URL) -> [String] {
        let logs = root.appendingPathComponent("logs", isDirectory: true)
        let files = [root.appendingPathComponent("output.txt")]
            + ((try? FileManager.default.contentsOfDirectory(atPath: logs.path)) ?? []).filter { $0.contains(".INFO") }.map { logs.appendingPathComponent($0) }
        let paths = [root.path, root.resolvingSymlinksInPath().path, RimeFixture.thirdParty.path, RimeFixture.root.path]
        return files.flatMap { ((try? String(contentsOf: $0, encoding: .utf8)) ?? "").components(separatedBy: "\n") }.filter { line in
            var text = line.trimmingCharacters(in: .whitespaces)
            guard text.range(of: #"^[EWF]\d{8} "#, options: .regularExpression) != nil else { return false }
            for path in paths { text = text.replacingOccurrences(of: path, with: "<test>") }
            return text.range(of: "lua", options: .caseInsensitive) != nil
        }
    }

    // MARK: Set up as the app

    struct Setup {
        let store: LanguagePackStore
        let appLua: URL
        let user: URL
        var pack: URL { store.folder(.chinesePinyin) }
    }

    /// Pack 1.0.0 in `root` (rime-ice's data linked in, not its `lua/`), the app's own Lua beside it.
    static func setUp(_ root: URL) throws -> Setup {
        let fm = FileManager.default
        let store = LanguagePackStore(directory: root.appendingPathComponent("LanguagePacks", isDirectory: true))
        let pack = store.folder(.chinesePinyin)
        try fm.createDirectory(at: pack, withIntermediateDirectories: true)
        for item in try fm.contentsOfDirectory(atPath: RimeFixture.sharedData.path) where !["lua", "pack.json", "install.json"].contains(item) {
            try fm.createSymbolicLink(at: pack.appendingPathComponent(item), withDestinationURL: RimeFixture.sharedData.appendingPathComponent(item))
        }
        let appLua = root.appendingPathComponent("App.app/Contents/SharedSupport/rime-lua", isDirectory: true)
        try fm.createDirectory(at: appLua, withIntermediateDirectories: true)
        try fm.copyItem(at: RemovedCandidatesFilterRimeTests.script, to: appLua.appendingPathComponent(RemovedCandidatesFilterRimeTests.script.lastPathComponent))
        let user = root.appendingPathComponent("Rime", isDirectory: true)
        try fm.createDirectory(at: user, withIntermediateDirectories: true)
        return Setup(store: store, appLua: appLua, user: user)
    }

    /// What the app does before librime starts (`RimeStartup.start`): its Lua linked, the stand-ins placed (for the
    /// modules the user folder's own files name too), the patch.
    static func prepare(_ setup: Setup) throws {
        try setup.store.linkCode(.chinesePinyin, from: setup.appLua, userDir: setup.user)
        _ = try FuzzyPinyin.apply([], characters: .simplified, scheme: .full, shapeCode: nil,
                                  schema: setup.pack.appendingPathComponent("rime_ice.schema.yaml"), userDir: setup.user)
        _ = try PinyinScheme.applySchemaList(.full, userDir: setup.user, sharedData: setup.pack)
    }

    static func session() throws -> RimeSession {
        let session = try #require(RimeService.shared.makeSession())
        try #require(session.selectSchema(PinyinScheme.full.schema))
        return session
    }

    static func candidates(_ keys: String, in session: RimeSession) -> [String] {
        session.clearComposition()
        for byte in keys.utf8 { _ = session.processKey(Int32(byte), mask: 0) }
        let shown = session.snapshot().candidates.map(\.text)
        session.clearComposition()
        return shown
    }

    static func today() -> [String] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return [formatter.string(from: Date().addingTimeInterval(-60)), formatter.string(from: Date().addingTimeInterval(60))]
    }

    static let scenarios: [String: @Sendable (URL) throws -> Void] = [
        // The user's own date_translator.lua in the user folder's lua/: rq gives its candidate, not the stand-in's nothing.
        "standin-users-own-script": { root in
            let setup = try setUp(root)
            // First among the candidates, as rime-ice's date_translator puts its own (quality 100).
            let script = "return function(input, seg, env)\n  if input ~= \"rq\" then return end\n"
                + "  local cand = Candidate(\"date\", seg.start, seg._end, \"USERS-OWN-DATE\", \"\")\n  cand.quality = 100\n  yield(cand)\nend\n"
            let own = setup.user.appendingPathComponent("lua/date_translator.lua")
            try FileManager.default.createDirectory(at: own.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(script.utf8).write(to: own)
            try prepare(setup)
            #expect(LuaStandIn.isStandIn(setup.pack.appendingPathComponent("lua/date_translator.lua")), "the pack's lua/ has the stand-in")
            try RimeService.shared.start(sharedDataDir: setup.pack, userDataDir: setup.user, logDir: nil, fullCheck: true)
            try #require(RimeService.shared.waitUntilReady(timeout: 180))
            let session = try session()
            let rq = candidates("rq", in: session)
            #expect(rq.contains("USERS-OWN-DATE"), "rq → \(rq)")
            let nihao = candidates("nihao", in: session)
            #expect(nihao.prefix(3).contains("你好"), "nihao → \(nihao)")
        },

        // Stand-ins first (no date for rq, pinyin types); then the pack gets rime-ice's scripts in the same folder, as the
        // automatic update brings them: the app's preparation takes the stand-ins out, and after the redeploy rq gives the date.
        "standin-then-the-packs-scripts": { root in
            let setup = try setUp(root)
            try prepare(setup)
            try RimeService.shared.start(sharedDataDir: setup.pack, userDataDir: setup.user, logDir: nil, fullCheck: true)
            try #require(RimeService.shared.waitUntilReady(timeout: 180))
            let before = try session()
            let dates = today()
            let rq = candidates("rq", in: before)
            #expect(!rq.contains { dates.contains($0) }, "the stand-in gives no date: \(rq)")
            #expect(candidates("nihao", in: before).prefix(3).contains("你好"))

            let lua = setup.pack.appendingPathComponent("lua", isDirectory: true)
            try FileManager.default.removeItem(at: lua)
            try FileManager.default.copyItem(at: iceLua, to: lua)
            try prepare(setup)
            #expect(LanguagePackStore.standIns(in: lua).isEmpty, "no stand-in beside rime-ice's scripts")
            RimeService.shared.redeploy()
            try #require(RimeService.shared.waitUntilReady(timeout: 180))
            #expect(RimeService.shared.deploymentStatus == .succeeded)
            let after = try session()
            let dated = candidates("rq", in: after)
            #expect(dated.contains { dates.contains($0) }, "rime-ice's date_translator, loaded at the redeploy: \(dated)")
        },

        // Pack 1.0.0 and the user's own rime_ice.custom.yaml adding rime-ice's optional cn_en_spacer, which no schema of
        // the pack's names: its stand-in in the pack's lua/ too, the patch deployed, nihao → 你好 (the test reads the logs).
        "standin-users-patch-adds-a-module": { root in
            let setup = try setUp(root)
            let patch = "patch:\n  engine/filters/@next: lua_filter@*cn_en_spacer\n"
            try Data(patch.utf8).write(to: setup.user.appendingPathComponent("rime_ice.custom.yaml"))
            try prepare(setup)
            #expect(LuaStandIn.isStandIn(setup.pack.appendingPathComponent("lua/cn_en_spacer.lua")), "the pack's lua/ has its stand-in")
            try RimeService.shared.start(sharedDataDir: setup.pack, userDataDir: setup.user,
                                         logDir: root.appendingPathComponent("logs", isDirectory: true), fullCheck: true)
            try #require(RimeService.shared.waitUntilReady(timeout: 180))
            #expect(RimeService.shared.deploymentStatus == .succeeded)
            let built = (try? String(contentsOf: setup.user.appendingPathComponent("build/rime_ice.schema.yaml"), encoding: .utf8)) ?? ""
            #expect(built.contains("lua_filter@*cn_en_spacer"), "the user's patch is deployed")
            let nihao = candidates("nihao", in: try session())
            #expect(nihao.prefix(3).contains("你好"), "nihao → \(nihao)")
        },
    ]
}
