import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime

struct ZhuyinSchemaTests {
    let root = TestScratch.temporary("rime-zhuyin-\(UUID().uuidString)")
    static let data = RimeFixture.thirdParty.appendingPathComponent("rime-zhuyin")
    static var runs: Bool {
        RimeWorker.scenario == nil && (RimeWorker.dataAvailable && FileManager.default.fileExists(atPath: data.path)
            && FileManager.default.fileExists(atPath: TraditionalChineseRimeTests.openCC.path) || RimeWorker.required)
    }

    @Test(.enabled(if: runs, "needs the Zhuyin data (make deps)"))
    func theDataIsRimeBopomofos() throws {
        for name in PinyinScheme.zhuyinData {
            #expect(FileManager.default.fileExists(atPath: Self.data.appendingPathComponent(name).path), "\(name)")
        }
        for repository in ["rime-bopomofo", "rime-terra-pinyin", "rime-stroke", "rime-essay"] {
            let license = try String(contentsOf: Self.data.appendingPathComponent("\(repository)/LICENSE"), encoding: .utf8)
            #expect(license.contains("GNU LESSER GENERAL PUBLIC LICENSE"), "\(repository)")
        }
        let schema = try String(contentsOf: Self.data.appendingPathComponent("bopomofo.schema.yaml"), encoding: .utf8)
        #expect(ChineseCharacters.optionSwitch(with: "zh_hant_tw", inSchema: schema)?.index == 2)
        #expect(ChineseCharacters.allCases.allSatisfy { $0.patch(schema: schema) != nil })
        let translators = ["punct_translator", "table_translator@custom_phrase", "reverse_lookup_translator", "script_translator"]
        #expect(schema.contains("  translators:\n" + translators.map { "    - \($0)\n" }.joined()))
        #expect(schema.contains("dictionary: terra_pinyin") && schema.contains("- stroke"))
    }

    @Test(.enabled(if: runs, "needs rime-ice, the Zhuyin data and OpenCC's data (make deps)"))
    func deployedAndTypedAsTheAppSetsItUp() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try RimeWorker.run("zhuyin-app", root: root)
    }

    static let scenarios: [String: @Sendable (URL) throws -> Void] = [
        "zhuyin-app": { root in
            let fm = FileManager.default
            let pack = try RemovedCandidatesFilterRimeTests.pack(root, code: "rime-lua",
                                                                 script: String(contentsOf: RemovedCandidatesFilterRimeTests.script, encoding: .utf8))
            for name in PinyinScheme.zhuyinData { try? fm.removeItem(at: pack.appendingPathComponent(name)) }
            let store = LanguagePackStore(directory: root.appendingPathComponent("LanguagePacks"))
            try store.linkData(.chinesePinyin, from: ZhuyinSchemaTests.data, names: PinyinScheme.zhuyinData)
            for name in PinyinScheme.zhuyinData {
                #expect(try fm.destinationOfSymbolicLink(atPath: pack.appendingPathComponent(name).path)
                        == ZhuyinSchemaTests.data.appendingPathComponent(name).path)
            }
            try store.linkData(.chinesePinyin, from: ZhuyinSchemaTests.data, names: PinyinScheme.zhuyinData)
            let user = root.appendingPathComponent("Rime")
            let outcome = try FuzzyPinyin.apply(["f-h"], characters: .taiwan, scheme: .zhuyin,
                                                schema: pack.appendingPathComponent("rime_ice.schema.yaml"), userDir: user)
            #expect(outcome == .written)
            #expect(try PinyinScheme.applySchemaList(.zhuyin, userDir: user) == .written)
            let patch = try String(contentsOf: user.appendingPathComponent("bopomofo.custom.yaml"), encoding: .utf8)
            #expect(patch.contains("lua_filter@*allinoneime_removed") && patch.contains("zh_hant_tw/opencc_config: t2tw.json"))
            #expect(!patch.contains("derive/"), "no fuzzy pinyin in Zhuyin")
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
            #expect(session.selectSchema("bopomofo") && session.schema == "bopomofo")
            #expect(session.api.pointee.get_option(session.id, "zh_hant_tw") != 0, "Taiwan's characters")
            func type(_ keys: String) -> EngineSnapshot {
                session.clearComposition()
                for byte in keys.utf8 { _ = session.processKey(Int32(byte), mask: 0) }
                return session.snapshot()
            }
            func words(_ keys: String) -> [String] { type(keys).candidates.prefix(5).map(\.text) }
            #expect(words("su3cl3").contains("你好"))
            #expect(words("ji3").contains("我"))
            #expect(words("18 ").contains("八"))
            let wei = words("jo4")
            #expect(wei.contains("為") && !wei.contains("爲"), "\(wei)")
            let tone = type("su3")
            #expect(session.rawInput == "su3" && tone.preedit.contains("ㄋㄧˇ"), "\(tone.preedit)")
            _ = session.processKey(0x31, mask: 0)
            #expect(session.rawInput == "su31")
            #expect(!words("u").contains("有") || words("u").first != "有")
            #expect(!words("ig").contains("一个"))
            _ = type("su3cl3")
            #expect(session.processKey(RimeKey.space, mask: 0))
            #expect(session.snapshot().preedit == "你好" && session.takeCommit() == nil)
            _ = session.processKey(RimeKey.space, mask: 0)
            #expect(session.snapshot().preedit.contains("ㄋㄧˇ"))
            _ = type("su3")
            _ = session.processKey(0x21, mask: RimeKey.shiftMask)
            #expect(session.snapshot().isComposing && session.takeCommit() == nil)
            let marked = PhraseBeforeMark.type("ji", on: session, schema: "bopomofo", then: 0x3C, mask: RimeKey.shiftMask)
            #expect(marked.rows.dropFirst().first == PhraseBeforeMark.phrase && marked.highlighted == 1, "\(marked)")
            #expect(marked.committed == PhraseBeforeMark.phrase + "，" && !marked.composing, "\(marked)")
            let zhuyinKey = PhraseBeforeMark.type("ji", on: session, schema: "bopomofo", then: 0x2C)
            #expect(zhuyinKey.committed == nil && zhuyinKey.composing, "\(zhuyinKey)")
            let first = try #require(type("su3cl3").candidates.first?.text)
            #expect(session.processKey(RimeKey.returnKey, mask: 0))
            #expect(session.takeCommit() == first)
            #expect(patch.contains("Shift_L: commit_text, Shift_R: commit_text"))
            func tapShift() -> String? {
                _ = session.processKey(RimeKey.shiftL, mask: 0)
                _ = session.processKey(RimeKey.shiftL, mask: RimeKey.releaseMask)
                return session.takeCommit()
            }
            _ = type("su3cl3")
            #expect(tapShift() == "你好")
            #expect(session.snapshot().isAsciiMode && !session.snapshot().isComposing && session.rawInput.isEmpty)
            session.setAsciiMode(false)
            #expect(type("ji3ap7").candidates.first?.text == "我們")
            _ = session.processKey(RimeKey.space, mask: 0)
            #expect(tapShift() == "我們" && session.snapshot().isAsciiMode)
            session.setAsciiMode(false)
            _ = type("su3")
            _ = session.processKey(RimeKey.shiftL, mask: 0)
            _ = session.processKey(0x21, mask: RimeKey.shiftMask)
            _ = session.processKey(0x21, mask: RimeKey.shiftMask | RimeKey.releaseMask)
            _ = session.processKey(RimeKey.shiftL, mask: RimeKey.releaseMask)
            #expect(session.takeCommit() == nil && session.snapshot().isComposing && !session.snapshot().isAsciiMode)
            session.setRemovedCandidates(["你好"])
            #expect(!words("su3cl3").contains("你好"))
            session.setRemovedCandidates([])
            session.learns = false
            let unlearned = try #require(type("su3cl3").candidates.first?.text)
            #expect(session.processKey(RimeKey.space, mask: 0))
            #expect(session.snapshot().preedit == unlearned && session.takeCommit() == nil)
            #expect(session.processKey(RimeKey.returnKey, mask: 0))
            #expect(session.takeCommit() == unlearned && !session.snapshot().isComposing)
            _ = type("su3")
            #expect(session.selectCandidate(onPage: 0) && session.takeCommit() == nil && session.snapshot().isComposing)
            _ = type("su3cl3")
            #expect(tapShift() == "你好" && session.snapshot().isAsciiMode && !session.snapshot().isComposing)
            session.setAsciiMode(false)
            _ = type("ji3ap7")
            _ = session.processKey(RimeKey.space, mask: 0)
            #expect(tapShift() == "我們")
            session.setAsciiMode(false)
            session.learns = true
            let composer = Composer(engine: session, actionKey: .enter)
            composer.pinyinScheme = .zhuyin
            session.clearComposition()
            for character in "su3cl3" { _ = composer.handleKeyDown(key(character)) }
            #expect(composer.engineState.isComposing)
            _ = composer.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: .shift, timestamp: 1)
            let tap = composer.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [], timestamp: 1.1)
            #expect(tap.contains(.commit("你好")), "\(tap)")
            #expect(composer.engineState.isAsciiMode && !composer.engineState.isComposing)
            session.setAsciiMode(false)

            #expect(session.selectSchema("rime_ice"))
            #expect(words("nihao").contains("你好"))
            #expect(words("fong").contains("红") || words("fong").contains("紅"), "f ↔ h in full pinyin")
            #expect(try FuzzyPinyin.apply(["f-h"], characters: .taiwan, scheme: .full,
                                          schema: pack.appendingPathComponent("rime_ice.schema.yaml"), userDir: user) == .written)
            #expect(!fm.fileExists(atPath: user.appendingPathComponent("bopomofo.custom.yaml").path))
            #expect(try PinyinScheme.applySchemaList(.full, userDir: user) == .written)
            try store.linkData(.chinesePinyin, from: nil, names: PinyinScheme.zhuyinData)
            #expect(PinyinScheme.zhuyinData.allSatisfy { (try? fm.attributesOfItem(atPath: pack.appendingPathComponent($0).path)) == nil })
        },
    ]
}
