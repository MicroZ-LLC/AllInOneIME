import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime

struct ShapeCodeRimeTests {
    let root = TestScratch.temporary("rime-shape-code-\(UUID().uuidString)")
    static var runs: Bool {
        RimeWorker.scenario == nil && (RimeWorker.dataAvailable && FileManager.default.fileExists(atPath: tables.path)
            && FileManager.default.fileExists(atPath: TraditionalChineseRimeTests.openCC.path) || RimeWorker.required)
    }
    static let auxCode = RimeFixture.thirdParty.appendingPathComponent("rime-aux-code")
    static let tables = auxCode.appendingPathComponent(ShapeCode.folder)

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

    static func pack(_ root: URL, earlier: Bool = false) throws -> URL {
        let fm = FileManager.default
        let pack = try RemovedCandidatesFilterRimeTests.pack(root, code: "rime-lua",
                                                             script: String(contentsOf: RemovedCandidatesFilterRimeTests.script, encoding: .utf8))
        let folder = pack.appendingPathComponent(ShapeCode.folder)
        try? fm.removeItem(at: folder)
        if earlier {
            try fm.createSymbolicLink(at: folder, withDestinationURL: tables)
        } else {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try fm.copyItem(at: auxCode.appendingPathComponent(ShapeCode.cangjie.tablePath),
                            to: pack.appendingPathComponent(ShapeCode.cangjie.tablePath))
        }
        let store = LanguagePackStore(directory: root.appendingPathComponent("LanguagePacks"))
        try store.linkData(.chinesePinyin, from: auxCode, names: ShapeCode.appTables)
        #expect((try? fm.destinationOfSymbolicLink(atPath: folder.path)) == nil, "the pack's own folder, never a link")
        return pack
    }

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

    static func type(_ keys: String, in session: RimeSession) -> [String] {
        session.clearComposition()
        for byte in keys.utf8 { _ = session.processKey(Int32(byte), mask: 0) }
        return session.snapshot().candidates.map(\.text)
    }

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

    static let yu: [String: String] = ["rime_ice": "yu", "double_pinyin_mspy": "yu"]
    static let jinyu: [String: String] = ["rime_ice": "jinyu", "double_pinyin_mspy": "jnyu"]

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
                    let all = list(yu, in: session)
                    #expect(all.contains("鱼"), "\(code), \(schema): \(all.prefix(20))")
                    #expect(type(yu + "`", in: session) == type(yu, in: session), "\(code), \(schema): \"`\" alone leaves the list as it is")
                    let filtered = list(yu + "`" + letters, in: session)
                    #expect(filtered.first == "鱼", "\(code), \(schema): \(filtered.prefix(10))")
                    #expect(Set(filtered).isSubset(of: Set(all)) && filtered.count < all.count,
                            "\(code), \(schema): only yu's, the unmatched left out: \(filtered.prefix(10))")
                    #expect(type(yu + "`" + letters.prefix(1), in: session).contains("鱼"), "\(code), \(schema): one letter")
                    let words = type(try #require(jinyu[schema]) + "`" + letters, in: session)
                    #expect(words.contains("金鱼"), "\(code), \(schema): \(words)")
                    _ = type(yu + "`" + letters, in: session)
                    #expect(session.processKey(RimeKey.space, mask: 0))
                    #expect(session.takeCommit() == "鱼", "\(code), \(schema)")
                    #expect(!session.snapshot().isComposing, "\(code), \(schema): nothing left composed")
                    _ = type(yu + "`" + letters, in: session)
                    #expect(session.processKey(Int32(UInt8(ascii: "1")), mask: 0))
                    #expect(session.takeCommit() == "鱼", "\(code), \(schema): a digit")
                }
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
            #expect(try apply(nil, scheme: .microsoft, pack: pack, user: user, start: true) == .written)
            for schema in ["rime_ice", "double_pinyin_mspy"] {
                let patch = try String(contentsOf: user.appendingPathComponent("\(schema).custom.yaml"), encoding: .utf8)
                #expect(!patch.contains("aux_code"), "\(schema): \(patch)")
            }
            var session = try #require(RimeService.shared.makeSession())
            #expect(session.selectSchema("rime_ice"))
            let before = ["yu", "yu`", "yu`da", "yu`nm", "nihao"].map { type($0, in: session) }
            #expect(try apply(.moqi, scheme: .microsoft, pack: pack, user: user, start: false) == .written)
            session = try #require(RimeService.shared.makeSession())
            #expect(session.selectSchema("rime_ice"))
            #expect(type("yu`da", in: session).first == "鱼")
            #expect(try apply(nil, scheme: .microsoft, pack: pack, user: user, start: false) == .written)
            session = try #require(RimeService.shared.makeSession())
            #expect(session.selectSchema("rime_ice"))
            #expect(["yu", "yu`", "yu`da", "yu`nm", "nihao"].map { type($0, in: session) } == before)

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
            #expect(try apply(.moqi, scheme: .full, pack: pack, user: user, start: true) == .written)
            var session = try #require(RimeService.shared.makeSession())
            #expect(type("yu`da", in: session).first == "鱼")
            #expect(try apply(.cangjie, scheme: .full, pack: pack, user: user, start: false) == .written)
            let patch = try String(contentsOf: user.appendingPathComponent("rime_ice.custom.yaml"), encoding: .utf8)
            #expect(!patch.contains("aux_code"), "\(patch)")
            session = try #require(RimeService.shared.makeSession())
            #expect(session.selectSchema("rime_ice"))
            #expect(type("nihao", in: session).contains("你好"))
        },
    ]
}
