import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime

/// Quick (速成, `PinyinScheme.quick`) on rime-quick's schema and the real librime, set up as the app sets it up: the data
/// the Chinese pack has since its 1.1.0 (`make deps`' rime-quick, which `make pack` puts in it), at the pack's top as its
/// own files (the app carries none: its Cangjie table's header says GPL), the patch the settings write for its schema,
/// the schema list; then typed, in a process of its own (`RimeWorker`). Beyond the acceptance files
/// (Acceptance/QuickRimeTests.swift, QuickCaretRimeAcceptanceTests.swift): the data and its licenses, the line in Latin
/// letters, the lookup's codes beside its characters, Taiwan's characters and quotation marks, learning off, the pack's
/// own files kept where an earlier build had linked the app's.
struct QuickSchemaTests {
    let root = TestScratch.temporary("rime-quick-\(UUID().uuidString)")
    /// Where `make deps` puts the Quick data the Chinese pack has (with the Cangjie shape codes' table: `make pack`).
    static let data = RimeFixture.thirdParty.appendingPathComponent("rime-quick")
    static var runs: Bool {
        RimeWorker.scenario == nil && (RimeWorker.dataAvailable && FileManager.default.fileExists(atPath: data.path)
            && FileManager.default.fileExists(atPath: TraditionalChineseRimeTests.openCC.path) || RimeWorker.required)
    }

    /// The data the pack has is what `make deps` fetched, each repository's license beside it, and the Cangjie shape codes'
    /// table (beside rime-ice's too, where `make pack` takes it); the schema is as the patch expects it: its own switch of
    /// characters third, what it takes from a repository the app hasn't.
    @Test(.enabled(if: runs, "needs the Quick data (make deps)"))
    func theDataIsRimeQuicks() throws {
        for name in PinyinScheme.quickData + ["rime-quick/LICENSE", "rime-quick/AUTHORS", "rime-cangjie/LICENSE", "rime-cangjie/AUTHORS",
                                              ShapeCode.cangjie.tablePath] {
            #expect(FileManager.default.fileExists(atPath: Self.data.appendingPathComponent(name).path), "\(name)")
            #expect(FileManager.default.fileExists(atPath: RimeFixture.sharedData.appendingPathComponent(name).path), "\(name) beside rime-ice's")
        }
        for repository in ["rime-quick", "rime-cangjie"] {
            let license = try String(contentsOf: Self.data.appendingPathComponent("\(repository)/LICENSE"), encoding: .utf8)
            #expect(license.contains("GNU LESSER GENERAL PUBLIC LICENSE"), "\(repository)")
        }
        let schema = try String(contentsOf: Self.data.appendingPathComponent("quick5.schema.yaml"), encoding: .utf8)
        #expect(ChineseCharacters.switchIndex(ChineseCharacters.simplificationName, inSchema: schema) == 2)
        #expect(ChineseCharacters.switchIndex(ChineseCharacters.switchName, inSchema: schema) == nil)
        #expect(schema.contains("dictionary: luna_pinyin") && schema.contains("- reverse_lookup") && schema.contains("preedit_format:"))
        #expect(ShapeCode.filters(ofSchema: schema) == ["simplifier", "uniquifier"] && !schema.contains("auto_select: true"))
        // The header THIRD_PARTY_NOTICES.md speaks of.
        let table = try String(contentsOf: Self.data.appendingPathComponent("cangjie5.base.dict.yaml"), encoding: .utf8)
        #expect(table.prefix(400).contains("# License: GPL"))
    }

    @Test(.enabled(if: runs, "needs rime-ice, the Quick data and OpenCC's data (make deps)"))
    func deployedAndTypedAsTheAppSetsItUp() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try RimeWorker.run("quick-app", root: root)
    }

    /// The pack as 1.1.0 has it (rime-ice's data, Quick's files its own beside it), what `RimeStartup` does with it (the
    /// app links none of Quick's, and never takes the pack's away), and librime started on it as the app starts it with
    /// Quick picked, Taiwan's characters.
    static func start(_ root: URL) throws -> (pack: URL, user: URL, store: LanguagePackStore) {
        let fm = FileManager.default
        let pack = try RemovedCandidatesFilterRimeTests.pack(root, code: "rime-lua",
                                                             script: String(contentsOf: RemovedCandidatesFilterRimeTests.script, encoding: .utf8))
        // The fixture links rime-ice's data in; the pack's own are files, as an archive unpacks them.
        for name in PinyinScheme.quickData {
            try? fm.removeItem(at: pack.appendingPathComponent(name))
            try fm.copyItem(at: QuickSchemaTests.data.appendingPathComponent(name), to: pack.appendingPathComponent(name))
        }
        let store = LanguagePackStore(directory: root.appendingPathComponent("LanguagePacks"))
        try store.linkData(.chinesePinyin, from: nil, names: PinyinScheme.quickData)
        for name in PinyinScheme.quickData {
            let type = try fm.attributesOfItem(atPath: pack.appendingPathComponent(name).path)[.type] as? FileAttributeType
            #expect(type == .typeRegular, "\(name): the pack's own stays")
        }
        let user = root.appendingPathComponent("Rime")
        #expect(try FuzzyPinyin.apply(["f-h"], characters: .taiwan, scheme: .quick,
                                      schema: pack.appendingPathComponent("rime_ice.schema.yaml"), userDir: user) == .written)
        #expect(try PinyinScheme.applySchemaList(.quick, userDir: user, sharedData: pack) == .written)
        let logs = root.appendingPathComponent("logs")
        try fm.createDirectory(at: logs, withIntermediateDirectories: true)
        try RimeService.shared.start(sharedDataDir: pack, userDataDir: user, logDir: logs, fullCheck: true,
                                     openCCDir: TraditionalChineseRimeTests.openCC)
        try #require(RimeService.shared.waitUntilReady(timeout: 180))
        #expect(RimeService.shared.deploymentStatus == .succeeded)
        // Deployed without an error logged (what the Doctor would report).
        for name in try fm.contentsOfDirectory(atPath: logs.path) where name.contains(".INFO") {
            let text = try String(contentsOf: logs.appendingPathComponent(name), encoding: .utf8)
            let errors = text.split(separator: "\n").filter { $0.range(of: #"^E\d{8} "#, options: .regularExpression) != nil }
            #expect(errors.isEmpty, "\(errors.prefix(5))")
        }
        return (pack, user, store)
    }

    static let scenarios: [String: @Sendable (URL) throws -> Void] = [
        "quick-app": { root in
            let fm = FileManager.default
            let (pack, user, store) = try start(root)
            let session = try #require(RimeService.shared.makeSession())
            #expect(session.schema == "rime_ice", "a new session starts in full pinyin")
            #expect(session.selectSchema("quick5") && session.schema == "quick5")
            #expect(session.api.pointee.get_option(session.id, "simplification") != 0, "its switch on, converting into Taiwan's")
            func type(_ keys: String) -> EngineSnapshot {
                session.clearComposition()
                for byte in keys.utf8 { _ = session.processKey(Int32(byte), mask: 0) }
                return session.snapshot()
            }
            func words(_ keys: String) -> [String] { type(keys).candidates.prefix(5).map(\.text) }
            // The line is the letters typed (its parts apart), never Cangjie's radicals.
            #expect(type("of").preedit == "of" && type("ofhi").preedit.filter { $0 != " " } == "ofhi")
            // Taiwan's characters (僞 made 偽); `a` its two characters alone (no pinyin mixed in).
            #expect(words("of").first == "你" && words("of").contains("偽") && !words("of").contains("僞"))
            #expect(type("a").candidates.map(\.text) == ["日", "曰"])
            // "`" then pinyin: looked up in rime-ice's dictionary, its codes beside it in Cangjie's radicals.
            let lookup = type("`ni").candidates
            #expect(lookup.contains { $0.text == "你" && $0.comment.contains("人火") }, "\(lookup.prefix(5))")
            // Punctuation as pinyin's: ";" after a code puts the first candidate in, then the mark; Taiwan's quotation marks.
            _ = type("a")
            _ = session.processKey(0x3B, mask: 0)
            #expect(session.takeCommit() == "日；" && !session.snapshot().isComposing)
            _ = session.processKey(0x22, mask: RimeKey.shiftMask)
            #expect(session.takeCommit() == "「")
            // Nothing learned: Space and a digit put in the same, without librime's commit.
            session.learns = false
            _ = type("of")
            #expect(session.processKey(RimeKey.space, mask: 0) && session.takeCommit() == "你" && !session.snapshot().isComposing)
            _ = type("hi")
            #expect(session.selectCandidate(onPage: 1) && session.takeCommit() == "我")
            session.learns = true

            // Full pinyin again on the same session, its fuzzy pinyin kept; Quick's patch goes with another way.
            #expect(session.selectSchema("rime_ice"))
            #expect(words("nihao").contains("你好") || words("nihao").contains("妳好"))
            #expect(try FuzzyPinyin.apply(["f-h"], characters: .taiwan, scheme: .full,
                                          schema: pack.appendingPathComponent("rime_ice.schema.yaml"), userDir: user) == .written)
            #expect(!fm.fileExists(atPath: user.appendingPathComponent("quick5.custom.yaml").path))
            // A link an earlier build made to the app's copy goes; the pack's own files stay.
            try fm.removeItem(at: pack.appendingPathComponent(PinyinScheme.quickData[0]))
            try fm.createSymbolicLink(at: pack.appendingPathComponent(PinyinScheme.quickData[0]),
                                      withDestinationURL: root.appendingPathComponent("Old.app/Contents/SharedSupport/rime-quick/quick5.schema.yaml"))
            try store.linkData(.chinesePinyin, from: nil, names: PinyinScheme.quickData)
            #expect((try? fm.attributesOfItem(atPath: pack.appendingPathComponent(PinyinScheme.quickData[0]).path)) == nil)
            #expect(PinyinScheme.quickData.dropFirst().allSatisfy { fm.fileExists(atPath: pack.appendingPathComponent($0).path) })
        },
    ]
}
