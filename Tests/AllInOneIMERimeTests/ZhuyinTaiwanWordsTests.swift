import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime

struct ZhuyinTaiwanWordsTests {
    let root = TestScratch.temporary("rime-zhuyin-taiwan-\(UUID().uuidString)")

    @Test(.enabled(if: ZhuyinSchemaTests.runs, "needs the Zhuyin data (make deps)"))
    func theWordListsNoticeGoesWithIt() throws {
        let notice = try String(contentsOf: ZhuyinSchemaTests.data.appendingPathComponent("libchewing-data/NOTICE"), encoding: .utf8)
        #expect(notice.contains("libchewing Core Team") && notice.contains("LGPL-2.1-or-later"), "\(notice)")
    }

    @Test(.enabled(if: ZhuyinSchemaTests.runs, "needs rime-ice, the Zhuyin data and OpenCC's data (make deps)"))
    func wordsAreTypedAsTaiwanSaysAndWritesThem() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try RimeWorker.run("zhuyin-taiwan", root: root)
    }

    static let saidWithTheToneChange = [("u4fu3", "一起"), ("u42u03", "一點"), ("u4vu,", "一些")]
    static let saidWithTheFirstTone = [("u fu3", "一起"), ("u 2u03", "一點"), ("su3cl3", "你好")]
    static let written = [("xl3103", "老闆"), ("5;4cl4", "帳號"), ("ru4cj84", "計畫"), ("w96j0 ", "台灣"), ("cl3i7", "好喔")]

    static let scenarios: [String: @Sendable (URL) throws -> Void] = [
        "zhuyin-taiwan": { root in
            let session = try startedInTaiwansCharacters(root)
            func words(_ keys: String) -> [String] {
                session.clearComposition()
                for byte in keys.utf8 { _ = session.processKey(Int32(byte), mask: 0) }
                return session.snapshot().candidates.prefix(5).map(\.text)
            }
            for (keys, word) in saidWithTheToneChange + saidWithTheFirstTone + written {
                let found = words(keys)
                #expect(found.first == word, "\(keys): \(found)")
            }
            #expect(words("xl3103").contains("老板"), "the other way to write it stays")
        },
    ]

    static func startedInTaiwansCharacters(_ root: URL) throws -> RimeSession {
        let user = root.appendingPathComponent("Rime")
        let schema = RimeFixture.sharedData.appendingPathComponent("rime_ice.schema.yaml")
        #expect(try FuzzyPinyin.apply([], characters: .taiwan, scheme: .zhuyin, schema: schema, userDir: user) == .written)
        #expect(try PinyinScheme.applySchemaList(.zhuyin, userDir: user) == .written)
        try RimeService.shared.start(sharedDataDir: RimeFixture.sharedData, userDataDir: user, logDir: nil, fullCheck: true,
                                     openCCDir: TraditionalChineseRimeTests.openCC)
        try #require(RimeService.shared.waitUntilReady(timeout: 180))
        let session = try #require(RimeService.shared.makeSession())
        try #require(session.selectSchema("bopomofo"))
        session.learns = false
        return session
    }
}
