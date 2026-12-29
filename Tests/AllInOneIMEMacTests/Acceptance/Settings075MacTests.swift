import AllInOneIMECore
import Foundation
import Testing

@Suite(.serialized)
struct Settings075MacTests {
    typealias Ask = Settings075Child.Ask

    static let interfaces = ["en", "zh"]
    static let aiCommands = ["improveTranslates", "jargonList", "outputLanguages", "questionContinueIn",
                             "rememberQuestions"]
    static let commandsRows = ["customCommands": "commands", "agent": "commands", "notes": "commands", "plugins": "commands",
                               "scriptExtensions": "scripts", "extensionSources": "scripts"]

    @Test func theAICommandsRowsAreOnTheAICommandsPage() throws {
        let report = try Settings075Child.run((Self.aiCommands + Self.commandsRows.keys.sorted()).map { Ask(.plain, "en", "page:" + $0) })
        for row in Self.aiCommands {
            #expect(report.page(row) == "aiCommands", "\(row) is on \(report.page(row) ?? "no page"): \(report)")
        }
        for (row, page) in Self.commandsRows {
            #expect(report.page(row) == page, "\(row) is on \(report.page(row) ?? "no page"): \(report)")
        }
    }

    @Test func theSearchFindsEachMovedRowOnTheAICommandsPage() throws {
        func variant(_ row: String) -> Settings075Child.Variant { row == "improveTranslates" ? .improveOn : .jargon }
        var asks: [Ask] = []
        for interface in Self.interfaces {
            asks += Self.aiCommands.map { Ask(variant($0), interface, "title:" + $0) }
            asks += ["@improve", "@translate", "@question"].map { Ask(.jargon, interface, $0) }
            asks.append(Ask(.improveOn, interface, "@improve"))
        }
        let report = try Settings075Child.run(asks)
        for interface in Self.interfaces {
            for row in Self.aiCommands {
                let found = report.found(Ask(variant(row), interface, "title:" + row))
                #expect(found?.contains(.init(row, "aiCommands")) == true, "\(interface): searching \(row)'s title lists \(found ?? []): \(report)")
            }
            for (command, rows) in [("@improve", ["improveTranslates"]), ("@translate", ["outputLanguages"]),
                                    ("@question", ["questionContinueIn", "rememberQuestions"])] {
                let found = report.found(Ask(command == "@improve" ? .improveOn : .jargon, interface, command))
                for row in rows {
                    #expect(found?.contains(.init(row, "aiCommands")) == true, "\(interface): searching \(command) lists \(found ?? []): \(report)")
                }
            }
        }
    }

    @Test func recentQuestionsAreFoundInOnePlace() throws {
        let queries = ["recent questions", "最近的问题", "title:rememberQuestions"]
        let asks = Self.interfaces.flatMap { interface in queries.map { Ask(.plain, interface, $0) } }
        let report = try Settings075Child.run(asks)
        for ask in asks {
            let found = try #require(report.found(ask), "\(ask) not searched: \(report)")
            #expect(found.contains(.init("rememberQuestions", "aiCommands")), "\(ask): \(found)")
            #expect(found.allSatisfy { $0.page == "aiCommands" }, "\(ask) lists a row on another page: \(found)")
        }
    }

    @Test func theUseSelectionRowIsFoundOnlyWhileItIsOff() throws {
        let queries = ["selected text", "选中", "title:useSelection"]
        var asks: [Ask] = []
        for config in [Settings075Child.Variant.plain, .selectionOff] {
            asks += Self.interfaces.flatMap { interface in queries.map { Ask(config, interface, $0) } }
        }
        let report = try Settings075Child.run(asks)
        for ask in asks {
            let found = try #require(report.found(ask), "\(ask) not searched: \(report)")
            let rows = found.filter { $0.row == "useSelection" }
            if ask.variant == .plain {
                #expect(rows.isEmpty, "\(ask): on, it has no row: \(found)")
            } else {
                #expect(rows == [.init("useSelection", "advanced")], "\(ask): \(found)")
            }
        }
    }

    @Test func theWebSearchRowIsGone() throws {
        let queries = ["@search", "brave", "web search", "网页搜索"]
        let asks = [Ask(.plain, "en", "page:webSearch")] + Self.interfaces.flatMap { interface in queries.map { Ask(.plain, interface, $0) } }
        let report = try Settings075Child.run(asks)
        #expect(report.page("webSearch") == "none", "\(report)")
        for ask in asks.dropFirst() {
            let found = try #require(report.found(ask), "\(ask) not searched: \(report)")
            #expect(!found.contains { $0.row == "webSearch" }, "\(ask): \(found)")
        }
    }
}

enum Settings075Child {
    enum Variant: String, Sendable {
        case plain, jargon, selectionOff, improveOn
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
        var searches: [Ask: [Found]]
        var pages: [String: String]
        var status: Int32
        var output: String
        func found(_ ask: Ask) -> [Found]? { searches[ask] }
        func page(_ row: String) -> String? { pages[row] }
        var description: String { "(the child exited \(status)):\n\(output)" }
    }

    struct Failure: Error, CustomStringConvertible { var description: String }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    static var thirdParty: URL {
        ProcessInfo.processInfo.environment["ALLINONEIME_THIRDPARTY"]
            .flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
            ?? repository.appendingPathComponent("ThirdParty")
    }

    static func run(_ asks: [Ask]) throws -> Report {
        let executable = try compiled.get()
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appendingPathComponent("settings075-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }
        let result = try command(executable, asks.map(\.argument), environment: ["CFFIXED_USER_HOME": home.path, "HOME": home.path],
                                 timeout: 60)
        var searches: [Ask: [Found]] = [:], pages: [String: String] = [:]
        for line in result.output.split(separator: "\n") {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            if fields.first == "FOUND", fields.count == 5, let variant = Variant(rawValue: fields[1]) {
                searches[Ask(variant, fields[2], fields[3])] = fields[4].split(separator: ",").compactMap { pair in
                    let parts = pair.split(separator: ":").map(String.init)
                    return parts.count == 2 ? Found(parts[0], parts[1]) : nil
                }
            } else if fields.first == "PAGE", fields.count == 3 {
                pages[fields[1]] = fields[2]
            }
        }
        if result.status != 0 { throw Failure(description: "the child failed (\(result.status)):\n\(result.output)") }
        return Report(searches: searches, pages: pages, status: result.status, output: result.output)
    }

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("settings075-child-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `\(dispatch.dropFirst().dropLast())`") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + Settings075Harness.swift).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("settings075")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
            executable: executable,
            timeout: 900)
        guard swift.status == 0 else { throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n\(swift.output)") }
        return executable
    }

    private static func command(_ executable: URL, _ arguments: [String], environment: [String: String] = [:],
                                timeout: TimeInterval) throws -> (status: Int32, output: String) {
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("settings075-\(UUID().uuidString).log")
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

private enum Settings075Harness {
    static let swift = #"""

// MARK: - Settings075MacTests' child (in place of main.swift's dispatch)

MainActor.assumeIsolated {
    // Never the user's config: the test's home.
    let home = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? ""
    guard !home.isEmpty, Config.defaultURL.standardizedFileURL.path.hasPrefix(URL(fileURLWithPath: home).standardizedFileURL.path) else {
        print("FAIL the config file isn't in the test's home: \(Config.defaultURL.path)")
        exit(3)
    }
    for argument in arguments {
        let parts = argument.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3 else {
            print("FAIL usage: VARIANT<tab>INTERFACE<tab>QUERY, not \(argument)")
            exit(2)
        }
        let (variant, interface, query) = (parts[0], parts[1], parts[2])
        var config = Config.default
        config.setOrder([Language.chinese, .english])
        switch variant {
        case "plain": break
        case "jargon": config.jargonFile = "~/team-jargon.txt"
        case "selectionOff": config.useSelection = false
        case "improveOn": config.improveTranslates = true
        default:
            print("FAIL no variant \(variant)")
            exit(2)
        }
        config.uiLanguage = interface
        UIText.choice = interface
        if query.hasPrefix("page:") {
            let row = String(query.dropFirst("page:".count))
            print("PAGE\t\(row)\t\(SettingsSpot(rawValue: row)?.page.rawValue ?? "none")")
            continue
        }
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
    fflush(stdout)
}
exit(0)
"""#
}
