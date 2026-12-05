import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime
#if canImport(Darwin)
import Darwin
#endif

// 0.7.7, spec "\"[\" and \"]\" with a candidate highlighted (full pinyin and Shuangpin)", with the real librime and
// rime-ice (`make deps`), written from the spec by a separate agent; the implementer doesn't edit it (AGENTS.md rule
// 11). One rule for every candidate (rule 1, one behaviour):
// 1. "[" puts in the first character, "]" the last, of the candidate highlighted whose text is Chinese (has Han), a
//    Text Replacement phrase in Chinese included: that character alone, and the composition ends. librime's own
//    candidates keep what rime-ice's keys do with them (select_first_character / select_last_character).
// 2. A candidate that isn't Chinese (an English word, a Text Replacement phrase in Latin text): the candidate goes in,
//    then the bracket as librime types it with nothing composed (【 】 in Chinese punctuation, [ ] in English), as any
//    other punctuation key after a candidate highlighted. The key is never swallowed.
// 3. In Microsoft, Sogou and Ziguang Shuangpin ";" is a final (their schemas' `ing`), not punctuation, whatever is
//    highlighted (an English word included): nothing goes in, ";" goes to librime and the composition goes on.
// The engines as the app stacks them on librime's session: English words among its candidates (`EnglishWordsEngine`,
// the made-up word `BracketKeysRime.word` the one offered), the Mac's Text Replacements (`TextReplacementsEngine`,
// made-up phrases only, spec item 4). The bracket with nothing composed is asked of librime in the same session, as it
// is set, so no glyph is written here; what a key puts in the field is what the engine commits, then the key itself
// where the engine lets it through (`BracketKeysRime.document`). Full pinyin runs in this process's librime (`RimeFixture`); Shuangpin needs its
// schemas deployed, so each of its scenarios runs in a process of its own with its own user folder, as
// ShuangpinRimeTests does. Skipped without rime-ice's data, unless `make test` requires it.

enum BracketKeysRime {
    static let leftBracket = Int32(0x5B)
    static let rightBracket = Int32(0x5D)
    static let semicolon = Int32(0x3B)
    static let brackets = [leftBracket, rightBracket]

    /// Made up: an English word (offered as a word the user taught is, `EnglishWordsEngine.words`; rime-ice's own
    /// dictionary has no such word), and two Text Replacement phrases, one in Chinese, one in Latin text.
    static let word = "Limvex"
    static let chinesePhrase = "示例短语"
    static let latinPhrase = "Example phrase"

    static let fullPinyin = "rime_ice"
    static let xiaohe = "double_pinyin_flypy"
    /// The schemes whose ";" is a final ("ing"): Microsoft, Sogou, Ziguang.
    static let semicolonSchemes = ["double_pinyin_mspy", "double_pinyin_sogou", "double_pinyin_ziguang"]
    /// Letters with two-character words for their first rows, whose second row's characters differ from the first's:
    /// shi shi, in full pinyin and in Xiaohe (sh = u).
    static let letters = [fullPinyin: "shishi", xiaohe: "uiui"]
    /// The made-up word's first letters, which put it after librime's page (still pinyin): li, then the initial m,
    /// which ";" ends in the ";" schemes (ming).
    static let wordPrefix = "lim"

    static var dataAvailable: Bool {
        FileManager.default.fileExists(atPath: RimeFixture.sharedData.appendingPathComponent("build/rime_ice.table.bin").path)
    }

    static func name(_ key: Int32) -> String { String(UnicodeScalar(UInt8(key))) }

    /// What reaches the field for `key`: what the engine put in, then the key itself where the engine let it through.
    static func document(committed: String?, handled: Bool, key: Int32) -> String {
        (committed ?? "") + (handled ? "" : name(key))
    }

    /// What a key did: the rows shown for the letters, the row highlighted before it, what went in after it (and
    /// whether the engine took the key), and what is still composed.
    struct Typed: CustomStringConvertible {
        var rows: [String]
        var highlighted: Int
        var key: Int32
        var handled: Bool
        var committed: String?
        var composing: Bool
        var rawInput: String
        var document: String { BracketKeysRime.document(committed: committed, handled: handled, key: key) }
        var description: String {
            "\(rows.prefix(9)), highlighted \(highlighted), \(name(key)) \(handled ? "taken" : "let through"): "
                + "\(committed.map { "\"\($0)\"" } ?? "nothing") in, composing \(composing) (\"\(rawInput)\")"
        }
    }

    /// librime's `session` in `schema` as the app stacks it: English words among its candidates, the Text
    /// Replacements `replacements` among them.
    struct Stack {
        let session: RimeSession
        let engine: PinyinEngine
        let schema: String

        init(_ session: RimeSession, schema: String, replacements: [String: String] = [:]) throws {
            let words = EnglishWordsEngine(base: session, dictionary: EnglishDictionary([]), words: [BracketKeysRime.word])
            engine = TextReplacementsEngine(base: words) { replacements }
            _ = engine.selectSchema(schema)
            try #require(session.schema == schema, "couldn't select \(schema): \(String(describing: session.schema))")
            engine.clearComposition()
            _ = engine.takeCommit()
            self.session = session
            self.schema = schema
        }

        /// What reaches the field for `key` with nothing composed, librime's alone, in this session as it is set now
        /// (its punctuation): something, and nothing left composed.
        func bare(_ key: Int32) throws -> String {
            session.clearComposition()
            _ = session.takeCommit()
            let handled = session.processKey(key, mask: 0)
            let committed = session.takeCommit()
            let composing = session.snapshot().isComposing
            session.clearComposition()
            let typed = document(committed: committed, handled: handled, key: key)
            try #require(!typed.isEmpty && !composing,
                         "\(schema): \(name(key)) with nothing composed: \(String(describing: committed)), taken \(handled), composing \(composing)")
            return typed
        }

        /// `letters` typed, ↓ until the row `onto` picks from the rows shown is highlighted, then `key`.
        func type(_ letters: String, onto: ([String]) -> Int?, then key: Int32) throws -> Typed {
            engine.clearComposition()
            _ = engine.takeCommit()
            defer { engine.clearComposition() }
            for byte in letters.utf8 { _ = engine.processKey(Int32(byte), mask: 0) }
            let rows = engine.snapshot().candidates.map(\.text)
            let row = try #require(onto(rows), "\(schema), \(letters): no such row in \(rows)")
            for _ in 0..<row { _ = engine.processKey(RimeKey.down, mask: 0) }
            let highlighted = engine.snapshot().highlighted
            try #require(highlighted == row, "\(schema), \(letters): ↓ onto row \(row) of \(rows), highlighted \(highlighted)")
            let handled = engine.processKey(key, mask: 0)
            return Typed(rows: rows, highlighted: highlighted, key: key, handled: handled, committed: engine.takeCommit(),
                         composing: engine.snapshot().isComposing, rawInput: engine.rawInput)
        }
    }

    /// The second row when it is librime's own, Chinese, of two characters or more, its first and last characters not
    /// the first row's.
    static func ordinarySecond(_ rows: [String]) -> Int? {
        guard rows.count > 2, rows[1] != word, rows[1].containsHan, rows[1].count >= 2,
              rows[0].first != rows[1].first, rows[0].last != rows[1].last else { return nil }
        return 1
    }

    /// Rule 1, librime's own candidate (as today): ↓ onto the second row, "[" puts in its first character alone, "]"
    /// its last; nothing is left composed.
    static func bracketsOnOrdinaryCandidate(_ session: RimeSession, schema: String) throws {
        let stack = try Stack(session, schema: schema)
        let letters = try #require(Self.letters[schema])
        for bracket in brackets {
            let typed = try stack.type(letters, onto: ordinarySecond, then: bracket)
            let row = typed.rows[1]
            let wanted = bracket == leftBracket ? String(row.prefix(1)) : String(row.suffix(1))
            #expect(typed.document == wanted && !typed.composing, "\(schema), \(letters), ↓, \(name(bracket)): \(typed)")
        }
    }

    /// Rule 1, a Text Replacement phrase in Chinese, second among librime's candidates, ↓ onto it: "[" its first
    /// character alone, "]" its last, not the whole phrase and a bracket; nothing is left composed.
    static func bracketsOnChinesePhrase(_ session: RimeSession, schema: String) throws {
        let letters = try #require(Self.letters[schema])
        let stack = try Stack(session, schema: schema, replacements: [letters: chinesePhrase])
        for bracket in brackets {
            let typed = try stack.type(letters, onto: { $0.count > 2 && $0[1] == chinesePhrase ? 1 : nil }, then: bracket)
            let wanted = bracket == leftBracket ? String(chinesePhrase.prefix(1)) : String(chinesePhrase.suffix(1))
            #expect(typed.document == wanted && !typed.composing, "\(schema), \(letters), ↓, \(name(bracket)): \(typed)")
        }
    }

    /// Rule 2, a Text Replacement phrase in Latin text, second, ↓ onto it: the whole phrase, then the bracket as librime
    /// types it with nothing composed; nothing is left composed.
    static func bracketsOnLatinPhrase(_ session: RimeSession, schema: String, englishPunctuation: Bool = false) throws {
        let letters = try #require(Self.letters[schema])
        let stack = try Stack(session, schema: schema, replacements: [letters: latinPhrase])
        if englishPunctuation { try setEnglishPunctuation(session) }
        for bracket in brackets {
            let mark = try stack.bare(bracket)
            let typed = try stack.type(letters, onto: { $0.count > 2 && $0[1] == latinPhrase ? 1 : nil }, then: bracket)
            #expect(typed.document == latinPhrase + mark && !typed.composing,
                    "\(schema), \(letters), ↓, \(name(bracket)) (\(mark) with nothing composed): \(typed)")
        }
    }

    /// Rule 2, an English word highlighted: first, all its letters typed; after librime's page, its first letters typed
    /// and ↓ onto it. The word, then the bracket as librime types it with nothing composed; the key isn't swallowed,
    /// nothing is left composed.
    static func bracketsOnEnglishWord(_ session: RimeSession, schema: String, englishPunctuation: Bool = false) throws {
        let stack = try Stack(session, schema: schema)
        if englishPunctuation { try setEnglishPunctuation(session) }
        for letters in [word.lowercased(), wordPrefix] {
            for bracket in brackets {
                let mark = try stack.bare(bracket)
                let typed = try stack.type(letters, onto: { $0.firstIndex(of: word) }, then: bracket)
                #expect(typed.document == word + mark && !typed.composing,
                        "\(schema), \(letters), onto \(word), \(name(bracket)) (\(mark) with nothing composed): \(typed)")
            }
        }
    }

    /// Rule 3: in Microsoft, Sogou and Ziguang Shuangpin, ";" after "lim" with the made-up English word highlighted is
    /// the final of m (ming): nothing goes in, the word included; ";" is librime's input and it goes on composing.
    static func semicolonWithEnglishWord(_ session: RimeSession) throws {
        for schema in semicolonSchemes {
            let stack = try Stack(session, schema: schema)
            let typed = try stack.type(wordPrefix, onto: { $0.firstIndex(of: word) }, then: semicolon)
            #expect(typed.document.isEmpty, "\(schema), \(wordPrefix), onto \(word), ;: \(typed)")
            #expect(typed.composing && typed.rawInput == wordPrefix + ";", "\(schema), onto \(word), ;: \(typed)")
        }
    }

    /// Rule 3's guard, librime's own: the same with librime's own candidate highlighted (↓ onto its second).
    static func semicolonWithOrdinaryCandidate(_ session: RimeSession) throws {
        for schema in semicolonSchemes {
            let stack = try Stack(session, schema: schema)
            let ordinary: ([String]) -> Int? = { rows in rows.indices.dropFirst().first { rows[$0] != word && rows[$0].containsHan } }
            let typed = try stack.type(wordPrefix, onto: ordinary, then: semicolon)
            #expect(typed.document.isEmpty, "\(schema), \(wordPrefix), ↓, ;: \(typed)")
            #expect(typed.composing && typed.rawInput == wordPrefix + ";", "\(schema), ↓, ;: \(typed)")
        }
    }

    /// rime-ice's "中英标点" switch on: English punctuation with Chinese typed.
    static func setEnglishPunctuation(_ session: RimeSession) throws {
        session.api.pointee.set_option(session.id, "ascii_punct", 1)
        try #require(session.api.pointee.get_option(session.id, "ascii_punct") != 0)
        try #require(!session.snapshot().isAsciiMode, "Chinese is typed, only the punctuation is English")
    }
}

// MARK: - Full pinyin, in this process's librime

extension RimeEngineTests {
    @Test(.enabled(if: BracketKeysRime.dataAvailable || RimeFixture.dataRequired, "needs rime-ice's data (make deps)"))
    func bracketKeysPickACharacterOfAnOrdinaryCandidateInFullPinyin() throws {
        try BracketKeysRime.bracketsOnOrdinaryCandidate(RimeFixture.session(), schema: BracketKeysRime.fullPinyin)
    }

    @Test(.enabled(if: BracketKeysRime.dataAvailable || RimeFixture.dataRequired, "needs rime-ice's data (make deps)"))
    func bracketKeysPickACharacterOfAChinesePhraseInFullPinyin() throws {
        try BracketKeysRime.bracketsOnChinesePhrase(RimeFixture.session(), schema: BracketKeysRime.fullPinyin)
    }

    @Test(.enabled(if: BracketKeysRime.dataAvailable || RimeFixture.dataRequired, "needs rime-ice's data (make deps)"))
    func bracketKeysPutALatinPhraseInThenTheBracketInFullPinyin() throws {
        try BracketKeysRime.bracketsOnLatinPhrase(RimeFixture.session(), schema: BracketKeysRime.fullPinyin)
    }

    @Test(.enabled(if: BracketKeysRime.dataAvailable || RimeFixture.dataRequired, "needs rime-ice's data (make deps)"))
    func bracketKeysPutAnEnglishWordInThenTheBracketInFullPinyin() throws {
        try BracketKeysRime.bracketsOnEnglishWord(RimeFixture.session(), schema: BracketKeysRime.fullPinyin)
    }

    /// Rule 2 with English punctuation (rime-ice's "中英标点"), where librime lets a bracket with nothing composed through
    /// to the field: after the candidate, the bracket goes in the same way, never swallowed.
    @Test(.enabled(if: BracketKeysRime.dataAvailable || RimeFixture.dataRequired, "needs rime-ice's data (make deps)"))
    func bracketKeysAfterALatinCandidateInEnglishPunctuation() throws {
        try BracketKeysRime.bracketsOnLatinPhrase(RimeFixture.session(), schema: BracketKeysRime.fullPinyin, englishPunctuation: true)
        try BracketKeysRime.bracketsOnEnglishWord(RimeFixture.session(), schema: BracketKeysRime.fullPinyin, englishPunctuation: true)
    }
}

// MARK: - Shuangpin, each scenario in a process of its own

private enum BracketKeysWorker {
    static let workerKey = "ALLINONEIME_BRACKET_KEYS_ACCEPTANCE_WORKER"
    static let rootKey = "ALLINONEIME_BRACKET_KEYS_ACCEPTANCE_ROOT"
    static var worker: String? { ProcessInfo.processInfo.environment[workerKey] }
    static let schemas = [BracketKeysRime.fullPinyin, BracketKeysRime.xiaohe] + BracketKeysRime.semicolonSchemes
    static var dataAvailable: Bool {
        BracketKeysRime.dataAvailable && schemas.allSatisfy {
            FileManager.default.fileExists(atPath: RimeFixture.sharedData.appendingPathComponent("\($0).schema.yaml").path)
        }
    }

    /// Runs `scenario` in a copy of this test process with a user folder of its own, and waits for it.
    static func run(_ scenario: String) throws {
        let root = TestScratch.temporary("bracket-keys-rime-\(UUID().uuidString)")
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
            process.arguments = ["--test-bundle-path", path, "--filter", "BracketKeysRimeAcceptanceWorker", path,
                                 "--testing-library", "swift-testing"]
        } else {
            process.arguments = ["--testing-library", "swift-testing", "--filter", "BracketKeysRimeAcceptanceWorker"]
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
        try #require(report.contains("BRACKET_KEYS_WORKER_FINISHED:\(scenario)"), "\(scenario) didn't run:\n\(report)")
    }

    /// librime deployed in `root` with the schemas these scenarios type in, and a session.
    static func session(_ root: URL) throws -> RimeSession {
        let user = root.appendingPathComponent("Rime")
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        let patch = "patch:\n  schema_list:\n" + schemas.map { "    - schema: \($0)\n" }.joined()
        try patch.write(to: user.appendingPathComponent("default.custom.yaml"), atomically: true, encoding: .utf8)
        try RimeService.shared.start(sharedDataDir: RimeFixture.sharedData, userDataDir: user, logDir: nil, fullCheck: true,
                                     openCCDir: RimeFixture.thirdParty.appendingPathComponent("opencc"))
        try #require(RimeService.shared.waitUntilReady(timeout: 180), "librime didn't deploy")
        try #require(RimeService.shared.deploymentStatus == .succeeded)
        return try #require(RimeService.shared.makeSession())
    }

    static let scenarios: [String: @Sendable (URL) throws -> Void] = [
        "xiaohe-ordinary-candidate": { try BracketKeysRime.bracketsOnOrdinaryCandidate(session($0), schema: BracketKeysRime.xiaohe) },
        "xiaohe-chinese-phrase": { try BracketKeysRime.bracketsOnChinesePhrase(session($0), schema: BracketKeysRime.xiaohe) },
        "xiaohe-latin-phrase": { try BracketKeysRime.bracketsOnLatinPhrase(session($0), schema: BracketKeysRime.xiaohe) },
        "xiaohe-english-word": { try BracketKeysRime.bracketsOnEnglishWord(session($0), schema: BracketKeysRime.xiaohe) },
        "semicolon-english-word": { try BracketKeysRime.semicolonWithEnglishWord(session($0)) },
        "semicolon-ordinary-candidate": { try BracketKeysRime.semicolonWithOrdinaryCandidate(session($0)) },
    ]
}

@Suite(.serialized, .enabled(if: BracketKeysWorker.worker != nil))
struct BracketKeysRimeAcceptanceWorker {
    @Test func runScenario() throws {
        let scenario = try #require(BracketKeysWorker.worker)
        let root = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment[BracketKeysWorker.rootKey]))
        let run = try #require(BracketKeysWorker.scenarios[scenario], "unknown scenario \(scenario)")
        try run(root)
        print("BRACKET_KEYS_WORKER_FINISHED:\(scenario)")
    }
}

@Suite(.serialized, .enabled(if: BracketKeysWorker.worker == nil),
       .enabled(if: BracketKeysWorker.dataAvailable || RimeFixture.dataRequired, "needs rime-ice's Shuangpin data (make deps)"))
struct BracketKeysRimeAcceptanceTests {
    /// Rules 1 and 2 in Xiaohe: ↓ onto librime's own second candidate, a Text Replacement phrase in Chinese, one in
    /// Latin text; an English word highlighted.
    @Test(arguments: ["xiaohe-ordinary-candidate", "xiaohe-chinese-phrase", "xiaohe-latin-phrase", "xiaohe-english-word"])
    func bracketKeysInXiaohe(_ scenario: String) throws { try BracketKeysWorker.run(scenario) }

    /// Rule 3: ";" is a final in Microsoft, Sogou and Ziguang Shuangpin with an English word highlighted.
    @Test func semicolonIsAFinalWithAnEnglishWordHighlighted() throws { try BracketKeysWorker.run("semicolon-english-word") }

    /// Rule 3's guard: and with librime's own candidate highlighted, as librime has it.
    @Test func semicolonIsAFinalWithAnOrdinaryCandidateHighlighted() throws {
        try BracketKeysWorker.run("semicolon-ordinary-candidate")
    }
}
