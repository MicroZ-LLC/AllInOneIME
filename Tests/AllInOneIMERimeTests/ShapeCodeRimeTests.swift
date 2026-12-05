import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime

/// Shape codes (`ShapeCode`) on the real librime and rime-ice, set up as the app sets them up: rime-lua-aux-code's filter
/// with the app's other scripts (the pack's `lua/`, `LanguagePackStore.linkCode`), the app's tables linked into the pack's
/// `aux_code` beside its own Cangjie table (`LanguagePackStore.linkData`, `ShapeCode.appTables`; pack 1.1.0), the patch
/// the settings write (`FuzzyPinyin.apply` with the shape codes) and a full check; with pack 1.0.0 (no Cangjie table, the
/// folder an earlier app linked whole), the app's three tables and no Cangjie filter. Each table puts a character it knows first, in full pinyin and in Microsoft Shuangpin; a pick commits the
/// character alone; Backspace takes back the letters, then "`"; off is as before (rime-ice's own filter on "`"); Zhuyin
/// isn't touched. In a process of its own each (`RimeWorker`).
struct ShapeCodeRimeTests {
    let root = TestScratch.temporary("rime-shape-code-\(UUID().uuidString)")
    static var runs: Bool {
        RimeWorker.scenario == nil && (RimeWorker.dataAvailable && FileManager.default.fileExists(atPath: tables.path)
            && FileManager.default.fileExists(atPath: TraditionalChineseRimeTests.openCC.path) || RimeWorker.required)
    }
    /// Where `make deps` puts the filter and the tables (the app takes three; Cangjie's is the pack's: `make pack`).
    static let auxCode = RimeFixture.thirdParty.appendingPathComponent("rime-aux-code")
    static let tables = auxCode.appendingPathComponent(ShapeCode.folder)

    /// 鱼 (yu) in each table, by the first two letters of its code: what puts it first among yu's candidates.
    static let fish: [ShapeCode: String] = [.moqi: "da", .flypy: "da", .wubi86: "qg", .cangjie: "nm"]

    @Test(.enabled(if: runs, "needs rime-ice, OpenCC's data and the shape codes' tables (make deps)"))
    func eachTablePutsItsCharacterFirstInFullPinyinAndShuangpin() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try RimeWorker.run("shape-code-tables", root: root)
    }

    @Test(.enabled(if: runs, "needs rime-ice, OpenCC's data and the shape codes' tables (make deps)"))
    func offIsAsBeforeAndZhuyinIsUntouched() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try RimeWorker.run("shape-code-off-zhuyin", root: root)
    }

    @Test(.enabled(if: runs, "needs rime-ice, OpenCC's data and the shape codes' tables (make deps)"))
    func anEarlierPackHasTheAppsTablesAndNoCangjie() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try RimeWorker.run("shape-code-pack-1.0.0", root: root)
    }

    /// The patch for each schema: the filter in the place of rime-ice's on "`" (its own index in each), the table, the
    /// trigger; nothing without the script or the table; Zhuyin's never.
    @Test(.enabled(if: RimeWorker.dataAvailable || RimeWorker.required, "needs rime-ice (make deps)"))
    func thePatchReplacesRimeIcesFilterInEachSchema() throws {
        let shared = RimeFixture.sharedData
        for scheme in [PinyinScheme.full] + PinyinScheme.shuangpin {
            let text = try String(contentsOf: shared.appendingPathComponent("\(scheme.schema).schema.yaml"), encoding: .utf8)
            let filters = ShapeCode.filters(ofSchema: text)
            let index = try #require(filters.firstIndex(of: "lua_filter@*search@radical_pinyin"), "\(scheme): \(filters)")
            #expect(filters.last == "uniquifier", "\(scheme): \(filters)")
            let pack = try Self.pack(root.appendingPathComponent(scheme.rawValue))
            let patch = try #require(ShapeCode.moqi.patch(schema: text, sharedData: pack, characters: .simplified), "\(scheme)")
            #expect(patch.contains("  engine/filters/@\(index): lua_filter@*aux_code\n"), "\(scheme): \(patch)")
            #expect(patch.contains("  aux_code/dictionary: moqi_aux_code\n  aux_code/learn_trigger: \"`\"\n"), "\(scheme): \(patch)")
            #expect(ShapeCode.moqi.patch(schema: text, sharedData: shared, characters: .simplified) == nil,
                    "\(scheme): rime-ice's data alone has no filter")
        }
        try? FileManager.default.removeItem(at: root)
    }

    // MARK: Set up as the app

    /// The Chinese pack in `root` as the app has it: rime-ice's data, its `lua/` the app's scripts (rime-ice's, the filter
    /// of the candidates removed, aux_code.lua), the app's tables linked in (`LanguagePackStore.linkData`) beside the
    /// pack's own Cangjie table in its own `aux_code` (1.1.0). `earlier`: pack 1.0.0, without it, its `aux_code` the link
    /// to the whole folder 0.7.6 made.
    static func pack(_ root: URL, earlier: Bool = false) throws -> URL {
        let fm = FileManager.default
        let pack = try RemovedCandidatesFilterRimeTests.pack(root, code: "rime-lua",
                                                             script: String(contentsOf: RemovedCandidatesFilterRimeTests.script, encoding: .utf8))
        try fm.copyItem(at: auxCode.appendingPathComponent("lua/aux_code.lua"), to: root.appendingPathComponent("rime-lua/aux_code.lua"))
        // The fixture links rime-ice's data in; the pack's own aux_code is a folder, as an archive unpacks it.
        let folder = pack.appendingPathComponent(ShapeCode.folder)
        try? fm.removeItem(at: folder)
        if earlier {
            try fm.createSymbolicLink(at: folder, withDestinationURL: tables)
        } else {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            // The pack's own table: rime-lua-aux-code's, as `make deps` puts it in the pack's data (rime-quick/aux_code).
            try fm.copyItem(at: auxCode.appendingPathComponent(ShapeCode.cangjie.tablePath),
                            to: pack.appendingPathComponent(ShapeCode.cangjie.tablePath))
        }
        let store = LanguagePackStore(directory: root.appendingPathComponent("LanguagePacks"))
        try store.linkData(.chinesePinyin, from: auxCode, names: ShapeCode.appTables)
        #expect((try? fm.destinationOfSymbolicLink(atPath: folder.path)) == nil, "the pack's own folder, never a link")
        return pack
    }

    /// The patch for `scheme` and `code` written, the schema list, and librime started (`start`) or deployed again.
    static func apply(_ code: ShapeCode?, scheme: PinyinScheme, pack: URL, user: URL, start: Bool) throws -> FuzzyPinyin.Outcome {
        let outcome = try FuzzyPinyin.apply([], characters: .simplified, scheme: scheme, shapeCode: code,
                                            schema: pack.appendingPathComponent("rime_ice.schema.yaml"), userDir: user)
        let listed = try PinyinScheme.applySchemaList(scheme, userDir: user)
        if start {
            try RimeService.shared.start(sharedDataDir: pack, userDataDir: user, logDir: nil, fullCheck: true,
                                         openCCDir: TraditionalChineseRimeTests.openCC)
        } else if outcome != .unchanged || listed == .written {
            RimeService.shared.redeploy()
        }
        try #require(RimeService.shared.waitUntilReady(timeout: 180))
        #expect(RimeService.shared.deploymentStatus == .succeeded)
        return outcome
    }

    /// The candidates on the first page after `keys`, typed afresh in `schema`.
    static func type(_ keys: String, in session: RimeSession) -> [String] {
        session.clearComposition()
        for byte in keys.utf8 { _ = session.processKey(Int32(byte), mask: 0) }
        return session.snapshot().candidates.map(\.text)
    }

    /// Every candidate after `keys`, typed afresh, page after page.
    static func list(_ keys: String, in session: RimeSession) -> [String] {
        var texts = type(keys, in: session)
        for _ in 0..<40 {
            let snapshot = session.snapshot()
            if snapshot.isLastPage || snapshot.candidates.isEmpty { break }
            _ = session.processKey(RimeKey.pageDown, mask: 0)
            texts += session.snapshot().candidates.map(\.text)
        }
        session.clearComposition()
        return texts
    }

    /// yu's keys in each schema tested (Microsoft Shuangpin's: y u, its spelling unchanged), and jinyu's (金鱼).
    static let yu: [String: String] = ["rime_ice": "yu", "double_pinyin_mspy": "yu"]
    static let jinyu: [String: String] = ["rime_ice": "jinyu", "double_pinyin_mspy": "jnyu"]

    // MARK: Scenarios

    static let scenarios: [String: @Sendable (URL) throws -> Void] = [
        "shape-code-tables": { root in
            let pack = try pack(root), user = root.appendingPathComponent("Rime")
            var started = false
            for code in ShapeCode.allCases {
                let letters = try #require(fish[code], "\(code): no character to try")
                #expect(try apply(code, scheme: .microsoft, pack: pack, user: user, start: !started) == .written, "\(code)")
                started = true
                let session = try #require(RimeService.shared.makeSession())
                for schema in ["rime_ice", "double_pinyin_mspy"] {
                    #expect(session.selectSchema(schema), "\(schema)")
                    let yu = try #require(Self.yu[schema])
                    // Every page: 鱼 isn't on yu's first until it has been picked once (librime learns it).
                    let all = list(yu, in: session)
                    #expect(all.contains("鱼"), "\(code), \(schema): \(all.prefix(20))")
                    #expect(type(yu + "`", in: session) == type(yu, in: session), "\(code), \(schema): \"`\" alone leaves the list as it is")
                    let filtered = list(yu + "`" + letters, in: session)
                    #expect(filtered.first == "鱼", "\(code), \(schema): \(filtered.prefix(10))")
                    #expect(Set(filtered).isSubset(of: Set(all)) && filtered.count < all.count,
                            "\(code), \(schema): only yu's, the unmatched left out: \(filtered.prefix(10))")
                    #expect(type(yu + "`" + letters.prefix(1), in: session).contains("鱼"), "\(code), \(schema): one letter")
                    // A word with the character: listed (金鱼, its second character).
                    let words = type(try #require(jinyu[schema]) + "`" + letters, in: session)
                    #expect(words.contains("金鱼"), "\(code), \(schema): \(words)")
                    // Space picks it: the character alone goes in, none of the letters.
                    _ = type(yu + "`" + letters, in: session)
                    #expect(session.processKey(RimeKey.space, mask: 0))
                    #expect(session.takeCommit() == "鱼", "\(code), \(schema)")
                    #expect(!session.snapshot().isComposing, "\(code), \(schema): nothing left composed")
                    // A digit picks too.
                    _ = type(yu + "`" + letters, in: session)
                    #expect(session.processKey(Int32(UInt8(ascii: "1")), mask: 0))
                    #expect(session.takeCommit() == "鱼", "\(code), \(schema): a digit")
                }
                // Backspace: the letters, then "`", then the pinyin.
                #expect(session.selectSchema("rime_ice"))
                _ = type("yu`" + letters, in: session)
                for left in ["yu`" + letters.prefix(1), "yu`", "yu", "y"] {
                    _ = session.processKey(RimeKey.backSpace, mask: 0)
                    #expect(session.rawInput == left, "\(code): \(session.rawInput) for \(left)")
                }
                session.clearComposition()
            }
        },
        "shape-code-off-zhuyin": { root in
            let pack = try pack(root), user = root.appendingPathComponent("Rime")
            // Off: rime-ice's own patch and its filter on "`" (the radicals' pinyin: yu`yu, 鱼 by its parts).
            #expect(try apply(nil, scheme: .microsoft, pack: pack, user: user, start: true) == .written)
            for schema in ["rime_ice", "double_pinyin_mspy"] {
                let patch = try String(contentsOf: user.appendingPathComponent("\(schema).custom.yaml"), encoding: .utf8)
                #expect(!patch.contains("aux_code"), "\(schema): \(patch)")
            }
            var session = try #require(RimeService.shared.makeSession())
            #expect(session.selectSchema("rime_ice"))
            let before = ["yu", "yu`", "yu`da", "yu`nm", "nihao"].map { type($0, in: session) }
            // On, then off again: the same candidates as before.
            #expect(try apply(.moqi, scheme: .microsoft, pack: pack, user: user, start: false) == .written)
            session = try #require(RimeService.shared.makeSession())
            #expect(session.selectSchema("rime_ice"))
            #expect(type("yu`da", in: session).first == "鱼")
            #expect(try apply(nil, scheme: .microsoft, pack: pack, user: user, start: false) == .written)
            session = try #require(RimeService.shared.makeSession())
            #expect(session.selectSchema("rime_ice"))
            #expect(["yu", "yu`", "yu`da", "yu`nm", "nihao"].map { type($0, in: session) } == before)

            // Zhuyin with shape codes on: its patch has none of them, and it types as it did.
            #expect(try apply(.moqi, scheme: .zhuyin, pack: pack, user: user, start: false) == .written)
            let zhuyin = try String(contentsOf: user.appendingPathComponent("bopomofo.custom.yaml"), encoding: .utf8)
            #expect(!zhuyin.contains("aux_code") && !zhuyin.contains("engine/filters/@"), "\(zhuyin)")
            #expect(try String(contentsOf: user.appendingPathComponent("rime_ice.custom.yaml"), encoding: .utf8).contains("aux_code"))
            session = try #require(RimeService.shared.makeSession())
            #expect(session.selectSchema("bopomofo"))
            #expect(type("su3", in: session).contains("你"), "Zhuyin: ㄋㄧˇ")
        },
        "shape-code-pack-1.0.0": { root in
            let pack = try pack(root, earlier: true), user = root.appendingPathComponent("Rime")
            #expect(!FileManager.default.fileExists(atPath: pack.appendingPathComponent(ShapeCode.cangjie.tablePath).path))
            let fm = FileManager.default
            #expect(try fm.contentsOfDirectory(atPath: tables.path).allSatisfy {
                (try? fm.destinationOfSymbolicLink(atPath: tables.appendingPathComponent($0).path)) == nil
            }, "nothing linked into the folder the link went to")
            // The app's tables work as with the new pack.
            #expect(try apply(.moqi, scheme: .full, pack: pack, user: user, start: true) == .written)
            var session = try #require(RimeService.shared.makeSession())
            #expect(type("yu`da", in: session).first == "鱼")
            // Cangjie: no filter without its table, "`" rime-ice's as with shape codes off; nothing failed to deploy.
            #expect(try apply(.cangjie, scheme: .full, pack: pack, user: user, start: false) == .written)
            let patch = try String(contentsOf: user.appendingPathComponent("rime_ice.custom.yaml"), encoding: .utf8)
            #expect(!patch.contains("aux_code"), "\(patch)")
            session = try #require(RimeService.shared.makeSession())
            #expect(session.selectSchema("rime_ice"))
            #expect(type("nihao", in: session).contains("你好"))
        },
    ]
}
