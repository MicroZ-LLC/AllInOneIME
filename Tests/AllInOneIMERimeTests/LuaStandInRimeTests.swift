import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime

/// The app's stand-ins for the Lua modules a Chinese pack from before 1.1.0 has no script for (`LuaStandIn`), with
/// librime: a script of the user's own of a module's name (the Rime user folder's `lua/`, which librime-lua reads first)
/// still wins over the stand-in; and once the pack has rime-ice's scripts (the automatic update), the next deployment in
/// the same process loads them, the stand-ins being kept out of Lua's module cache. Each in a process of its own
/// (`RimeWorker`): librime starts once per process.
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

    /// What the app does before librime starts (`RimeStartup.start`): its Lua linked, the stand-ins placed, the patch.
    static func prepare(_ setup: Setup) throws {
        try setup.store.linkCode(.chinesePinyin, from: setup.appLua)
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
    ]
}
