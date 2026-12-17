import AllInOneIMECore
import Foundation
import Testing

/// Regression tests for Settings search (`SettingsSpot.search`) finding Chinese typing ways (including Quick /
/// Simplified Cangjie) and input languages by their common alternative names across English, Simplified Chinese, and
/// Traditional Chinese interfaces, without breaking "simplified" for Chinese characters.
@Suite(.serialized)
struct SettingsSearchInputAliasesTests {
    static let interfaces = ["en", "zh", "zh-Hant"]

    /// Quick / Simplified Cangjie, in English and Chinese (Simplified & Traditional), plus partial second word while typing.
    static let quickQueries = [
        "simplified cangjie", "Simplified Cangjie", "simplified cang",
        "quick", "sucheng", "jianyi",
        "速成", "簡易", "简易", "簡易倉頡", "简易仓颉", "簡化倉頡", "简化仓颉",
    ]

    /// Other Chinese typing ways and shape codes by their common alternative names.
    static let chineseTypingQueries = [
        "zhuyin", "bopomofo", "注音", "注音符號", "注音符号", "大千", "ㄅㄆㄇ", "ㄅㄆㄇㄈ",
        "shuangpin", "double pinyin", "双拼", "雙拼", "xiaohe", "小鹤", "小鶴", "ziranma", "自然码", "自然碼",
        "wubi", "wubi86", "五笔", "五筆", "五笔字型", "五筆字型",
        "cangjie", "倉頡", "仓颉",
        "full pinyin", "quanpin", "全拼",
    ]

    /// Queries that belong to Chinese characters: "simplified" alone must still rank Chinese characters first, never
    /// pulled below Chinese typing by Simplified Cangjie.
    static let chineseCharacterQueries = [
        "simplified", "simplified chinese", "traditional", "简体", "簡體", "繁体", "繁體",
    ]

    /// Input languages by their native and common alternative names.
    static let inputLanguageQueries = [
        "mandarin", "汉语", "漢語",
        "英语", "英語",
        "french", "français", "francais", "法语", "法文", "法語",
        "korean", "hangul", "한글", "한국어", "韩语", "韩文", "韓語",
        "hindi", "devanagari", "हिन्दी", "हिंदी", "印地语", "印地文", "印地語",
    ]

    @Test func quickAndSimplifiedCangjieLandOnChineseTyping() throws {
        let searches = Self.interfaces.flatMap { interface in
            Self.quickQueries.map { (interface, $0) }
        }
        let report = try SettingsSearchCatalogChild.run(scheme: "full", searches: searches)
        #expect(report.searches.count == searches.count, "\(report)")
        for search in report.searches {
            let first = try #require(search.found.first, "interface \(search.interface): \"\(search.query)\" finds nothing")
            #expect(first.row == "pinyinScheme", "interface \(search.interface): \"\(search.query)\" lands on \(first), not pinyinScheme: \(search.found)")
            #expect(first.page == "common" && first.shown, "\(first)")
        }
    }

    @Test func otherChineseTypingAliasesLandOnChineseTyping() throws {
        let searches = Self.interfaces.flatMap { interface in
            Self.chineseTypingQueries.map { (interface, $0) }
        }
        let report = try SettingsSearchCatalogChild.run(scheme: "full", searches: searches)
        #expect(report.searches.count == searches.count, "\(report)")
        for search in report.searches {
            let first = try #require(search.found.first, "interface \(search.interface): \"\(search.query)\" finds nothing")
            #expect(first.row == "pinyinScheme", "interface \(search.interface): \"\(search.query)\" lands on \(first), not pinyinScheme: \(search.found)")
            #expect(first.page == "common" && first.shown, "\(first)")
        }
    }

    @Test func simplifiedStillRanksChineseCharactersFirst() throws {
        let searches = Self.interfaces.flatMap { interface in
            Self.chineseCharacterQueries.map { (interface, $0) }
        }
        let report = try SettingsSearchCatalogChild.run(scheme: "full", searches: searches)
        #expect(report.searches.count == searches.count, "\(report)")
        for search in report.searches {
            let first = try #require(search.found.first, "interface \(search.interface): \"\(search.query)\" finds nothing")
            #expect(first.row == "chineseCharacters", "interface \(search.interface): \"\(search.query)\" lands on \(first), not chineseCharacters: \(search.found)")
            #expect(first.page == "common" && first.shown, "\(first)")
        }
    }

    @Test func inputLanguageAliasesLandOnInputLanguages() throws {
        let searches = Self.interfaces.flatMap { interface in
            Self.inputLanguageQueries.map { (interface, $0) }
        }
        let report = try SettingsSearchCatalogChild.run(scheme: "full", searches: searches)
        #expect(report.searches.count == searches.count, "\(report)")
        for search in report.searches {
            let first = try #require(search.found.first, "interface \(search.interface): \"\(search.query)\" finds nothing")
            #expect(first.row == "inputLanguages", "interface \(search.interface): \"\(search.query)\" lands on \(first), not inputLanguages: \(search.found)")
            #expect(first.page == "common" && first.shown, "\(first)")
        }
    }

    @Test func traditionalChineseTitlesMatchInZhHantInterface() throws {
        let expected: [(query: String, row: String)] = [
            ("中文輸入方式", "pinyinScheme"),
            ("輸入語言", "inputLanguages"),
        ]
        let report = try SettingsSearchCatalogChild.run(scheme: "full", searches: expected.map { ("zh-Hant", $0.query) })
        #expect(report.searches.count == expected.count, "\(report)")
        for (search, want) in zip(report.searches, expected) {
            let first = try #require(search.found.first, "zh-Hant: \"\(want.query)\" finds nothing")
            #expect(first.row == want.row, "zh-Hant: \"\(want.query)\" lands on \(first), not \(want.row): \(search.found)")
            #expect(first.page == "common" && first.shown, "\(first)")
        }
    }
}

/// Like `TypingPickerSearchChild`, but loads the shipped String Catalogs via `UIText.useCatalog` so non-built-in
/// interface languages such as `zh-Hant` resolve their real translated titles and notes rather than falling back to English.
private enum SettingsSearchCatalogChild {
    static let repository = StringCatalogTests.root
    static let compiled: Result<URL, Error> = Result { try compile() }

    static func run(scheme: String, searches: [(interface: String, query: String)]) throws -> TypingPickerSearchChild.Report {
        let executable = try compiled.get()
        let core = try CoreCheckout.require()
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appendingPathComponent("settings-search-catalog-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }
        let arguments = [scheme] + searches.flatMap { [$0.interface, $0.query] }
        // The child reads the core's catalog from the core's checkout, which it is told (CoreCheckout.variable).
        let environment = ["CFFIXED_USER_HOME": home.path, "HOME": home.path, CoreCheckout.variable: core.path]
        let result = try command(executable, arguments, environment: environment, timeout: 60)
        if result.status != 0 { throw TypingPickerSearchChild.Failure(description: "the child failed (\(result.status)):\n\(result.output)") }
        let found = result.output.split(separator: "\n").filter { $0.hasPrefix("FOUND\t") }.compactMap { line -> TypingPickerSearchChild.Search? in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard fields.count == 5 else { return nil }
            let spots = fields[4].split(separator: ",").compactMap { item -> TypingPickerSearchChild.Spot? in
                let parts = item.split(separator: ":").map(String.init)
                return parts.count == 3 ? TypingPickerSearchChild.Spot(row: parts[0], page: parts[1], shown: parts[2] == "1") : nil
            }
            return TypingPickerSearchChild.Search(interface: fields[2], query: fields[3], found: spots)
        }
        return TypingPickerSearchChild.Report(searches: found, status: result.status, output: result.output)
    }

    private static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent("settings-search-catalog-child-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else {
            throw TypingPickerSearchChild.Failure(description: "main.swift: no `\(dispatch.dropFirst().dropLast())`")
        }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + SettingsSearchCatalogHarness.swift).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("settings-search-catalog")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else {
            throw TypingPickerSearchChild.Failure(description: "compiling Sources/AllInOneIME with the catalog harness:\n\(swift.output)")
        }
        return executable
    }

    private static func command(_ executable: URL, _ arguments: [String], environment: [String: String] = [:],
                                timeout: TimeInterval) throws -> (status: Int32, output: String) {
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("settings-search-catalog-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer {
            try? handle.close()
            try? FileManager.default.removeItem(at: log)
        }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = repository
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.5)
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            throw TypingPickerSearchChild.Failure(description: "timed out: \(executable.lastPathComponent)\n"
                                                  + ((try? String(contentsOf: log, encoding: .utf8)) ?? ""))
        }
        return (process.terminationStatus, (try? String(contentsOf: log, encoding: .utf8)) ?? "")
    }
}

private enum SettingsSearchCatalogHarness {
    static let swift = #"""

// MARK: - SettingsSearchInputAliasesTests' child (in place of main.swift's dispatch)

MainActor.assumeIsolated {
    let home = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? ""
    guard !home.isEmpty, Config.defaultURL.standardizedFileURL.path.hasPrefix(URL(fileURLWithPath: home).standardizedFileURL.path) else {
        print("FAIL the config file isn't in the test's home: \(Config.defaultURL.path)")
        exit(3)
    }
    guard let scheme = arguments.first, arguments.count % 2 == 1 else {
        print("FAIL usage: SCHEME [INTERFACE QUERY]…")
        exit(2)
    }
    var tables: [String: [String: String]] = [:]
    // The core's catalog (in the core's checkout, ALLINONEIME_CORE_DIR), then the app's (the child runs in the repository).
    let core = ProcessInfo.processInfo.environment["ALLINONEIME_CORE_DIR"] ?? ""
    guard !core.isEmpty else {
        print("FAIL ALLINONEIME_CORE_DIR (the core's checkout) isn't set")
        exit(3)
    }
    for url in [URL(fileURLWithPath: core).appendingPathComponent("Resources/Localizable.xcstrings"),
                URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/Localizable.xcstrings")] {
        guard let data = try? Data(contentsOf: url), let catalog = try? StringCatalog.tables(from: data) else {
            print("FAIL could not load String Catalog at \(url.path)")
            exit(3)
        }
        for (language, entries) in catalog {
            tables[language, default: [:]].merge(entries) { _, newer in newer }
        }
    }
    UIText.useCatalog(tables, preferred: ["en"])
    var config = Config.default
    config.setOrder([Language.chinese, .english])
    config.pinyinScheme = PinyinScheme(setting: scheme).setting
    guard config.typedPinyin.rawValue == scheme else {
        print("FAIL the scheme saved is \(config.typedPinyin.rawValue), not \(scheme)")
        exit(3)
    }
    for pair in stride(from: 1, to: arguments.count, by: 2) {
        let interface = arguments[pair], query = arguments[pair + 1]
        config.uiLanguage = interface
        UIText.choice = interface
        let expectedLanguage = interface == "zh" ? "zh-Hans" : interface
        guard UIText.language == expectedLanguage else {
            print("FAIL interface \(interface) resolved to \(UIText.language), expected \(expectedLanguage)")
            exit(3)
        }
        let found = SettingsSpot.search(query, trigger: config.commandTrigger, config: config)
        let rows = found.map { spot in
            spot.rawValue + ":" + spot.page.rawValue + ":" + (spot.isShown(config) && spot.row.isShown(config) ? "1" : "0")
        }
        print("FOUND\t\(scheme)\t\(interface)\t\(query)\t\(rows.joined(separator: ","))")
    }
    fflush(stdout)
}
exit(0)
"""#
}
