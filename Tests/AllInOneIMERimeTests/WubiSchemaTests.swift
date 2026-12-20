import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime

struct WubiSchemaTests {
    let root = TestScratch.temporary("rime-wubi-\(UUID().uuidString)")
    static let data = RimeFixture.thirdParty.appendingPathComponent("rime-wubi")
    static var runs: Bool {
        RimeWorker.scenario == nil && (RimeWorker.dataAvailable && FileManager.default.fileExists(atPath: data.path)
            && FileManager.default.fileExists(atPath: TraditionalChineseRimeTests.openCC.path) || RimeWorker.required)
    }

    @Test(.enabled(if: runs, "needs the Wubi data (make deps)"))
    func theDataIsRimeWubis() throws {
        for name in PinyinScheme.wubiData + ["LICENSE", "AUTHORS"] {
            #expect(FileManager.default.fileExists(atPath: Self.data.appendingPathComponent(name).path), "\(name)")
        }
        let license = try String(contentsOf: Self.data.appendingPathComponent("LICENSE"), encoding: .utf8)
        #expect(license.contains("GNU LESSER GENERAL PUBLIC LICENSE"))
        let schema = try String(contentsOf: Self.data.appendingPathComponent("wubi86.schema.yaml"), encoding: .utf8)
        #expect(ChineseCharacters.switchIndex(ChineseCharacters.switchName, inSchema: schema) == nil)
        #expect(ShapeCode.filters(ofSchema: schema).isEmpty && !schema.contains("auto_select: true"))
        #expect(schema.contains("import_preset: symbols") && schema.contains("dictionary: pinyin_simp"))
    }

    @Test(.enabled(if: runs, "needs rime-ice, the Wubi data and OpenCC's data (make deps)"))
    func deployedAndTypedAsTheAppSetsItUp() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try RimeWorker.run("wubi-app", root: root)
    }

    static let scenarios: [String: @Sendable (URL) throws -> Void] = [
        "wubi-app": { root in
            let fm = FileManager.default
            let pack = try RemovedCandidatesFilterRimeTests.pack(root, code: "rime-lua",
                                                                 script: String(contentsOf: RemovedCandidatesFilterRimeTests.script, encoding: .utf8))
            for name in PinyinScheme.wubiData { try? fm.removeItem(at: pack.appendingPathComponent(name)) }
            let store = LanguagePackStore(directory: root.appendingPathComponent("LanguagePacks"))
            try store.linkData(.chinesePinyin, from: WubiSchemaTests.data, names: PinyinScheme.wubiData)
            for name in PinyinScheme.wubiData {
                #expect(try fm.destinationOfSymbolicLink(atPath: pack.appendingPathComponent(name).path)
                        == WubiSchemaTests.data.appendingPathComponent(name).path)
            }
            let user = root.appendingPathComponent("Rime")
            #expect(try FuzzyPinyin.apply(["f-h"], characters: .taiwan, scheme: .wubi,
                                          schema: pack.appendingPathComponent("rime_ice.schema.yaml"), userDir: user) == .written)
            #expect(try PinyinScheme.applySchemaList(.wubi, userDir: user) == .written)
            let logs = root.appendingPathComponent("logs")
            try fm.createDirectory(at: logs, withIntermediateDirectories: true)
            try RimeService.shared.start(sharedDataDir: pack, userDataDir: user, logDir: logs, fullCheck: true,
                                         openCCDir: TraditionalChineseRimeTests.openCC)
            try #require(RimeService.shared.waitUntilReady(timeout: 180))
            #expect(RimeService.shared.deploymentStatus == .succeeded)
            let session = try #require(RimeService.shared.makeSession())
            for name in try fm.contentsOfDirectory(atPath: logs.path) where name.contains(".INFO") {
                let text = try String(contentsOf: logs.appendingPathComponent(name), encoding: .utf8)
                let errors = text.split(separator: "\n").filter { $0.range(of: #"^E\d{8} "#, options: .regularExpression) != nil }
                #expect(errors.isEmpty, "\(errors.prefix(5))")
            }
            #expect(session.schema == "rime_ice", "a new session starts in full pinyin")
            #expect(session.selectSchema("wubi86") && session.schema == "wubi86")
            #expect(session.api.pointee.get_option(session.id, "traditionalization") != 0, "Taiwan's characters")
            func type(_ keys: String) -> EngineSnapshot {
                session.clearComposition()
                for byte in keys.utf8 { _ = session.processKey(Int32(byte), mask: 0) }
                return session.snapshot()
            }
            func words(_ keys: String) -> [String] { type(keys).candidates.prefix(5).map(\.text) }
            #expect(words("lgyi").first == "國" && words("wqvb").first == "你好")
            let lookup = type("zwo").candidates
            #expect(lookup.contains { $0.text == "我" && $0.comment.contains("trnt") }, "\(lookup.prefix(5))")
            _ = type("gggg")
            _ = session.processKey(0x3B, mask: 0)
            #expect(session.takeCommit() == "王；" && !session.snapshot().isComposing)
            _ = session.processKey(0x22, mask: RimeKey.shiftMask)
            #expect(session.takeCommit() == "「")
            for (key, mark) in [(Int32(0x2C), "，"), (0x3B, "；"), (0x5B, "【"), (0x5D, "】")] {
                let typed = PhraseBeforeMark.type("wqvb", on: session, schema: "wubi86", then: key)
                #expect(typed.rows.prefix(2) == ["你好", PhraseBeforeMark.phrase] && typed.highlighted == 1, "\(typed)")
                #expect(typed.committed == PhraseBeforeMark.phrase + mark && !typed.composing, "\(typed)")
            }
            func tapShift() -> String? {
                _ = session.processKey(RimeKey.shiftL, mask: 0)
                _ = session.processKey(RimeKey.shiftL, mask: RimeKey.releaseMask)
                return session.takeCommit()
            }
            _ = type("lgyi")
            #expect(tapShift() == "國" && session.snapshot().isAsciiMode && !session.snapshot().isComposing)
            session.setAsciiMode(false)
            session.learns = false
            _ = type("wqvb")
            #expect(session.processKey(RimeKey.space, mask: 0) && session.takeCommit() == "你好" && !session.snapshot().isComposing)
            _ = type("wqvb")
            #expect(session.selectCandidate(onPage: 1) && session.takeCommit() == "您好")
            _ = type("gggg")
            #expect(tapShift() == "王" && session.snapshot().isAsciiMode && !session.snapshot().isComposing)
            session.setAsciiMode(false)
            session.learns = true
            let composer = Composer(engine: session, actionKey: .enter)
            composer.pinyinScheme = .wubi
            session.clearComposition()
            for character in "gggg" { _ = composer.handleKeyDown(key(character)) }
            #expect(composer.engineState.isComposing)
            _ = composer.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: .shift, timestamp: 1)
            let tap = composer.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [], timestamp: 1.1)
            #expect(tap.contains(.commit("王")), "\(tap)")
            #expect(composer.engineState.isAsciiMode && !composer.engineState.isComposing)
            session.setAsciiMode(false)

            #expect(session.selectSchema("rime_ice"))
            #expect(words("nihao").contains("你好"))
            #expect(words("fong").contains("红") || words("fong").contains("紅"), "f ↔ h in full pinyin")
            #expect(try FuzzyPinyin.apply(["f-h"], characters: .taiwan, scheme: .full,
                                          schema: pack.appendingPathComponent("rime_ice.schema.yaml"), userDir: user) == .written)
            #expect(!fm.fileExists(atPath: user.appendingPathComponent("wubi86.custom.yaml").path))
            try store.linkData(.chinesePinyin, from: nil, names: PinyinScheme.wubiData)
            #expect(PinyinScheme.wubiData.allSatisfy { (try? fm.attributesOfItem(atPath: pack.appendingPathComponent($0).path)) == nil })
        },
    ]
}
