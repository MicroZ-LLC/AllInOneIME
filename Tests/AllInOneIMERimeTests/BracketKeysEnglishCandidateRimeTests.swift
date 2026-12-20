import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime

enum BracketKeysEnglishCandidateRime {
    static let letters = "centimeter"
    static let offered = "Centimeterix"
    static let brackets: [Int32] = [0x5B, 0x5D]
    static let xiaohe = PinyinScheme.xiaohe.schema

    static func name(_ key: Int32) -> String { String(UnicodeScalar(UInt8(key))) }

    static func document(_ committed: String?, taken: Bool, key: Int32) -> String {
        (committed ?? "") + (taken ? "" : name(key))
    }

    static func check(_ session: RimeSession, schema: String, words: [String] = [], englishPunctuation: Bool = false) throws {
        let engine = TextReplacementsEngine(base: EnglishWordsEngine(base: session, dictionary: EnglishDictionary([]), words: words)) { [:] }
        _ = engine.selectSchema(schema)
        try #require(session.schema == schema, "couldn't select \(schema)")
        session.api.pointee.set_option(session.id, "ascii_punct", englishPunctuation ? 1 : 0)
        defer {
            engine.clearComposition()
            session.api.pointee.set_option(session.id, "ascii_punct", 0)
        }
        func typed() -> [String] {
            engine.clearComposition()
            _ = engine.takeCommit()
            for byte in letters.utf8 { _ = engine.processKey(Int32(byte), mask: 0) }
            return engine.snapshot().candidates.map(\.text)
        }
        let rows = typed()
        let english = rows.indices.filter { rows[$0] != offered && !rows[$0].containsHan && rows[$0].lowercased().hasPrefix(letters) }
        try #require(english.first != nil, "\(schema): no English candidate of librime's among \(rows)")
        if !words.isEmpty { try #require(rows.contains(offered), "\(schema): \(offered) not put in among \(rows)") }
        for bracket in brackets {
            session.clearComposition()
            _ = session.takeCommit()
            let bareTaken = session.processKey(bracket, mask: 0)
            let mark = document(session.takeCommit(), taken: bareTaken, key: bracket)
            try #require(!mark.isEmpty && !session.snapshot().isComposing, "\(schema): \(name(bracket)) with nothing composed")
            session.clearComposition()
            for row in english {
                #expect(typed() == rows)
                for _ in 0..<row { _ = engine.processKey(RimeKey.down, mask: 0) }
                try #require(engine.snapshot().highlighted == row, "\(schema): ↓ onto row \(row) of \(rows)")
                let taken = engine.processKey(bracket, mask: 0)
                let put = document(engine.takeCommit(), taken: taken, key: bracket)
                #expect(put == rows[row] + mark && !engine.snapshot().isComposing,
                        "\(schema), \(letters), row \(row) of \(rows), \(name(bracket)) (\(mark) with nothing composed): \(put)")
            }
        }
    }

    static func session(_ root: URL) throws -> RimeSession {
        let user = root.appendingPathComponent("Rime")
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        let patch = "patch:\n  schema_list:\n    - schema: \(PinyinScheme.fullSchema)\n    - schema: \(xiaohe)\n"
        try patch.write(to: user.appendingPathComponent("default.custom.yaml"), atomically: true, encoding: .utf8)
        try RimeService.shared.start(sharedDataDir: RimeFixture.sharedData, userDataDir: user, logDir: nil, fullCheck: true,
                                     openCCDir: RimeFixture.thirdParty.appendingPathComponent("opencc"))
        try #require(RimeService.shared.waitUntilReady(timeout: 180), "librime didn't deploy")
        try #require(RimeService.shared.deploymentStatus == .succeeded)
        return try #require(RimeService.shared.makeSession())
    }
}

extension RimeEngineTests {
    @Test func bracketKeysPutLibrimesEnglishCandidateInWholeInFullPinyin() throws {
        try BracketKeysEnglishCandidateRime.check(RimeFixture.session(), schema: PinyinScheme.fullSchema)
        try BracketKeysEnglishCandidateRime.check(RimeFixture.session(), schema: PinyinScheme.fullSchema,
                                                  words: [BracketKeysEnglishCandidateRime.offered])
    }

    @Test func bracketKeysPutLibrimesEnglishCandidateInWholeInEnglishPunctuation() throws {
        try BracketKeysEnglishCandidateRime.check(RimeFixture.session(), schema: PinyinScheme.fullSchema, englishPunctuation: true)
    }
}

struct BracketKeysEnglishCandidateRimeTests {
    let root = TestScratch.temporary("rime-bracket-english-\(UUID().uuidString)")
    static var runs: Bool { RimeWorker.scenario == nil && (RimeWorker.dataAvailable || RimeWorker.required) }

    @Test(.enabled(if: runs, "needs rime-ice (make deps)"))
    func bracketKeysPutLibrimesEnglishCandidateInWholeInXiaohe() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try RimeWorker.run("bracket-english-xiaohe", root: root)
    }

    static let scenarios: [String: @Sendable (URL) throws -> Void] = [
        "bracket-english-xiaohe": { root in
            let session = try BracketKeysEnglishCandidateRime.session(root)
            try BracketKeysEnglishCandidateRime.check(session, schema: BracketKeysEnglishCandidateRime.xiaohe)
            try BracketKeysEnglishCandidateRime.check(session, schema: BracketKeysEnglishCandidateRime.xiaohe, englishPunctuation: true)
        },
    ]
}
