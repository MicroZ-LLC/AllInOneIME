import AllInOneIMECore
import Foundation
import Testing

@Suite(.serialized)
struct Issue49Tests {
    static let withoutTheSection: [[Language]] = [[.french], [.korean], [.hindi], [.french, .korean], [.korean, .hindi, .french]]
    static let withTheSection: [[Language]] = [[.english], [.chinese], [.chinese, .english], [.english, .chinese], [.french, .english],
                                               [.chinese, .french], [.korean, .chinese]]

    @Test(arguments: withoutTheSection)
    func theEnglishWordsAreNotFoundWhenNoInputShowsThem(_ languages: [Language]) throws {
        let report = try Issue49Child.run(languages)
        #expect(report.searches.count == Issue49Child.searches.count, "the child didn't search every time: \(report)")
        for search in report.searches {
            let searched = "input languages \(Issue49Child.names(languages)), interface \(search.interface): searching \"\(search.query)\""
            #expect(!search.found.contains(.englishWords),
                    "\(searched) lists \"Your English words\", but no input shows that section: \(search.found.map(\.rawValue))")
        }
    }

    @Test(arguments: withTheSection)
    func theEnglishWordsAreFoundWhenAnInputShowsThem(_ languages: [Language]) throws {
        let report = try Issue49Child.run(languages)
        #expect(report.searches.count == Issue49Child.searches.count, "the child didn't search every time: \(report)")
        for search in report.searches {
            let searched = "input languages \(Issue49Child.names(languages)), interface \(search.interface): searching \"\(search.query)\""
            #expect(search.found.contains(.englishWords),
                    "\(searched) doesn't list \"Your English words\", which a chip shows: \(search.found.map(\.rawValue))")
        }
    }
}

enum Issue49Child {
    static let searches: [(interface: String, query: String)] = [
        ("en", "english words"), ("en", "英文词"), ("zh", "english words"), ("zh", "英文词"),
    ]

    struct Search {
        var interface: String
        var query: String
        var found: [Spot]
    }

    struct Spot: RawRepresentable, Hashable {
        var rawValue: String
        static let englishWords = Spot(rawValue: "englishWords")
    }

    struct Report: CustomStringConvertible {
        var searches: [Search]
        var status: Int32
        var output: String
        var description: String { "(the child exited \(status)):\n\(output)" }
    }

    struct Failure: Error, CustomStringConvertible { var description: String }

    static func names(_ languages: [Language]) -> String { languages.map(\.englishName).joined(separator: ", ") }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    static var thirdParty: URL {
        ProcessInfo.processInfo.environment["ALLINONEIME_THIRDPARTY"]
            .flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
            ?? repository.appendingPathComponent("ThirdParty")
    }

    static func run(_ languages: [Language]) throws -> Report {
        let executable = try compiled.get()
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appendingPathComponent("issue49-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }
        let arguments = [languages.map(\.rawValue).joined(separator: ",")] + searches.flatMap { [$0.interface, $0.query] }
        let result = try command(executable, arguments, environment: ["CFFIXED_USER_HOME": home.path, "HOME": home.path], timeout: 60)
        let found = result.output.split(separator: "\n").filter { $0.hasPrefix("FOUND\t") }.compactMap { line -> Search? in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard fields.count == 4 else { return nil }
            return Search(interface: fields[1], query: fields[2],
                          found: fields[3].split(separator: ",").map { Spot(rawValue: String($0)) })
        }
        return Report(searches: found, status: result.status, output: result.output)
    }

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent("issue49-child-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `\(dispatch.dropFirst().dropLast())`") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + Issue49Harness.swift).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("issue49")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
            executable: executable,
            timeout: 900)
        guard swift.status == 0 else { throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n\(swift.output)") }
        return executable
    }

    private static func command(_ executable: URL, _ arguments: [String], environment: [String: String] = [:],
                                timeout: TimeInterval) throws -> (status: Int32, output: String) {
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("issue49-\(UUID().uuidString).log")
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

private enum Issue49Harness {
    static let swift = #"""

// MARK: - Issue #49's child (in place of main.swift's dispatch)

MainActor.assumeIsolated {
    // Never the user's config: the test's home.
    let home = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? ""
    guard !home.isEmpty, Config.defaultURL.standardizedFileURL.path.hasPrefix(URL(fileURLWithPath: home).standardizedFileURL.path) else {
        print("FAIL the config file isn't in the test's home: \(Config.defaultURL.path)")
        exit(3)
    }
    guard let first = arguments.first, arguments.count % 2 == 1 else {
        print("FAIL usage: LANGUAGES [INTERFACE QUERY]…")
        exit(2)
    }
    let languages = first.split(separator: ",").compactMap { Language(rawValue: String($0)) }
    var config = Config.default
    config.setOrder(languages)
    guard config.inputLanguages == languages else {
        print("FAIL the input languages are \(config.inputLanguages), not \(languages)")
        exit(3)
    }
    for pair in stride(from: 1, to: arguments.count, by: 2) {
        let interface = arguments[pair], query = arguments[pair + 1]
        config.uiLanguage = interface
        UIText.choice = interface
        // As the sidebar searches (SettingsWindow: what is typed in its search field, with the window's config).
        let found = SettingsSpot.search(query, trigger: config.commandTrigger, config: config)
        print("FOUND\t\(interface)\t\(query)\t\(found.map(\.rawValue).joined(separator: ","))")
    }
    fflush(stdout)
}
exit(0)
"""#
}
