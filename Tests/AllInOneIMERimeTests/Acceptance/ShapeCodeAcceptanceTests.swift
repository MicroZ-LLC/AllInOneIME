import AllInOneIMECore
import AllInOneIMETestSupport
@testable import AllInOneIMERime
import Foundation
import Testing
#if canImport(Darwin)
import Darwin
#endif

private enum ShapeCodeAdapter {
    static let shipped = ["moqi", "flypy", "wubi86", "cangjie"]

    static func setShapeCode(_ table: String?, in config: inout Config) {
        config.shapeCode = table
    }

    static let data = RimeFixture.thirdParty.appendingPathComponent("rime-aux-code")

    static var dataAvailable: Bool {
        FileManager.default.fileExists(atPath: data.appendingPathComponent("lua/aux_code.lua").path)
            && FileManager.default.fileExists(atPath: data.appendingPathComponent("aux_code").path)
    }

    static func install(store: LanguagePackStore, code: URL) throws {
        let lua = code.appendingPathComponent("aux_code.lua")
        if !FileManager.default.fileExists(atPath: lua.path) {
            try FileManager.default.copyItem(at: data.appendingPathComponent("lua/aux_code.lua"), to: lua)
        }
        try store.linkData(.chinesePinyin, from: data, names: ["aux_code"])
    }

    static func writePatches(_ config: Config, pack: URL, user: URL) throws -> FuzzyPinyin.Outcome {
        try FuzzyPinyin.apply(config.fuzzyPinyin, characters: config.typedChinese, scheme: config.typedPinyin,
                              shapeCode: config.shapeCode.flatMap(ShapeCode.init(rawValue:)),
                              schema: pack.appendingPathComponent("rime_ice.schema.yaml"), userDir: user)
    }
}

private struct TableCase: Sendable {
    let table: String
    let fish: String
    let rare: String
    let ying: String
    let letters: String
    let first: String
    let later: String
    let gone: String
}

private let tableCases = [
    TableCase(table: "moqi", fish: "da", rare: "id", ying: "dn", letters: "d", first: "激欲", later: "鲫鱼", gone: "给予"),
    TableCase(table: "flypy", fish: "da", rare: "id", ying: "df", letters: "d", first: "激欲", later: "鲫鱼", gone: "给予"),
    TableCase(table: "ziranma", fish: "da", rare: "iy", ying: "dy", letters: "d", first: "激欲", later: "鲫鱼", gone: "给予"),
    TableCase(table: "wubi86", fish: "qg", rare: "jw", ying: "iy", letters: "w", first: "几欲", later: "觊觎", gone: "给予"),
    TableCase(table: "cangjie", fish: "nm", rare: "ln", ying: "ev", letters: "n", first: "鲫鱼", later: "给予", gone: "基于"),
]

private enum ShapeCodeRime {
    static let workerKey = "ALLINONEIME_SHAPE_CODE_ACCEPTANCE_WORKER"
    static let rootKey = "ALLINONEIME_SHAPE_CODE_ACCEPTANCE_ROOT"
    static var worker: String? { ProcessInfo.processInfo.environment[workerKey] }
    static var rimeData: Bool {
        ["rime_ice.schema.yaml", "double_pinyin_mspy.schema.yaml", "build/rime_ice.table.bin"].allSatisfy {
            FileManager.default.fileExists(atPath: RimeFixture.sharedData.appendingPathComponent($0).path)
        }
    }
    static var dataAvailable: Bool { rimeData && ShapeCodeAdapter.dataAvailable }
    static let openCC = RimeFixture.thirdParty.appendingPathComponent("opencc")
    static let zhuyin = RimeFixture.thirdParty.appendingPathComponent("rime-zhuyin")
    static var zhuyinAvailable: Bool {
        FileManager.default.fileExists(atPath: zhuyin.path) && FileManager.default.fileExists(atPath: openCC.path)
    }

    static let nothingComposedGrave = "·"

    static func run(_ scenario: String) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("shape-code-rime-\(UUID().uuidString)")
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
            process.arguments = ["--test-bundle-path", path, "--filter", "ShapeCodeRimeAcceptanceWorker", path,
                                 "--testing-library", "swift-testing"]
        } else {
            process.arguments = ["--testing-library", "swift-testing", "--filter", "ShapeCodeRimeAcceptanceWorker"]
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
        try #require(report.contains("SHAPE_CODE_WORKER_FINISHED:\(scenario)"), "\(scenario) didn't run:\n\(report)")
    }

    static func scenario(_ name: String, root: URL) throws {
        if name.hasPrefix("table:") {
            let table = String(name.dropFirst("table:".count))
            try tableScenario(try #require(tableCases.first { $0.table == table }, "no case for \(table)"), root: root)
        } else if name == "on-and-off" {
            try onAndOff(root)
        } else if name == "zhuyin" {
            try zhuyinScenario(root)
        } else {
            Issue.record("unknown scenario \(name)")
        }
    }

    struct Folders {
        let root: URL
        let pack: URL
        let user: URL
        var store: LanguagePackStore { LanguagePackStore(directory: root.appendingPathComponent("LanguagePacks")) }
    }

    static func prepare(_ root: URL) throws -> Folders {
        let removed = try String(contentsOf: RemovedCandidatesFilterRimeTests.script, encoding: .utf8)
        let pack = try RemovedCandidatesFilterRimeTests.pack(root, code: "rime-lua", script: removed)
        let folders = Folders(root: root, pack: pack, user: root.appendingPathComponent("Rime"))
        try ShapeCodeAdapter.install(store: folders.store, code: root.appendingPathComponent("rime-lua"))
        return folders
    }

    static func config(_ table: String?, scheme: PinyinScheme, characters: ChineseCharacters = .simplified) -> Config {
        var config = Config.default
        config.setOrder([Language.chinese, .english])
        config.chineseCharacters = characters
        config.pinyinScheme = scheme.setting
        ShapeCodeAdapter.setShapeCode(table, in: &config)
        return config
    }

    static func start(_ folders: Folders, _ config: Config) throws {
        _ = try ShapeCodeAdapter.writePatches(config, pack: folders.pack, user: folders.user)
        _ = try PinyinScheme.applySchemaList(config.typedPinyin, userDir: folders.user)
        try RimeService.shared.start(sharedDataDir: folders.pack, userDataDir: folders.user, logDir: nil, fullCheck: true,
                                     openCCDir: openCC)
        try #require(RimeService.shared.waitUntilReady(timeout: 180), "librime didn't deploy")
        try #require(RimeService.shared.deploymentStatus == .succeeded)
    }

    @discardableResult
    static func change(_ folders: Folders, to config: Config) throws -> FuzzyPinyin.Outcome {
        let outcome = try ShapeCodeAdapter.writePatches(config, pack: folders.pack, user: folders.user)
        let listed = try PinyinScheme.applySchemaList(config.typedPinyin, userDir: folders.user)
        if outcome != .unchanged || listed == .written {
            RimeService.shared.redeploy()
            try #require(RimeService.shared.waitUntilReady(timeout: 180), "librime didn't deploy again")
            try #require(RimeService.shared.deploymentStatus == .succeeded)
        }
        return outcome
    }

    static func deployed(_ schema: String, _ folders: Folders) throws -> String {
        try String(contentsOf: folders.user.appendingPathComponent("build/\(schema).schema.yaml"), encoding: .utf8)
    }

    static func session(_ schema: String) throws -> RimeSession {
        let session = try #require(RimeService.shared.makeSession())
        try #require(session.selectSchema(schema), "couldn't select \(schema)")
        return session
    }

    static func list(_ keys: String, in session: RimeSession) -> [String] {
        session.clearComposition()
        for byte in keys.utf8 { _ = session.processKey(Int32(byte), mask: 0) }
        var texts: [String] = []
        for _ in 0..<80 {
            let snapshot = session.snapshot()
            texts += snapshot.candidates.map(\.text)
            if snapshot.isLastPage || snapshot.candidates.isEmpty { break }
            _ = session.processKey(RimeKey.pageDown, mask: 0)
        }
        session.clearComposition()
        return texts
    }

    static func host(_ session: RimeSession, _ config: Config) -> FakeHost {
        let fixed = config
        var services = SessionServices(loadSettings: { fixed })
        services.levelOne = { .engine(session) }
        let host = FakeHost(services: services)
        host.appTypesKeys = true
        host.focus()
        return host
    }

    static let backspace = KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}")

    static func rows(_ host: FakeHost) -> [String] { host.panel?.rows.map(\.text) ?? [] }

    static func isHan(_ text: String) -> Bool {
        !text.isEmpty && text.unicodeScalars.allSatisfy { $0.properties.isIdeographic }
    }

    static func isUnchanged(_ grave: [String], from plain: [String]) -> Bool {
        !grave.isEmpty && plain.starts(with: grave)
            && plain.dropFirst(grave.count).allSatisfy { !($0.count == 1 && isHan($0)) }
    }

    static func tableScenario(_ table: TableCase, root: URL) throws {
        let folders = try prepare(root)
        try start(folders, config(table.table, scheme: .microsoft))
        for schema in ["rime_ice", "double_pinyin_mspy"] {
            #expect(try deployed(schema, folders).contains("lua_filter@*aux_code"), "\(table.table): \(schema)'s filters")
        }
        let session = try session("rime_ice")
        for scheme in [PinyinScheme.full, .microsoft] {
            try #require(session.selectSchema(scheme.schema))
            try filters(table, scheme: scheme, session: session)
        }
        for scheme in [PinyinScheme.full, .microsoft] {
            try typesThroughTheApp(table, scheme: scheme, session: session)
        }
    }

    static func filters(_ table: TableCase, scheme: PinyinScheme, session: RimeSession) throws {
        let name = "\(table.table) in \(scheme)"
        let yu = list("yu", in: session)
        try #require(yu.contains("鱼") && yu.contains("蝓") && yu.first != "鱼", "\(name): yu → \(yu.prefix(20))")
        let grave = list("yu`", in: session)
        #expect(isUnchanged(grave, from: yu), "\(name): yu` → \(grave.suffix(10)), yu → \(yu.suffix(10))")
        let fish = list("yu`" + table.fish, in: session)
        #expect(fish.first == "鱼", "\(name): yu`\(table.fish) → \(fish.prefix(10))")
        #expect(Set(fish).isSubset(of: Set(yu)), "\(name): only yu's candidates")
        #expect(!fish.contains(yu[0]) && fish.count < yu.count, "\(name): the unmatched aren't listed: \(fish.prefix(10))")
        let rare = list("yu`" + table.rare, in: session)
        #expect(rare.first == "蝓", "\(name): yu`\(table.rare) → \(rare.prefix(10))")
        let one = list("yu`" + table.fish.prefix(1), in: session)
        #expect(one.contains("鱼") && Set(one).isSubset(of: Set(yu)) && one.count < yu.count, "\(name): \(one.prefix(10))")
        #expect(Set(fish).isSubset(of: Set(one)), "\(name): a second letter narrows what one listed")
        let ying = scheme == .microsoft ? "y;" : "ying"
        let yings = list(ying + "`" + table.ying, in: session)
        #expect(yings.first == "瀛", "\(name): \(ying)`\(table.ying) → \(yings.prefix(10))")
        let jiyu = list("jiyu", in: session)
        let unfirst = try #require(jiyu.firstIndex(of: table.first), "\(name): \(table.first) among jiyu's")
        let unlater = try #require(jiyu.firstIndex(of: table.later), "\(name): \(table.later) among jiyu's")
        try #require(unlater < unfirst && jiyu.contains(table.gone), "\(name): jiyu → \(jiyu.prefix(20))")
        let words = list("jiyu`" + table.letters, in: session)
        #expect(!words.contains(table.gone), "\(name): \(table.gone) has no matching character: \(words.prefix(20))")
        #expect(Set(words).isSubset(of: Set(jiyu)), "\(name): only jiyu's candidates")
        if let first = words.firstIndex(of: table.first), let later = words.firstIndex(of: table.later) {
            #expect(first < later, "\(name): the first character's match first: \(words.prefix(20))")
        } else {
            Issue.record("\(name): jiyu`\(table.letters) lists both \(table.first) and \(table.later): \(words.prefix(20))")
        }
    }

    static func typesThroughTheApp(_ table: TableCase, scheme: PinyinScheme, session: RimeSession) throws {
        let name = "\(table.table) in \(scheme)"
        let config = config(table.table, scheme: scheme)
        try #require(session.selectSchema(scheme.schema))
        let yu = list("yu", in: session), one = list("yu`" + table.fish.prefix(1), in: session)
        let host = host(session, config)
        host.type("yu`" + table.fish)
        #expect(session.rawInput == "yu`" + table.fish && rows(host).first == "鱼", "\(name): \(rows(host))")
        #expect(host.document.isEmpty && host.marked.isEmpty && !host.preedit.isEmpty, "\(name): only the panel shows it")
        host.press(backspace)
        #expect(session.rawInput == "yu`" + table.fish.prefix(1) && rows(host) == Array(one.prefix(rows(host).count)),
                "\(name): \(session.rawInput) \(rows(host))")
        host.press(backspace)
        #expect(session.rawInput == "yu`" && rows(host) == Array(yu.prefix(rows(host).count)) && !rows(host).isEmpty,
                "\(name): \(session.rawInput) \(rows(host))")
        host.press(backspace)
        #expect(session.rawInput == "yu", "\(name): \(session.rawInput)")
        host.press(backspace)
        #expect(session.rawInput == "y", "\(name): \(session.rawInput)")
        host.press(backspace)
        #expect(session.rawInput.isEmpty && host.document.isEmpty && host.panel == nil, "\(name): \(host.document)")

        host.type("yu`" + table.fish)
        host.press(FakeHost.space)
        #expect(host.document == "鱼" && session.rawInput.isEmpty, "\(name): \(host.document)")
        host.type("jiyu`" + table.letters)
        let word = try #require(rows(host).firstIndex { $0.count == 2 && isHan($0) }, "\(name): \(rows(host))")
        let wordText = rows(host)[word]
        host.type(String(word + 1))
        #expect(host.document == "鱼" + wordText && session.rawInput.isEmpty, "\(name): \(host.document)")
        let before = host.document
        host.type("jiyu`" + table.letters)
        let single = try #require(rows(host).firstIndex { $0.count == 1 && isHan($0) }, "\(name): \(rows(host))")
        let picked = rows(host)[single]
        host.type(String(single + 1))
        #expect(host.document == before, "\(name): a part picked stays in the panel")
        for _ in 0..<4 where !session.rawInput.isEmpty { host.press(FakeHost.space) }
        let added = String(host.document.dropFirst(before.count))
        #expect(added.hasPrefix(picked) && isHan(added) && session.rawInput.isEmpty, "\(name): \(added)")
        let typed = host.document
        host.type("`")
        #expect(host.document == typed + nothingComposedGrave && session.rawInput.isEmpty && host.panel == nil,
                "\(name): \(host.document)")
    }

    static func onAndOff(_ root: URL) throws {
        let shipped = tableCases.filter { ShapeCodeAdapter.shipped.contains($0.table) }
        let on = try #require(shipped.first, "no table shipped")
        let folders = try prepare(root)
        var settings = config(nil, scheme: .microsoft)
        try start(folders, settings)
        try isAsToday(folders, "off")

        ShapeCodeAdapter.setShapeCode(on.table, in: &settings)
        #expect(try change(folders, to: settings) != .unchanged, "turned on: written, deployed again")
        #expect(try ShapeCodeAdapter.writePatches(settings, pack: folders.pack, user: folders.user) == .unchanged,
                "the same setting again: nothing to deploy")
        for schema in ["rime_ice", "double_pinyin_mspy"] {
            #expect(try deployed(schema, folders).contains("lua_filter@*aux_code"), "on: \(schema)'s filters")
            let session = try session(schema)
            #expect(list("yu`" + on.fish, in: session).first == "鱼", "\(on.table) in \(schema)")
            let ren = list("ni`ren", in: session)
            #expect(ren != ["你", "倪", "伲"], "\(schema): ni`ren → \(ren)")
        }

        if let other = shipped.first(where: { $0.fish != on.fish }) {
            ShapeCodeAdapter.setShapeCode(other.table, in: &settings)
            #expect(try change(folders, to: settings) != .unchanged, "another table: written, deployed again")
            for schema in ["rime_ice", "double_pinyin_mspy"] {
                let session = try session(schema)
                #expect(list("yu`" + other.fish, in: session).first == "鱼", "\(other.table) in \(schema)")
                #expect(list("yu`" + on.fish, in: session).first != "鱼", "\(schema): \(on.table)'s code no longer applies")
            }
        }

        ShapeCodeAdapter.setShapeCode(nil, in: &settings)
        #expect(try change(folders, to: settings) != .unchanged, "turned off: written, deployed again")
        #expect(try ShapeCodeAdapter.writePatches(settings, pack: folders.pack, user: folders.user) == .unchanged)
        try isAsToday(folders, "off again")
    }

    static func isAsToday(_ folders: Folders, _ when: String) throws {
        for schema in ["rime_ice", "double_pinyin_mspy"] {
            let text = try deployed(schema, folders)
            #expect(!text.contains("lua_filter@*aux_code") && text.contains("lua_filter@*search@radical_pinyin"),
                    "\(when): \(schema)")
            let session = try session(schema)
            #expect(list("ni`ren", in: session) == ["你", "倪", "伲"], "\(when): \(schema)")
            let grave = list("yu`", in: session), yu = list("yu", in: session)
            #expect(isUnchanged(grave, from: yu), "\(when): \(schema): \(grave.suffix(10)), \(yu.suffix(10))")
        }
        let session = try session("double_pinyin_mspy")
        let host = host(session, config(nil, scheme: .microsoft))
        host.type("`")
        #expect(host.document == nothingComposedGrave && session.rawInput.isEmpty, "\(when): \(host.document)")
        host.type("ni`ren")
        host.press(FakeHost.space)
        #expect(host.document == nothingComposedGrave + "你", "\(when): \(host.document)")
    }

    static func zhuyinScenario(_ root: URL) throws {
        let folders = try prepare(root)
        for name in PinyinScheme.zhuyinData { try? FileManager.default.removeItem(at: folders.pack.appendingPathComponent(name)) }
        try folders.store.linkData(.chinesePinyin, from: zhuyin, names: PinyinScheme.zhuyinData)
        var settings = config(nil, scheme: .zhuyin, characters: .taiwan)
        try start(folders, settings)
        let keys = ["su3cl3", "ji3", "u", "su3"]
        let before = try keys.map { list($0, in: try session("bopomofo")) }
        #expect(before[0].contains("你好"))

        ShapeCodeAdapter.setShapeCode(try #require(ShapeCodeAdapter.shipped.first), in: &settings)
        try change(folders, to: settings)
        #expect(!(try deployed("bopomofo", folders)).contains("lua_filter@*aux_code"), "no shape codes in Zhuyin's schema")
        let session = try session("bopomofo")
        #expect(keys.map { list($0, in: session) } == before, "Zhuyin's candidates as they were")
    }
}

@Suite(.serialized, .enabled(if: ShapeCodeRime.worker != nil))
struct ShapeCodeRimeAcceptanceWorker {
    @Test func runScenario() throws {
        let scenario = try #require(ShapeCodeRime.worker)
        let root = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment[ShapeCodeRime.rootKey]))
        try ShapeCodeRime.scenario(scenario, root: root)
        print("SHAPE_CODE_WORKER_FINISHED:\(scenario)")
    }
}

@Suite(.serialized, .enabled(if: ShapeCodeRime.worker == nil),
       .enabled(if: ShapeCodeRime.dataAvailable || RimeFixture.dataRequired,
                "needs rime-ice's data and the shape-code Lua and tables (make deps)"))
struct ShapeCodeRimeAcceptanceTests {
    @Test func everyTableShippedHasACase() {
        #expect(Set(ShapeCodeAdapter.shipped).isSubset(of: Set(tableCases.map(\.table))), "\(ShapeCodeAdapter.shipped)")
        #expect(!ShapeCodeAdapter.shipped.isEmpty)
    }

    @Test(arguments: ShapeCodeAdapter.shipped)
    func eachTableFiltersInMicrosoftShuangpinAndFullPinyin(_ table: String) throws {
        try ShapeCodeRime.run("table:" + table)
    }

    @Test func offIsTodaysAndEachChangeTakesEffect() throws {
        try ShapeCodeRime.run("on-and-off")
    }

    @Test(.enabled(if: ShapeCodeRime.zhuyinAvailable || RimeFixture.dataRequired, "needs the Zhuyin and OpenCC data (make deps)"))
    func zhuyinIsUnaffected() throws {
        try ShapeCodeRime.run("zhuyin")
    }
}
