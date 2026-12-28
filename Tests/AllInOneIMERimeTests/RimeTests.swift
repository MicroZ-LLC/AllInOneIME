import AllInOneIMETestSupport
import AllInOneIMECore
import Foundation
import Testing
@testable import AllInOneIMERime

enum RimeFixture {
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let thirdParty: URL = {
        if let given = ProcessInfo.processInfo.environment["ALLINONEIME_THIRDPARTY"], !given.isEmpty {
            return URL(fileURLWithPath: given, isDirectory: true)
        }
        return root.appendingPathComponent("ThirdParty", isDirectory: true)
    }()
    static let sharedData = thirdParty.appendingPathComponent("rime-data")
    static var dataRequired: Bool { ProcessInfo.processInfo.environment["ALLINONEIME_REQUIRE_RIME_DATA"] == "1" }
    static let userData = TestScratch.temporary("allinoneime-rime-tests-\(ProcessInfo.processInfo.processIdentifier)")

    static let startup: Result<TimeInterval, Error> = {
        do {
            guard FileManager.default.fileExists(atPath: sharedData.appendingPathComponent("build/rime_ice.table.bin").path) else {
                throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: sharedData.path + " (run `make deps`)"])
            }
            try? FileManager.default.removeItem(at: userData)
            atexit { try? FileManager.default.removeItem(at: RimeFixture.userData) }
            let started = Date()
            try RimeService.shared.start(sharedDataDir: sharedData, userDataDir: userData, logDir: nil)
            guard RimeService.shared.waitUntilReady(timeout: 120) else {
                throw CocoaError(.featureUnsupported, userInfo: [NSLocalizedDescriptionKey: "deployment timed out"])
            }
            return .success(Date().timeIntervalSince(started))
        } catch {
            return .failure(error)
        }
    }()

    static func session() throws -> RimeSession {
        _ = try startup.get()
        return try #require(RimeService.shared.makeSession())
    }
}

func key(_ char: Character, code: UInt16 = 0, modifiers: KeyModifiers = []) -> KeyEvent {
    KeyEvent(keyCode: code, characters: String(char), modifiers: modifiers)
}

let space = KeyEvent(keyCode: VirtualKey.space, characters: " ")
let enter = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r")

func startImprove(_ composer: Composer) {
    _ = composer.handleKeyDown(KeyEvent(keyCode: 0x13, characters: "@", modifiers: .shift))
    _ = composer.handleKeyDown(key("i"))
    _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.tab, characters: "\t"))
}

func type(_ text: String, into session: RimeSession) {
    for ch in text {
        let event = ch == " " ? space : key(ch)
        let mapped = RimeKey.map(event)!
        _ = session.processKey(mapped.keycode, mask: mapped.mask)
    }
}

@Suite(.serialized)
struct RimeEngineTests {
    @Test func deploysQuicklyFromPrebuiltData() throws {
        let seconds = try RimeFixture.startup.get()
        print("rime deployment took \(String(format: "%.2f", seconds))s")
        #expect(seconds < 30)
        #expect(RimeService.shared.currentSchemaName() == "rime_ice")
    }

    @Test func convertsAWord() throws {
        let s = try RimeFixture.session()
        type("nihao", into: s)
        let snap = s.snapshot()
        #expect(snap.isComposing)
        #expect(snap.candidates.first?.text == "你好")
        #expect(snap.candidates.first?.label == "1")
        #expect(s.rawInput == "nihao")
        _ = s.processKey(RimeKey.space, mask: 0)
        #expect(s.takeCommit() == "你好")
        #expect(!s.snapshot().isComposing)
    }

    @Test func convertsAWholeSentence() throws {
        let s = try RimeFixture.session()
        type("wojintianyoudianbushufu", into: s)
        let texts = s.snapshot().candidates.map(\.text)
        #expect(texts.first == "我今天有点不舒服", "candidates: \(texts)")
    }

    @Test func punctuationRawInputAndLatinMode() throws {
        let s = try RimeFixture.session()
        #expect(s.processKey(0x2C, mask: 0))
        #expect(s.takeCommit() == "，")

        type("hello", into: s)
        _ = s.processKey(RimeKey.returnKey, mask: 0)
        #expect(s.takeCommit() == "hello")

        s.setAsciiMode(true)
        #expect(s.snapshot().isAsciiMode)
        #expect(!s.processKey(0x61, mask: 0))
        s.setAsciiMode(false)
        #expect(!s.snapshot().isAsciiMode)
    }

    @Test func luaPluginsLoad() throws {
        let s = try RimeFixture.session()
        type("rq", into: s)
        let year = String(Calendar(identifier: .gregorian).component(.year, from: Date()))
        let texts = s.snapshot().candidates.map(\.text)
        #expect(texts.contains { $0.contains(year) }, "candidates: \(texts)")
        s.clearComposition()
    }

    @Test func lunarTranslatorFindsItsDatabaseInAFreshUserFolder() throws {
        let s = try RimeFixture.session()
        defer { s.clearComposition() }
        #expect(FileManager.default.fileExists(atPath: RimeFixture.userData.appendingPathComponent("lua/lunar.db").path))
        type("nl", into: s)
        #expect(s.snapshot().candidates.contains { $0.text.contains("年") && !$0.text.contains("错误") })
        s.clearComposition()
        type("N20240101", into: s)
        #expect(s.snapshot().candidates.contains { $0.text.contains("兔年") && $0.text.contains("二十") })
    }

    @Test func lunarDatabaseKeepsTheUsersOwnData() throws {
        let folder = TestScratch.temporary("allinoneime-lunar-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let user = folder.appendingPathComponent("user")
        try RimeService.prepareLunarDatabase(sharedDataDir: RimeFixture.sharedData, userDataDir: user)
        let database = user.appendingPathComponent("lua/lunar.db")
        #expect(try Data(contentsOf: database) == Data(contentsOf: RimeFixture.sharedData.appendingPathComponent("lua/lunar.db")))
        try Data("user database".utf8).write(to: database)
        try RimeService.prepareLunarDatabase(sharedDataDir: RimeFixture.sharedData, userDataDir: user)
        #expect(try String(contentsOf: database, encoding: .utf8) == "user database")
        try RimeService.prepareLunarDatabase(sharedDataDir: folder.appendingPathComponent("missing"), userDataDir: user)
    }

    @Test func composerDraftsChineseAndTranslatesOnSecondSpace() throws {
        let composer = Composer(engine: try RimeFixture.session(), actionKey: .space)
        startImprove(composer)
        #expect(composer.draft == "@improve ")
        for ch in "wojintianyoudianbushufu" { _ = composer.handleKeyDown(key(ch)) }
        #expect(composer.markedText.hasSuffix("fu"))
        let confirm = composer.handleKeyDown(space)
        #expect(confirm.handled)
        #expect(!confirm.effects.contains { if case .commit = $0 { return true } else { return false } })
        #expect(composer.draft == "@improve 我今天有点不舒服")
        #expect(composer.phase == .drafting)

        _ = composer.handleKeyDown(key(","))
        #expect(composer.draft == "@improve 我今天有点不舒服，")
        for ch in "xiangqingjia" { _ = composer.handleKeyDown(key(ch)) }
        _ = composer.handleKeyDown(space)
        #expect(composer.draft == "@improve 我今天有点不舒服，想请假")

        let translate = composer.handleKeyDown(space)
        #expect(translate.effects.first == .startConversion(input: "我今天有点不舒服，想请假", id: 1))
        #expect(composer.phase == .translating(id: 1))
    }

    @Test func optionSpaceActsWithTheRealEngine() throws {
        let optionSpace = KeyEvent(keyCode: VirtualKey.space, characters: "\u{A0}", charactersIgnoringModifiers: " ",
                                   modifiers: .option)
        let composer = Composer(engine: try RimeFixture.session(), actionKey: .optionSpace)
        startImprove(composer)
        for ch in "wojintianyoudianbushufu" { _ = composer.handleKeyDown(key(ch)) }
        let r = composer.handleKeyDown(optionSpace)
        #expect(r.handled && r.effects.first == .startConversion(input: "我今天有点不舒服", id: 1))
        #expect(composer.phase == .translating(id: 1) && !composer.engineState.isComposing)
        _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}"))

        for ch in "xiangqingjia" { _ = composer.handleKeyDown(key(ch)) }
        _ = composer.handleKeyDown(space)
        let typed = composer.draft
        #expect(typed.hasPrefix("@improve 我今天有点不舒服") && !composer.engineState.isComposing)
        _ = composer.handleKeyDown(space)
        #expect(composer.draft == typed + " " && composer.phase == .drafting)
        #expect(composer.handleKeyDown(optionSpace).effects.first
                == .startConversion(input: String(typed.dropFirst("@improve ".count)), id: 2))
        composer.engine?.clearComposition()
    }

    @Test func regularInputMethodWithAtCommandsWithTheRealEngine() throws {
        let composer = Composer(engine: try RimeFixture.session())
        #expect(composer.actionKey == .enter)
        for ch in "nihao" { _ = composer.handleKeyDown(key(ch)) }
        #expect(composer.handleKeyDown(space).effects.contains(.commit("你好")) && composer.draft.isEmpty)
        _ = composer.handleKeyDown(KeyEvent(keyCode: 0x13, characters: "@", modifiers: .shift))
        _ = composer.handleKeyDown(key("q"))
        _ = composer.handleKeyDown(enter)
        #expect(composer.draft == "@question ")
        for ch in "liangzijisuan" { _ = composer.handleKeyDown(key(ch)) }
        _ = composer.handleKeyDown(space)
        #expect(composer.handleKeyDown(enter).effects.first == .startCommand(.question, input: "量子计算", id: 1))
        composer.engine?.clearComposition()
    }

    @Test func commandInsideATextWithTheRealEngine() throws {
        let engine = try RimeFixture.session()
        let composer = Composer(engine: engine)
        composer.commands = Command.catalog([CustomCommand(name: "stock", type: .run, argv: ["stock", "{input}"])])
        let at = KeyEvent(keyCode: 0x13, characters: "@", modifiers: .shift)
        _ = composer.handleKeyDown(at)
        _ = composer.handleKeyDown(key("q"))
        _ = composer.handleKeyDown(enter)
        for ch in "nihao" { _ = composer.handleKeyDown(key(ch)) }
        _ = composer.handleKeyDown(space)
        _ = composer.handleKeyDown(at)
        #expect(composer.draft == "@question 你好@")
        #expect(composer.paletteMatches.map(\.name) == ["js", "stock"])
        for ch in "st" { _ = composer.handleKeyDown(key(ch)) }
        _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.tab, characters: "\t"))
        #expect(composer.draft == "@question 你好@stock " && composer.engineState.isAsciiMode)
        for ch in "AAPL" { _ = composer.handleKeyDown(KeyEvent(keyCode: 0, characters: String(ch), modifiers: .shift)) }
        _ = composer.handleKeyDown(space)
        #expect(composer.draft == "@question 你好@stock AAPL " && !composer.engineState.isAsciiMode)
        for ch in "zenmeyang" { _ = composer.handleKeyDown(key(ch)) }
        _ = composer.handleKeyDown(space)
        let effects = composer.handleKeyDown(enter).effects
        guard case let .startPlan(outer, plan, _)? = effects.first else {
            Issue.record("expected a plan: \(effects)")
            return
        }
        #expect(outer == .question && plan.inner.map(\.argument) == ["AAPL"])
        #expect(plan.input(outputs: ["QUOTE"]) == "你好QUOTE 怎么样")
        composer.engine?.clearComposition()
    }

    @Test func returnActsWithTheRealEngine() throws {
        let composer = Composer(engine: try RimeFixture.session())
        #expect(composer.actionKey == .enter)
        startImprove(composer)
        for ch in "wojintianyoudianbushufu" { _ = composer.handleKeyDown(key(ch)) }
        _ = composer.handleKeyDown(space)
        let r = composer.handleKeyDown(enter)
        #expect(r.handled && r.effects.first == .startConversion(input: "我今天有点不舒服", id: 1))
        _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}"))
        let shiftReturn = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .shift)
        let asTyped = composer.handleKeyDown(shiftReturn)
        #expect(asTyped.effects.contains(.commit("@improve 我今天有点不舒服")) && composer.phase == .idle)
        startImprove(composer)
        for ch in "nihao" { _ = composer.handleKeyDown(key(ch)) }
        _ = composer.handleKeyDown(shiftReturn)
        #expect(composer.draft == "@improve nihao")
        composer.engine?.clearComposition()
    }

    @Test func optionTapActsWithTheRealEngine() throws {
        let composer = Composer(engine: try RimeFixture.session(), actionKey: .optionTap)
        #expect(composer.actionKey == .optionTap)
        startImprove(composer)
        for ch in "wojintianyoudianbushufu" { _ = composer.handleKeyDown(key(ch)) }
        _ = composer.handleFlagsChanged(keyCode: VirtualKey.leftOption, modifiers: [.option, .leftOption], timestamp: 1)
        let tap = composer.handleFlagsChanged(keyCode: VirtualKey.leftOption, modifiers: [], timestamp: 1.08)
        #expect(tap.first == .startConversion(input: "我今天有点不舒服", id: 1))
        #expect(composer.phase == .translating(id: 1) && !composer.engineState.isComposing)
        _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.escape, characters: "\u{1B}"))
        composer.engine?.clearComposition()
    }

    @Test func shiftSpaceIsSpaceWithTheRealEngine() throws {
        let composer = Composer(engine: try RimeFixture.session())
        let shiftSpace = KeyEvent(keyCode: VirtualKey.space, characters: " ", modifiers: .shift)
        for ch in "nihao" { _ = composer.handleKeyDown(key(ch)) }
        let r = composer.handleKeyDown(shiftSpace)
        #expect(r.handled && r.effects.contains(.commit("你好")) && composer.phase == .idle)
        #expect(composer.handleKeyDown(shiftSpace) == .passThrough)
        startImprove(composer)
        for ch in "nihao" { _ = composer.handleKeyDown(key(ch)) }
        _ = composer.handleKeyDown(shiftSpace)
        _ = composer.handleKeyDown(shiftSpace)
        #expect(composer.draft == "@improve 你好 " && composer.phase == .drafting)
        composer.engine?.clearComposition()
    }

    @Test func englishModeDraftsWithTheRealEngine() throws {
        let composer = Composer(engine: try RimeFixture.session(), actionKey: .space)
        composer.setInputMode(.english)
        #expect(composer.engineState.isAsciiMode)
        startImprove(composer)
        for ch in "Hi" {
            _ = composer.handleKeyDown(KeyEvent(keyCode: 0, characters: String(ch),
                                                modifiers: ch.isUppercase ? .shift : []))
        }
        _ = composer.handleKeyDown(key(","))
        _ = composer.handleKeyDown(space)
        for ch in "team" { _ = composer.handleKeyDown(key(ch)) }
        #expect(composer.draft == "@improve Hi, team" && composer.isLatinDraft)
        _ = composer.handleKeyDown(space)
        #expect(composer.handleKeyDown(space).effects.first == .startConversion(input: "Hi, team", id: 1))
        _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}"))
        let r = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .shift))
        #expect(r.handled && r.effects.contains(.commit("@improve Hi, team ")))
        composer.setInputMode(.chinese)
        #expect(!composer.engineState.isAsciiMode)
    }

    @Test func capsLockMidCompositionKeepsEditing() throws {
        let composer = Composer(engine: try RimeFixture.session())
        for ch in "nihao" { _ = composer.handleKeyDown(key(ch)) }
        _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}", modifiers: .capsLock))
        #expect(composer.markedText.replacingOccurrences(of: " ", with: "") == "niha")
        _ = composer.handleKeyDown(KeyEvent(keyCode: 0x1F, characters: "O", charactersIgnoringModifiers: "o", modifiers: .capsLock))
        #expect(composer.markedText.replacingOccurrences(of: " ", with: "") == "nihao")
        let r = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.space, characters: " ", modifiers: .capsLock))
        #expect(r.effects.contains(.commit("你好")))
    }

    @Test func shiftTapKeepsPickedWords() throws {
        let composer = Composer(engine: try RimeFixture.session())
        for ch in "nihaoma" { _ = composer.handleKeyDown(key(ch)) }
        var picked = false
        for _ in 0..<6 where !picked {
            if let i = composer.engineState.candidates.firstIndex(where: { $0.text == "你好" }) {
                _ = composer.choose(index: i)
                picked = true
            } else {
                _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.pageDown, characters: "\u{F72D}"))
            }
        }
        try #require(picked, "你好 not among the candidates for nihaoma")
        #expect(composer.markedText.hasPrefix("你好"))
        _ = composer.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: .shift, timestamp: 1)
        let tap = composer.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [], timestamp: 1.1)
        #expect(tap.contains(.commit("你好ma")))
        #expect(composer.engineState.isAsciiMode)
        #expect(!composer.engineState.isComposing)
    }

    @Test func redeployInvalidatesOldSessions() throws {
        var old: RimeSession? = try RimeFixture.session()
        RimeService.shared.redeploy()
        #expect(old?.isValid == false)
        #expect(RimeService.shared.waitUntilReady(timeout: 120))
        let fresh = try #require(RimeService.shared.makeSession())
        #expect(old?.isValid == false)
        old = nil
        #expect(fresh.isValid)
        type("nihao", into: fresh)
        #expect(fresh.snapshot().candidates.first?.text == "你好")
    }

    @Test func fuzzyPinyinWithTheRealEngine() throws {
        _ = try RimeFixture.startup.get()
        let schema = RimeFixture.sharedData.appendingPathComponent("rime_ice.schema.yaml")
        func candidates(_ input: String) throws -> [String] {
            let s = try RimeFixture.session()
            type(input, into: s)
            return s.snapshot().candidates.map(\.text)
        }
        let nan: Set = ["难", "南", "男"]
        defer {
            _ = try? FuzzyPinyin.apply([], schema: schema, userDir: RimeFixture.userData)
            RimeService.shared.redeploy()
            RimeService.shared.waitUntilReady(timeout: 120)
        }
        #expect(try FuzzyPinyin.apply(["n-l"], schema: schema, userDir: RimeFixture.userData) == .written)
        RimeService.shared.redeploy()
        #expect(RimeService.shared.waitUntilReady(timeout: 120))
        let fuzzy = try candidates("lan")
        #expect(fuzzy.contains { nan.contains($0) }, "lan with n ↔ l: \(fuzzy)")
        #expect(try FuzzyPinyin.apply([], schema: schema, userDir: RimeFixture.userData) == .removed)
        RimeService.shared.redeploy()
        #expect(RimeService.shared.waitUntilReady(timeout: 120))
        let plain = try candidates("lan")
        #expect(!plain.contains { nan.contains($0) }, "lan without fuzzy pinyin: \(plain)")
    }
}
