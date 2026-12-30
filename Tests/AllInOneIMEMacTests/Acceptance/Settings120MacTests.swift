import AllInOneIMECore
import Foundation
import Testing

@Suite(.serialized)
struct Settings120MacTests {
    typealias Ask = Settings120Child.Ask
    typealias Found = Settings120Child.Found

    static let interfaces = ["en", "zh"]

    static let sidebar = ["common", "ai", "commands", "privacy", "general"]
    static let parents = ["inputs": "common", "candidates": "common", "autocomplete": "common", "voice": "common", "clipboard": "common",
                          "language": "common", "words": "language", "connection": "ai", "aiCommands": "commands", "agent": "commands",
                          "notes": "commands", "scripts": "commands", "updates": "general", "week": "general", "advanced": "general",
                          "about": "general"]
    static let places = sidebar + parents.keys.sorted()
    static let gone = ["more", "inputAndKeys", "suggestions", "interface", "input"]

    static let rows: [String: [String]] = [
        "common": ["magicKey", "candidateLayout", "clipboardHistory", "autocomplete", "voiceInput"],
        "inputs": ["inputLanguages", "switchKey", "translateAsYouType"],
        "candidates": ["keyHints"],
        "language": ["pinyinScheme", "chineseCharacters", "fuzzyPinyin", "textReplacements", "codingLanguage"],
        "words": ["personalDictionaries", "englishWords", "removedCandidates"],
        "ai": ["provider"],
        "connection": ["model", "apiKey", "awsProfile", "baseURL", "testConnection", "mcpServers"],
        "commands": ["customCommands", "agent", "notes", "plugins"],
        "scripts": ["suggestions", "suggestionsInsert", "appInserts", "scriptExtensions", "extensionSources"],
        "aiCommands": ["aiCommands", "improveTranslates", "jargonList", "outputLanguages", "questionContinueIn", "rememberQuestions"],
        "privacy": ["hideSensitive", "wordsToHide", "appsWithoutAI", "pageContext", "learnEnglishWords", "learned"],
        "general": ["menuBarIcon", "interfaceLanguage", "iCloudSync", "troubleshoot", "reportIssue"],
        "updates": ["updates", "installID"],
        "advanced": ["actionKey", "typeOut", "useSelection", "previousAppSettings", "configFile", "rimeFolder"],
    ]
    static let hiddenAtDefault: Set<String> = ["textReplacements", "suggestionsInsert", "appInserts"]
    static let absentFromAFreshInstall: Set<String> = ["model", "apiKey", "awsProfile", "baseURL", "mcpServers", "improveTranslates", "jargonList",
                                                       "useSelection", "previousAppSettings"]

    static let place: [String: String] = {
        var place: [String: String] = [:]
        for (page, rows) in rows {
            for row in rows { place[row] = page }
        }
        return place
    }()

    static let shownWith: [String: Settings120Child.Variant] = [
        "model": .keyed, "apiKey": .keyed, "baseURL": .keyed, "awsProfile": .bedrock, "jargonList": .jargon,
        "useSelection": .selectionOff, "previousAppSettings": .previous, "improveTranslates": .improveOn,
        "mcpServers": .cli,
    ]

    @Test func settingsOpenOnCommonAndTheSidebarListsTheFivePages() throws {
        let report = try Settings120Child.run([Ask(.fresh, "en", "facts")])
        #expect(report.value("FIRST") == "common", "Settings opens on \(report.value("FIRST") ?? "nothing"): \(report)")
        #expect(report.value("SIDEBAR") == Self.sidebar.joined(separator: ","), "\(report)")
        #expect(report.value("PAGES").map { Set($0.split(separator: ",").map(String.init)) } == Set(Self.places), "\(report)")
        for page in Self.places {
            #expect(report.value("CASE", page) == "1", "no page \(page): \(report)")
        }
        for gone in Self.gone {
            #expect(report.value("CASE", gone) == "0", "\(gone) is still a page: \(report)")
        }
        for page in Self.sidebar {
            #expect(report.value("PARENT", page) == "none", "\(page)'s parent: \(report.value("PARENT", page) ?? "?"): \(report)")
        }
        for (page, parent) in Self.parents {
            #expect(report.value("PARENT", page) == parent, "\(page)'s parent: \(report.value("PARENT", page) ?? "?"): \(report)")
        }
    }

    @Test func everyRowLivesInExactlyOnePlace() throws {
        let report = try Settings120Child.run([Ask(.fresh, "en", "facts")])
        let rows = try #require(report.value("SPOTS"), "no rows listed: \(report)").split(separator: ",").map(String.init)
        let added = Set(rows).subtracting(Self.place.keys).sorted(), removed = Set(Self.place.keys).subtracting(rows).sorted()
        #expect(added.isEmpty && removed.isEmpty, "rows added: \(added), removed: \(removed)")
        #expect(rows.count == Set(rows).count, "a row listed twice: \(rows)")
        for row in rows {
            let page = report.value("SPOT", row)
            #expect(page == Self.place[row], "\(row) is on \(page ?? "no page"), not \(Self.place[row] ?? "anywhere")")
            #expect(page.map { Self.places.contains($0) } == true, "\(row) is on \(page ?? "no page"), not a sidebar page or a page inside one")
            let listedBy = report.value("PLACES", row)?.split(separator: ",").map(String.init) ?? []
            #expect(listedBy == [page ?? ""], "\(row) is listed by \(listedBy), not by \(page ?? "its page") alone")
        }
    }

    @Test func aFreshInstallShowsTheTablesCounts() throws {
        let report = try Settings120Child.run([Ask(.fresh, "en", "facts"), Ask(.fresh, "en", "counts")])
        let expected = ["common": 5, "inputs": 3, "candidates": 1, "autocomplete": 0, "voice": 0, "clipboard": 0, "language": 4, "words": 3,
                        "ai": 1, "connection": 1, "commands": 4, "aiCommands": 4, "agent": 0, "notes": 0, "scripts": 3, "privacy": 6,
                        "general": 5, "updates": 2, "week": 0, "advanced": 4, "about": 0]
        for (page, count) in expected {
            #expect(report.count(.fresh, page) == count, "\(page) shows \(report.countText(.fresh, page)), not \(count): \(report)")
        }
        let total = Self.places.compactMap { report.count(.fresh, $0) }.reduce(0, +)
        #expect(total == 46, "the pages show \(total) rows, not 46: \(report)")
        let shown = report.shown(.fresh)
        #expect(shown.count == 46, "a fresh install shows \(shown.count) rows, not 46: \(shown.sorted())")
        for (page, rows) in Self.rows {
            let shownOn = shown.filter { report.value("SPOT", $0) == page }
            let fresh = Set(rows).subtracting(Self.hiddenAtDefault).subtracting(Self.absentFromAFreshInstall)
            #expect(shownOn == fresh, "\(page) shows \(shownOn.sorted()), not \(fresh.sorted())")
        }
    }

    @Test func translateAsYouTypeComesRightAfterTheSwitchKey() throws {
        let report = try Settings120Child.run([Ask(.fresh, "en", "facts")])
        let rows = try #require(report.value("SPOTS"), "no rows listed: \(report)").split(separator: ",").map(String.init)
        let place = try #require(rows.firstIndex(of: "switchKey"), "\(rows)")
        #expect(rows.dropFirst(place + 1).first == "translateAsYouType", "\(rows)")
        let source = try String(contentsOf: Settings120Child.repository.appendingPathComponent("Sources/AllInOneIME/SettingsWindow.swift"), encoding: .utf8)
        #expect(source.range(of: #"\n +switchKeyRow\n +TranslateAsYouTypeRow\("#, options: .regularExpression) != nil, "the page draws it elsewhere")
    }

    @Test(arguments: ["translate as you type", "hold shift", "边打边译", "长按"])
    func theSearchFindsTranslateAsYouTypeFirst(_ query: String) throws {
        let asks = Self.interfaces.map { Ask(.fresh, $0, query) }, report = try Settings120Child.run(asks)
        for ask in asks {
            let found = try #require(report.found(ask), "\(ask) not searched: \(report)")
            #expect(found.first == Found("translateAsYouType", "inputs"), "\(ask): \(found)")
        }
    }

    @Test func advancedShowsUseSelectionAndPreviousSettingsWhenTheyAreThere() throws {
        let variants: [Settings120Child.Variant] = [.fresh, .selectionOff, .previous]
        let report = try Settings120Child.run([Ask(.fresh, "en", "facts")] + variants.map { Ask($0, "en", "counts") })
        for row in ["useSelection", "previousAppSettings"] {
            #expect(report.value("SPOT", row) == "advanced", "\(row) is on \(report.value("SPOT", row) ?? "no page")")
            #expect(!report.shown(.fresh).contains(row), "a fresh install shows \(row)")
        }
        #expect(report.shown(.selectionOff).contains("useSelection"), "useSelection off: no row: \(report)")
        #expect(report.shown(.previous).contains("previousAppSettings"), "an app's previous settings: no row: \(report)")
        for variant in [Settings120Child.Variant.selectionOff, .previous] {
            #expect(report.count(variant, "advanced") == 5, "\(variant.rawValue): Advanced shows \(report.countText(variant, "advanced")): \(report)")
        }
    }

    @Test func theSearchFindsEveryRowWhereItNowLives() throws {
        let rows = Self.place.keys.sorted()
        let asks = Self.interfaces.flatMap { interface in
            rows.map { Ask(Self.shownWith[$0] ?? .fresh, interface, "title:" + $0) }
        }
        let report = try Settings120Child.run(asks)
        for ask in asks {
            let row = String(ask.query.dropFirst("title:".count))
            let found = try #require(report.found(ask), "\(ask) not searched: \(report)")
            #expect(found.contains(Found(row, Self.place[row] ?? "")), "\(ask): \(row) isn't listed on \(Self.place[row] ?? "?"): \(found)")
            for other in found {
                #expect(other.page == Self.place[other.row], "\(ask) lists \(other), not on \(Self.place[other.row] ?? "?")")
            }
        }
    }

    @Test func thePagesAreTitledAsTheSpecSays() throws {
        let titles: [String: (zh: String, en: String)] = [
            "common": ("打字", "Typing"), "ai": ("AI", "AI"), "commands": ("命令", "Commands"), "privacy": ("隐私", "Privacy"),
            "general": ("通用", "General"), "words": ("词库", "Dictionaries"), "aiCommands": ("AI 命令", "AI commands"),
            "agent": ("Agent", "Agent"), "notes": ("笔记", "Notes"), "week": ("本周", "This Week"),
            "connection": ("模型和连接", "Model and Connection"), "updates": ("软件更新", "Software Update"), "advanced": ("高级", "Advanced"),
            "about": ("版本", "Version"),
        ]
        let report = try Settings120Child.run(Self.interfaces.map { Ask(.fresh, $0, "titles") })
        for (page, title) in titles {
            #expect(report.value("TITLE", "zh", page) == title.zh, "\(page) in Chinese: \(report.value("TITLE", "zh", page) ?? "?")")
            #expect(report.value("TITLE", "en", page) == title.en, "\(page) in English: \(report.value("TITLE", "en", page) ?? "?")")
        }
    }

    @Test func everyDoctorBannerLandsOnAPageThereIs() throws {
        let report = try Settings120Child.run([Ask(.fresh, "en", "facts")])
        for area in Doctor.Area.allCases {
            let page = try #require(report.value("AREA", area.rawValue), "\(area.rawValue): no page told: \(report)")
            #expect(Self.sidebar.contains(page), "\(area.rawValue)'s banner is on \(page)")
        }
    }

    @Test func theSchemeAndCharactersShowOnlyWithChinese() throws {
        let rows = ["pinyinScheme", "chineseCharacters"]
        var asks = [Ask(.fresh, "en", "counts"), Ask(.englishOnly, "en", "counts")]
        for variant in [Settings120Child.Variant.fresh, .englishOnly] {
            asks += Self.interfaces.flatMap { interface in rows.map { Ask(variant, interface, "title:" + $0) } }
        }
        let report = try Settings120Child.run(asks)
        for row in rows {
            #expect(report.shown(.fresh).contains(row), "with Chinese, \(row) isn't shown")
            #expect(!report.shown(.englishOnly).contains(row), "with English alone, \(row) is shown")
        }
        #expect(report.count(.fresh, "language") == 4, "\(report)")
        let inputRows = report.shown(.englishOnly).filter { Self.place[$0] == "language" }
        #expect(inputRows == ["codingLanguage"],
                "with English alone, an input's page shows \(report.shown(.englishOnly).sorted())")
        #expect(report.count(.englishOnly, "common") == 5, "with English alone, Typing shows \(report.countText(.englishOnly, "common")): \(report)")
        for ask in asks.dropFirst(2) {
            let row = String(ask.query.dropFirst("title:".count))
            let found = try #require(report.found(ask), "\(ask) not searched: \(report)")
            if ask.variant == .fresh {
                #expect(found.contains(Found(row, "language")), "\(ask): \(found)")
            } else {
                #expect(!found.contains { $0.row == row }, "\(ask): \(found)")
            }
        }
    }
}

enum Settings120Child {
    enum Variant: String, Sendable {
        case fresh, englishOnly, selectionOff, previous, cli, keyed, bedrock, jargon, improveOn, replacementsOff, englishReplacementsOff
    }

    struct Ask: Hashable, CustomStringConvertible, Sendable {
        var variant: Variant
        var interface: String
        var query: String
        init(_ variant: Variant, _ interface: String, _ query: String) { (self.variant, self.interface, self.query) = (variant, interface, query) }
        var argument: String { [variant.rawValue, interface, query].joined(separator: "\t") }
        var description: String { "\(variant.rawValue), interface \(interface): \"\(query)\"" }
    }

    struct Found: Hashable, CustomStringConvertible {
        var row: String
        var page: String
        init(_ row: String, _ page: String) { (self.row, self.page) = (row, page) }
        var description: String { row + " (" + page + ")" }
    }

    struct Report: CustomStringConvertible {
        var values: [String: String]
        var status: Int32
        var output: String
        func value(_ tag: String, _ keys: String...) -> String? { values[([tag] + keys).joined(separator: "\t")] }
        func count(_ variant: Variant, _ page: String) -> Int? { value("COUNT", variant.rawValue, page).flatMap { Int($0) } }
        func countText(_ variant: Variant, _ page: String) -> String { value("COUNT", variant.rawValue, page) ?? "?" }
        func shown(_ variant: Variant) -> Set<String> {
            Set(value("SHOWN", variant.rawValue)?.split(separator: ",").map(String.init) ?? [])
        }
        func found(_ ask: Ask) -> [Found]? {
            value("FOUND", ask.variant.rawValue, ask.interface, ask.query).map { list in
                list.split(separator: ",").compactMap { pair in
                    let parts = pair.split(separator: ":").map(String.init)
                    return parts.count == 2 ? Found(parts[0], parts[1]) : nil
                }
            }
        }
        var description: String { "(the child exited \(status)):\n\(output)" }
    }

    struct Failure: Error, CustomStringConvertible { var description: String }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    static func run(_ asks: [Ask]) throws -> Report {
        let executable = try compiled.get()
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appendingPathComponent("settings120-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }
        let result = try command(executable, asks.map(\.argument), environment: ["CFFIXED_USER_HOME": home.path, "HOME": home.path],
                                 timeout: 60)
        var values: [String: String] = [:]
        for line in result.output.split(separator: "\n") {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard fields.count >= 2, let tag = fields.first, tag == tag.uppercased(), tag != "FAIL" else { continue }
            values[fields.dropLast().joined(separator: "\t")] = fields.last
        }
        if result.status != 0 { throw Failure(description: "the child failed (\(result.status)):\n\(result.output)") }
        return Report(values: values, status: result.status, output: result.output)
    }

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("settings120-child-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `\(dispatch.dropFirst().dropLast())`") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + Settings120Harness.swift).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("settings120")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
            executable: executable,
            timeout: 900)
        guard swift.status == 0 else { throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n\(swift.output)") }
        return executable
    }

    private static func command(_ executable: URL, _ arguments: [String], environment: [String: String] = [:],
                                timeout: TimeInterval) throws -> (status: Int32, output: String) {
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("settings120-\(UUID().uuidString).log")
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
            throw Failure(description: "timed out: \(executable.lastPathComponent) \(arguments.first ?? "")\n"
                          + ((try? String(contentsOf: log, encoding: .utf8)) ?? ""))
        }
        return (process.terminationStatus, (try? String(contentsOf: log, encoding: .utf8)) ?? "")
    }
}
