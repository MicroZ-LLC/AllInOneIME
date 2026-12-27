import AllInOneIMECore
import Foundation
import Testing

@Suite(.serialized)
struct Settings120MacTests {
    typealias Ask = Settings120Child.Ask
    typealias Found = Settings120Child.Found

    static let interfaces = ["en", "zh"]

    static let sidebar = ["common", "ai", "commands", "privacy", "general"]
    static let parents = ["language": "common", "words": "language", "aiCommands": "commands", "agent": "commands",
                          "notes": "commands", "week": "general"]
    static let places = sidebar + parents.keys.sorted()
    static let gone = ["more", "about", "inputAndKeys", "suggestions", "interface", "advanced", "input"]

    static let rows: [String: [String]] = [
        "common": ["magicKey", "actionKey", "inputLanguages", "switchKey", "candidateLayout", "outputLanguages",
                   "clipboardHistory", "autocomplete"],
        "language": ["pinyinScheme", "chineseCharacters", "fuzzyPinyin", "textReplacements", "codingLanguage"],
        "words": ["personalDictionaries", "englishWords", "removedCandidates"],
        "ai": ["provider", "model", "apiKey", "awsProfile", "baseURL", "testConnection"],
        "commands": ["customCommands", "agent", "notes", "plugins", "scriptExtensions", "extensionSources",
                     "suggestions", "suggestionsInsert", "appInserts"],
        "aiCommands": ["aiCommands", "improveTranslates", "jargonList", "questionContinueIn", "rememberQuestions"],
        "privacy": ["hideSensitive", "wordsToHide", "appsWithoutAI", "pageContext", "learnEnglishWords", "learned"],
        "general": ["menuBarIcon", "interfaceLanguage", "keyHints", "iCloudSync", "updates", "installID", "typeOut",
                    "useSelection", "previousAppSettings", "configFile", "rimeFolder", "troubleshoot", "reportIssue"],
    ]
    static let hiddenAtDefault: Set<String> = ["actionKey", "textReplacements", "typeOut", "suggestionsInsert", "appInserts"]
    static let absentFromAFreshInstall: Set<String> = ["model", "apiKey", "awsProfile", "baseURL", "improveTranslates", "jargonList",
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
        let expected = ["common": 7, "language": 4, "words": 3, "ai": 2, "commands": 7, "aiCommands": 3, "privacy": 6,
                        "general": 10, "agent": 0, "notes": 0, "week": 0]
        for (page, count) in expected {
            #expect(report.count(.fresh, page) == count, "\(page) shows \(report.countText(.fresh, page)), not \(count): \(report)")
        }
        let total = Self.places.compactMap { report.count(.fresh, $0) }.reduce(0, +)
        #expect(total == 42, "the pages show \(total) rows, not 42: \(report)")
        let shown = report.shown(.fresh)
        #expect(shown.count == 42, "a fresh install shows \(shown.count) rows, not 42: \(shown.sorted())")
        for (page, rows) in Self.rows {
            let shownOn = shown.filter { report.value("SPOT", $0) == page }
            let fresh = Set(rows).subtracting(Self.hiddenAtDefault).subtracting(Self.absentFromAFreshInstall)
            #expect(shownOn == fresh, "\(page) shows \(shownOn.sorted()), not \(fresh.sorted())")
        }
    }

    @Test func generalShowsUseSelectionAndPreviousSettingsWhenTheyAreThere() throws {
        let variants: [Settings120Child.Variant] = [.fresh, .selectionOff, .previous]
        let report = try Settings120Child.run([Ask(.fresh, "en", "facts")] + variants.map { Ask($0, "en", "counts") })
        for row in ["useSelection", "previousAppSettings"] {
            #expect(report.value("SPOT", row) == "general", "\(row) is on \(report.value("SPOT", row) ?? "no page")")
            #expect(!report.shown(.fresh).contains(row), "a fresh install shows \(row)")
        }
        #expect(report.shown(.selectionOff).contains("useSelection"), "useSelection off: no row: \(report)")
        #expect(report.shown(.previous).contains("previousAppSettings"), "an app's previous settings: no row: \(report)")
        for variant in [Settings120Child.Variant.selectionOff, .previous] {
            #expect(report.count(variant, "general") == 11, "\(variant.rawValue): General shows \(report.countText(variant, "general")): \(report)")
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

    @Test func thePagesAreTitledAsTheIssueSays() throws {
        let titles: [String: (zh: String, en: String)] = [
            "common": ("常用", "Common"), "ai": ("AI", "AI"), "commands": ("命令库", "Commands"), "privacy": ("隐私", "Privacy"),
            "general": ("通用", "General"), "words": ("词库", "Dictionaries"), "aiCommands": ("AI 命令", "AI commands"),
            "agent": ("Agent", "Agent"), "notes": ("笔记", "Notes"), "week": ("本周", "This Week"),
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
        #expect(report.count(.englishOnly, "common") == 7, "with English alone, Common shows \(report.countText(.englishOnly, "common")): \(report)")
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
        case fresh, englishOnly, selectionOff, previous, keyed, bedrock, jargon, improveOn, replacementsOff, englishReplacementsOff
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

private enum Settings120Harness {
    static let swift = #"""

// MARK: - Settings120MacTests' child (in place of main.swift's dispatch)

MainActor.assumeIsolated {
    // Never the user's config: the test's home.
    let home = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? ""
    guard !home.isEmpty, Config.defaultURL.standardizedFileURL.path.hasPrefix(URL(fileURLWithPath: home).standardizedFileURL.path) else {
        print("FAIL the config file isn't in the test's home: \(Config.defaultURL.path)")
        exit(3)
    }
    // The contract's pages by their raw values, and the ones that are gone.
    let named = ["common", "ai", "commands", "privacy", "general", "language", "words", "aiCommands", "agent", "notes", "week"]
    let gone = ["more", "about", "inputAndKeys", "suggestions", "interface", "advanced", "input"]
    let pages = named.compactMap { SettingsPage(rawValue: $0) }
    // Where a row may live: any page there is.
    let places = SettingsPage.allCases
    // Drawn without being searched for: there is such a setting, and it isn't one hidden at its default.
    @MainActor func shown(_ spot: SettingsSpot, _ config: Config) -> Bool { spot.isShown(config) && !spot.isTucked(config) }
    for argument in arguments {
        let parts = argument.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3 else {
            print("FAIL usage: VARIANT<tab>INTERFACE<tab>QUERY, not \(argument)")
            exit(2)
        }
        let (variant, interface, query) = (parts[0], parts[1], parts[2])
        // The fresh install: Chinese and English as inputs, signed in to AllInOneIME Cloud.
        var config = Config.default
        config.setOrder([Language.chinese, .english])
        config.ai = .provider(.hosted)
        switch variant {
        case "fresh": break
        case "englishOnly": config.setOrder([Language.english])
        case "selectionOff": config.useSelection = false
        case "previous": config.appProfiles["com.example.editor"] = AppProfile(typeOut: true)
        case "keyed": config.ai = .provider(.anthropic)
        case "bedrock": config.ai = .provider(.bedrock)
        case "jargon": config.jargonFile = "~/team-jargon.txt"
        case "improveOn": config.improveTranslates = true
        case "replacementsOff": config.textReplacements = false
        case "englishReplacementsOff":
            config.setOrder([Language.english])
            config.textReplacements = false
        default:
            print("FAIL no variant \(variant)")
            exit(2)
        }
        config.uiLanguage = interface
        UIText.choice = interface
        switch query {
        case "facts":
            print("FIRST\t\(SettingsView.firstPage.rawValue)")
            print("SIDEBAR\t\(SettingsPage.sidebar.map(\.rawValue).joined(separator: ","))")
            print("PAGES\t\(SettingsPage.allCases.map(\.rawValue).joined(separator: ","))")
            for name in named + gone {
                print("CASE\t\(name)\t\(SettingsPage(rawValue: name) == nil ? 0 : 1)")
            }
            for page in pages {
                print("PARENT\t\(page.rawValue)\t\(page.parent?.rawValue ?? "none")")
            }
            print("SPOTS\t\(SettingsSpot.allCases.map(\.rawValue).joined(separator: ","))")
            for spot in SettingsSpot.allCases {
                print("SPOT\t\(spot.rawValue)\t\(spot.page.rawValue)")
                print("PLACES\t\(spot.rawValue)\t\(places.filter { $0.spots.contains(spot) }.map(\.rawValue).joined(separator: ","))")
            }
            for area in Doctor.Area.allCases {
                print("AREA\t\(area.rawValue)\t\(SettingsPage.of(area).rawValue)")
            }
        case "counts":
            for page in pages {
                print("COUNT\t\(variant)\t\(page.rawValue)\t\(page.spots.filter { shown($0, config) }.count)")
            }
            print("SHOWN\t\(variant)\t\(SettingsSpot.allCases.filter { shown($0, config) }.map(\.rawValue).joined(separator: ","))")
        case "titles":
            for page in pages {
                print("TITLE\t\(interface)\t\(page.rawValue)\t\(page.title)")
            }
        default:
            // A row's own title, as the interface says it; else what is typed.
            let typed: String
            if query.hasPrefix("title:") {
                guard let spot = SettingsSpot(rawValue: String(query.dropFirst("title:".count))) else {
                    print("FAIL no row \(query)")
                    exit(2)
                }
                typed = spot.title
            } else {
                typed = query
            }
            // As the sidebar searches (SettingsWindow: what is typed in its search field, with the window's config).
            let found = SettingsSpot.search(typed, trigger: config.commandTrigger, config: config)
            print("FOUND\t\(variant)\t\(interface)\t\(query)\t\(found.map { $0.rawValue + ":" + $0.page.rawValue }.joined(separator: ","))")
        }
    }
    fflush(stdout)
}
exit(0)
"""#
}
