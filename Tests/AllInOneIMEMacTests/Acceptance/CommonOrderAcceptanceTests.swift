import AllInOneIMECore
import AllInOneIMETestSupport
import Foundation
import Testing

// Common's order (owner, 2026-11-29/30). The acceptance tests, written from the owner's words and the integrator's
// contract by an author other than the implementation's (whose changes don't edit them).
//
// The owner fixed the Common page's order on 2026-11-29/30, for this and every later version: its FIRST section is the
// request field ("Say what to change"), its SECOND the Magic key (the command trigger, `~` or `@` etc.), then Typing,
// Commands and features, Clipboard history and Autocomplete. "A later reorganisation must fail a test."
//
// The contract: `enum CommonSection: CaseIterable { case request, magicKey, input, commands, clipboard, autocomplete }`
// (in any order) and `SettingsPage.commonSections: [CommonSection]`, the order the Common page draws its sections; the
// view draws Common by iterating that list. `SettingsSpot.magicKey` was there before (the settings search finds it).
//
// Seen here:
//   1. `commonSections` is `request` first and `magicKey` second, then `input`, `commands`, `clipboard` and
//      `autocomplete`, and lists every `CommonSection` exactly once; the Common page is drawn from that list (a
//      `ForEach` over it in the input method's sources), so a page that draws its sections in another order fails too.
//   2. The settings search, as the sidebar searches, finds the magic key's row first for "magic key" (the English
//      interface) and "魔法键" (the Chinese one), with `@` or `~` as the trigger, and that row is on the Common page.
//   3. The config key is unchanged: `commandTrigger`, every symbol it can be (`Config.commandTriggers`) written and read
//      back, a file that names it read as it says.
// Not seen here: the window as drawn (where the sections' titles, the field and the picker sit on screen), and what
// each section holds.
//
// As Settings120MacTests does it, the input method's sources (an executable target, which can't be imported) are
// compiled into a child process with main.swift's dispatch replaced: the child prints the sections' order, the
// magic key row's page and what the search finds. Its home is a folder of the test's: nothing reads the user's config.
// Until the contract's `CommonSection` and `commonSections` are there, that compile fails, and so do tests 1 and 2.

@Suite(.serialized)
struct CommonOrderAcceptanceTests {
    /// "section 0 is the request field, section 1 the Magic key": the first two of `commonSections`, and every section
    /// of the page there exactly once (none left out, none drawn twice).
    @Test func theRequestFieldIsFirstAndTheMagicKeySecond() throws {
        let report = try CommonOrderChild.report.get()
        let sections = try #require(report["SECTIONS"], "the child didn't list Common's sections").split(separator: ",").map(String.init)
        let cases = try #require(report["CASES"], "the child didn't list CommonSection's cases").split(separator: ",").map(String.init)
        #expect(cases.contains("request"), "CommonSection has no request: \(cases)")
        #expect(cases.contains("magicKey"), "CommonSection has no magicKey: \(cases)")
        try #require(sections.count >= 2, "commonSections has fewer than two sections: \(sections)")
        #expect(sections[0] == "request", "Common's first section is \(sections[0]), not the request field: \(sections)")
        #expect(sections[1] == "magicKey", "Common's second section is \(sections[1]), not the magic key: \(sections)")
        for section in cases {
            let times = sections.filter { $0 == section }.count
            #expect(times == 1, "\(section) is in commonSections \(times) times: \(sections)")
        }
        #expect(sections.count == cases.count, "commonSections \(sections) isn't CommonSection's cases \(cases), each once")
    }

    /// "then input, commands, clipboard, autocomplete": the whole order, fixed for every later version, so a section
    /// moved, added or taken out fails here.
    @Test func theRestFollowInTheirOrder() throws {
        let report = try CommonOrderChild.report.get()
        let sections = try #require(report["SECTIONS"], "the child didn't list Common's sections").split(separator: ",").map(String.init)
        #expect(sections == CommonOrderChild.order, "Common's sections are \(sections), not \(CommonOrderChild.order)")
    }

    /// "The view draws Common by iterating this list": the input method's sources draw the Common page with a `ForEach`
    /// over `commonSections`, so the order the list says is the order on screen.
    @Test func theCommonPageIsDrawnFromThatList() throws {
        let sources = CommonOrderChild.repository.appendingPathComponent("Sources/AllInOneIME")
        let files = try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        let code = try files.map { Self.withoutLineComments(try String(contentsOf: $0, encoding: .utf8)) }.joined(separator: "\n")
        #expect(code.range(of: #"ForEach\([^)]*commonSections"#, options: .regularExpression) != nil,
                "no ForEach over commonSections in Sources/AllInOneIME: the Common page isn't drawn from the list")
    }

    /// The settings search finds the magic key: "magic key" with the interface in English, "魔法键" in Chinese (each
    /// row's title as the interface says it), the trigger `@` or `~`; the row is the first found (its title has the
    /// words), and it lives on the Common page.
    @Test func theSearchFindsTheMagicKeyOnCommon() throws {
        let report = try CommonOrderChild.report.get()
        for (interface, query) in CommonOrderChild.searches {
            for trigger in CommonOrderChild.triggers {
                let key = ["FOUND", interface, trigger, query].joined(separator: "\t")
                let found = try #require(report[key], "\(query) (\(interface), trigger \(trigger)) not searched")
                    .split(separator: ",").map(String.init)
                #expect(found.first == "magicKey", "\"\(query)\" (\(interface), trigger \(trigger)) finds \(found), not the magic key first")
            }
        }
        #expect(report["SPOT_PAGE"] == "common", "the magic key's row is on \(report["SPOT_PAGE"] ?? "no page"), not Common")
        let commonRows = report["COMMON_SPOTS"]?.split(separator: ",").map(String.init) ?? []
        #expect(commonRows.contains("magicKey"), "Common's rows \(commonRows) don't include the magic key")
    }

    /// The config key is unchanged: `commandTrigger`. Every symbol it can be (`~`, `@` and the rest) is written as that
    /// key and read back as it was, through JSON and through the config file; a file that says `"commandTrigger": "~"`
    /// (as an earlier version wrote it) reads as `~`.
    @Test func theCommandTriggerKeyRoundTrips() throws {
        #expect(Config.commandTriggers.contains("~") && Config.commandTriggers.contains("@"), "\(Config.commandTriggers)")
        let folder = TestScratch.temporary("common-order-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for trigger in Config.commandTriggers {
            var config = Config.default
            config.commandTrigger = trigger
            #expect(config.commandTrigger == trigger, "\(trigger) isn't kept when set")
            let data = try JSONEncoder().encode(config)
            let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            if trigger != "@" {
                // @ is the default, which a file may leave out; every other symbol is written under the same key.
                #expect(object["commandTrigger"] as? String == trigger, "\(trigger) isn't written as commandTrigger")
            }
            #expect(try JSONDecoder().decode(Config.self, from: data).commandTrigger == trigger, "\(trigger) isn't read back")
            let file = folder.appendingPathComponent("config-\(trigger.unicodeScalars.first?.value ?? 0).json")
            try config.write(to: file)
            #expect(try Config.load(from: file).commandTrigger == trigger, "\(trigger) isn't read back from the config file")
        }
        let written = Data(#"{"commandTrigger": "~"}"#.utf8)
        #expect(try JSONDecoder().decode(Config.self, from: written).commandTrigger == "~", "a file's commandTrigger isn't read")
    }

    /// `source` without its `//` comments (outside string literals): a comment naming the list doesn't draw it.
    static func withoutLineComments(_ source: String) -> String {
        source.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
            var inString = false, escaped = false
            var previous: Character?
            for index in line.indices {
                let char = line[index]
                if inString {
                    if escaped { escaped = false } else if char == "\\" { escaped = true } else if char == "\"" { inString = false }
                } else if char == "\"" {
                    inString = true
                } else if char == "/", previous == "/" {
                    return String(line[..<line.index(before: index)])
                }
                previous = char
            }
            return String(line)
        }.joined(separator: "\n")
    }
}

private enum CommonOrderChild {
    struct Failure: Error, CustomStringConvertible { let description: String }

    /// Common's sections, top to bottom, as the owner fixed them (by case name).
    static let order = ["request", "magicKey", "input", "commands", "clipboard", "autocomplete"]
    /// What is searched, with the interface in that language: the row's title as each says it.
    static let searches: [(interface: String, query: String)] = [("en", "magic key"), ("zh", "魔法键")]
    /// The command triggers searched with ("`~` or `@` etc.").
    static let triggers = ["@", "~"]

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    /// The child's lines, compiled and run once for every test: a tag and its keys (tab-separated) to the value.
    static let report: Result<[String: String], Error> = Result { try run() }

    static func run() throws -> [String: String] {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent("common-order-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: scratch) }
        // The child's home: never the user's config.
        let home = scratch.appendingPathComponent("home", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        let executable = try compile(into: scratch)
        let output = scratch.appendingPathComponent("output.log")
        fm.createFile(atPath: output.path, contents: nil)
        let handle = try FileHandle(forWritingTo: output)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = executable
        process.arguments = searches.flatMap { search in triggers.map { [search.interface, $0, search.query].joined(separator: "\t") } }
        process.currentDirectoryURL = repository
        process.environment = ProcessInfo.processInfo.environment.merging(["CFFIXED_USER_HOME": home.path, "HOME": home.path]) { $1 }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(60)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            throw Failure(description: "the child timed out")
        }
        let lines = try String(contentsOf: output, encoding: .utf8)
        guard process.terminationStatus == 0 else { throw Failure(description: "the child failed:\n\(lines)") }
        var values: [String: String] = [:]
        for line in lines.split(separator: "\n") {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard fields.count >= 2, let tag = fields.first, tag == tag.uppercased(), tag != "FAIL" else { continue }
            values[fields.dropLast().joined(separator: "\t")] = fields.last
        }
        return values
    }

    /// main.swift as written up to its dispatch, then the harness, with the rest of Sources/AllInOneIME.
    static func compile(into scratch: URL) throws -> URL {
        let fm = FileManager.default
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `let arguments = …`") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + harness).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("common-order")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else {
            let errors = Set(swift.output.split(separator: "\n").filter { $0.contains("error:") }).sorted()
            throw Failure(description: "compiling Sources/AllInOneIME with the harness (CommonSection, "
                          + "SettingsPage.commonSections):\n\(errors.joined(separator: "\n"))")
        }
        return executable
    }

    /// What follows main.swift's `let arguments = …` in the child: SECTIONS (`commonSections`, by case name), CASES
    /// (`CommonSection.allCases`), SPOT_PAGE (the magic key row's page), COMMON_SPOTS (Common's rows), and for each
    /// argument (interface, trigger and query, tab-separated) FOUND: the rows the sidebar's search lists, in order.
    static let harness = #"""

// MARK: - CommonOrderAcceptanceTests' child (in place of main.swift's dispatch)

MainActor.assumeIsolated {
    // Never the user's config: the test's home.
    let home = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? ""
    guard !home.isEmpty, Config.defaultURL.standardizedFileURL.path.hasPrefix(URL(fileURLWithPath: home).standardizedFileURL.path) else {
        print("FAIL the config file isn't in the test's home: \(Config.defaultURL.path)")
        exit(3)
    }
    print("SECTIONS\t\(SettingsPage.commonSections.map { "\($0)" }.joined(separator: ","))")
    print("CASES\t\(CommonSection.allCases.map { "\($0)" }.joined(separator: ","))")
    print("SPOT_PAGE\t\(SettingsSpot.magicKey.page.rawValue)")
    print("COMMON_SPOTS\t\(SettingsPage.common.spots.map(\.rawValue).joined(separator: ","))")
    for argument in arguments {
        let parts = argument.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3 else {
            print("FAIL usage: INTERFACE<tab>TRIGGER<tab>QUERY, not \(argument)")
            exit(2)
        }
        let (interface, trigger, query) = (parts[0], parts[1], parts[2])
        // A fresh install's config, Chinese and English as inputs, with this trigger and interface language.
        var config = Config.default
        config.setOrder([Language.chinese, .english])
        config.commandTrigger = trigger
        config.uiLanguage = interface
        UIText.choice = interface
        // As the sidebar searches: what is typed in its field, with the window's config and its trigger.
        let found = SettingsSpot.search(query, trigger: config.commandTrigger, config: config)
        print("FOUND\t\(interface)\t\(trigger)\t\(query)\t\(found.map(\.rawValue).joined(separator: ","))")
    }
    fflush(stdout)
}
exit(0)
"""#
}
