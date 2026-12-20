import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime

struct TraditionalChineseRimeTests {
    let root = TestScratch.temporary("rime-traditional-\(UUID().uuidString)")
    static let openCC = RimeFixture.thirdParty.appendingPathComponent("opencc", isDirectory: true)
    static let schema = RimeFixture.sharedData.appendingPathComponent("rime_ice.schema.yaml")
    static var runs: Bool {
        RimeWorker.scenario == nil && (RimeWorker.dataAvailable && FileManager.default.fileExists(atPath: openCC.path) || RimeWorker.required)
    }

    @Test(.enabled(if: runs, "no OpenCC data in ThirdParty/opencc (make deps)"))
    func taiwanThenHongKongThenSimplified() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try RimeWorker.run("traditional-switching", root: root)
    }

    @Test(.enabled(if: runs, "no OpenCC data in ThirdParty/opencc (make deps)"))
    func withoutTheDataPinyinStaysSimplifiedAndTheLogSaysSo() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try RimeWorker.run("traditional-without-data", root: root)
    }

    var shared: URL { root.appendingPathComponent("opencc-shared") }
    var user: URL { root.appendingPathComponent("user") }

    func bundled(_ text: String) throws {
        try FileManager.default.createDirectory(at: shared, withIntermediateDirectories: true)
        for name in ChineseCharacters.openCCFiles { try Data((text + " " + name).utf8).write(to: shared.appendingPathComponent(name)) }
    }

    func copied(_ name: String) throws -> String {
        try String(contentsOf: user.appendingPathComponent("opencc/" + name), encoding: .utf8)
    }

    @Test func theAppsDataIsCopiedAsTheLunarDatabaseIs() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        func provided(_ characters: ChineseCharacters) -> Date? { RimeService.providedOpenCC(userDataDir: user, for: characters) }
        try bundled("v1")
        #expect(provided(.taiwan) == nil)
        let before = Date().addingTimeInterval(-1)
        try RimeService.prepareOpenCC(from: shared, userDataDir: user)
        for name in ChineseCharacters.openCCFiles { #expect(try copied(name) == "v1 " + name) }
        let since = try #require(provided(.taiwan))
        #expect(since > before && since <= Date() && provided(.hongkong) != nil && provided(.simplified) == nil, "\(since)")
        try RimeService.prepareOpenCC(from: shared, userDataDir: user)
        #expect(try copied("s2twp.json") == "v1 s2twp.json" && provided(.taiwan) == since, "not copied again")
        try Data("mine".utf8).write(to: user.appendingPathComponent("opencc/s2hk.json"))
        try bundled("v2, an update")
        try RimeService.prepareOpenCC(from: shared, userDataDir: user)
        #expect(try copied("s2twp.json") == "v2, an update s2twp.json" && copied("STPhrases.ocd2") == "v2, an update STPhrases.ocd2")
        #expect(try copied("s2hk.json") == "mine")
        #expect(provided(.hongkong) == nil, "the user's own s2hk.json isn't the app's")
        #expect(try #require(provided(.taiwan)) >= since, "a Taiwan user doesn't use it")
        try FileManager.default.removeItem(at: user)
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        try Data("not a folder".utf8).write(to: user.appendingPathComponent("opencc"))
        let heard = Locked<[String]>(initialState: [])
        let stop = CoreLog.listen { message in heard.withLock { $0.append(message) } }
        defer { stop() }
        RimeService.supplyOpenCC(from: shared, userDataDir: user)
        #expect(heard.withLock { $0 }.contains { $0.contains("OpenCC data not copied") })
    }

    @Test(.enabled(if: FileManager.default.fileExists(atPath: openCC.path) || RimeFixture.dataRequired))
    func theDataHasEveryFileItsConfigsName() throws {
        func files(_ value: Any) -> [String] {
            if let object = value as? [String: Any] {
                if let file = object["file"] as? String { return [file] }
                return object.values.flatMap(files)
            }
            return (value as? [Any])?.flatMap(files) ?? []
        }
        for config in ChineseCharacters.openCCFiles where config.hasSuffix(".json") {
            let json = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.openCC.appendingPathComponent(config)))
            let names = files(json)
            #expect(!names.isEmpty && names.allSatisfy(ChineseCharacters.openCCFiles.contains), "\(config): \(names)")
            for characters in ChineseCharacters.allCases where characters.openCCConfig == config {
                #expect(Set(characters.openCCData) == Set([config] + names), "\(characters): \(characters.openCCData)")
            }
        }
        let present = try FileManager.default.contentsOfDirectory(atPath: Self.openCC.path)
        #expect(Set(present) == Set(ChineseCharacters.openCCFiles))
    }

    static func first(_ pinyin: String, in session: RimeSession) -> String? {
        session.clearComposition()
        type(pinyin, into: session)
        defer { session.clearComposition() }
        return session.snapshot().candidates.first?.text
    }

    static func quotes(in session: RimeSession) -> String {
        var text = ""
        for byte in [0x22, 0x22, 0x27, 0x27] as [Int32] {
            _ = session.processKey(byte, mask: 0)
            text += session.takeCommit() ?? ""
        }
        return text
    }

    static func pick(_ characters: ChineseCharacters, user: URL, deployed: Bool = true) throws -> FuzzyPinyin.Outcome {
        let outcome = try FuzzyPinyin.apply([], characters: characters, schema: schema, userDir: user)
        if deployed, outcome == .written || outcome == .removed {
            RimeService.shared.redeploy()
            try #require(RimeService.shared.waitUntilReady(timeout: 120))
        }
        return outcome
    }

    static let scenarios: [String: @Sendable (URL) throws -> Void] = [
        "traditional-switching": { root in
            let user = root.appendingPathComponent("Rime")
            let service = RimeService.shared
            #expect(try pick(.taiwan, user: user, deployed: false) == .written)
            try service.start(sharedDataDir: RimeFixture.sharedData, userDataDir: user, logDir: nil, fullCheck: true, openCCDir: openCC)
            try #require(service.waitUntilReady(timeout: 120))
            #expect(FileManager.default.fileExists(atPath: user.appendingPathComponent("opencc/STPhrases.ocd2").path))
            var session = try #require(service.makeSession())
            #expect(first("ruanjian", in: session) == "軟體")
            #expect(first("wangluo", in: session) == "網路")
            #expect(first("xinxi", in: session) == "資訊")
            #expect(quotes(in: session) == "「」『』")
            _ = service.api.pointee.set_option(session.id, "traditionalization", 0)
            #expect(first("ruanjian", in: session) == "软件")
            session = try #require(service.makeSession())
            #expect(first("ruanjian", in: session) == "軟體")
            #expect(try pick(.hongkong, user: user) == .written)
            session = try #require(service.makeSession())
            #expect(first("ruanjian", in: session) == "軟件")
            #expect(first("wangluo", in: session) == "網絡")
            #expect(quotes(in: session) == "「」『』")
            #expect(try pick(.simplified, user: user) == .removed)
            session = try #require(service.makeSession())
            #expect(first("ruanjian", in: session) == "软件")
            #expect(first("wangluo", in: session) == "网络")
            #expect(quotes(in: session) == "“”‘’")
        },
        "traditional-without-data": { root in
            let user = root.appendingPathComponent("Rime"), logs = root.appendingPathComponent("logs")
            let service = RimeService.shared
            #expect(try pick(.taiwan, user: user, deployed: false) == .written)
            try service.start(sharedDataDir: RimeFixture.sharedData, userDataDir: user, logDir: logs, fullCheck: true)
            try #require(service.waitUntilReady(timeout: 120))
            let session = try #require(service.makeSession())
            #expect(first("ruanjian", in: session) == "软件")
            let lines = try FileManager.default.contentsOfDirectory(at: logs, includingPropertiesForKeys: nil)
                .filter { $0.lastPathComponent.contains(".ERROR.") }
                .flatMap { ((try? String(contentsOf: $0, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init) }
            #expect(Doctor.summarizeLogLines(lines).contains { $0.hasPrefix(Doctor.failedOpenCC) }, "\(lines)")
        },
    ]
}

extension RimeEngineTests {
    @Test func pinyinIsSimplifiedWithoutTheCharactersPatch() throws {
        let session = try RimeFixture.session()
        defer { session.clearComposition() }
        #expect(TraditionalChineseRimeTests.first("ruanjian", in: session) == "软件")
        #expect(TraditionalChineseRimeTests.first("wangluo", in: session) == "网络")
    }
}
