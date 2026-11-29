import Foundation
import Testing

// Spec (0.7.6 review item 7, Settings -> AI): "Save and Use" in the API key sheet saves the key, chooses that provider
// as the AI and runs Test Connection. The user must then SEE the result: Settings -> AI shows the connection-test
// row only while collapsed, so after Save and Use the page must be collapsed (not choosing), the provider in use,
// and the test result passed. Offline: key in an in-memory keychain, connection test stubbed, home in a temp folder.
// Compiles all of Sources/AllInOneIME into a child (as Regress076UnreadableConfigPickerTests does).

@Suite(.serialized)
struct SaveAndUseTestResultAcceptanceTests {
    private func report() throws -> [String: String] { try SaveUseChild.report.get() }

    /// Must stay true (guards against over-fixing): the key is saved, the provider chosen, the test run once.
    @Test func saveAndUseSavesTheKeyChoosesTheProviderAndRunsTheTestOnce() throws {
        let report = try report()
        #expect(report["keyStored"] == "true", "\(report)")
        #expect(report["aiAfter"] == "openai", "\(report)")
        #expect(report["tests"] == "1", "\(report)")
        #expect(report["status"]?.contains("stub reply") == true, "\(report)")
    }

    @Test func theChoicesWereOpenBeforeSaveAndUse() throws {
        #expect(try report()["choosingBefore"] == "true")
    }

    @Test func afterSaveAndUseThePageIsCollapsedSoTheTestResultShows() throws {
        let report = try report()
        #expect(report["choosingAfter"] == "false",
                "the page is still choosing: the connection-test row (shown only collapsed) hides the result: \(report)")
    }
}

enum SaveUseChild {
    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let report: Result<[String: String], Error> = Result { try run() }

    struct Failure: Error, CustomStringConvertible { var description: String }

    static let harness = #"""

// MARK: - SaveAndUseTestResultAcceptanceTests' child (in place of main.swift's dispatch)

Platform.current.secrets = .inMemory()
MainActor.assumeIsolated { SettingsModel.looksUpKeys = false }

MainActor.assumeIsolated {
    let home = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? ""
    guard !home.isEmpty, Config.defaultURL.standardizedFileURL.path.hasPrefix(URL(fileURLWithPath: home).standardizedFileURL.path) else {
        print("FAIL the config file isn't in the test's home: \(Config.defaultURL.path)")
        exit(3)
    }
    UIText.choice = "en"
    let url = URL(fileURLWithPath: home).appendingPathComponent("config.json")
    try? #"{"provider": "anthropic"}"#.write(to: url, atomically: true, encoding: .utf8)
    var tests = 0
    SettingsModel.connectionTest = { _, _ in tests += 1; return .passed("stub reply") }
    let model = SettingsModel(configURL: url, persists: true)
    // Settings -> AI with the choices open (Change), where a key sheet for another provider is asked for.
    model.changeAICards { $0.change() }
    print("choosingBefore\t\(model.aiCards.choosing)")
    model.saveKeyAndUse("sk-test-openai-EXAMPLE", for: .openai)
    let deadline = Date().addingTimeInterval(10)
    while model.testStatus == .running || (tests == 0 && Date() < deadline) { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    print("choosingAfter\t\(model.aiCards.choosing)")
    print("aiAfter\t\(model.config.ai.id)")
    print("tests\t\(tests)")
    print("status\t\(model.testStatus)")
    print("keyStored\t\(APIKeys.keychainKey(.openai) != nil)")
    fflush(stdout)
}
exit(0)
"""#

    static func run() throws -> [String: String] {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent("saveuse-child-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let home = fm.temporaryDirectory.appendingPathComponent("saveuse-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: scratch); try? fm.removeItem(at: home) }
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no dispatch line") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + harness).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("saveuse")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else { throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n\(swift.output)") }

        let process = Process()
        let pipe = Pipe()
        process.executableURL = executable
        process.currentDirectoryURL = repository
        process.environment = ProcessInfo.processInfo.environment.merging(["CFFIXED_USER_HOME": home.path, "HOME": home.path]) { $1 }
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let output = String(decoding: data, as: UTF8.self)
        guard process.terminationStatus == 0 else { throw Failure(description: "the child failed (\(process.terminationStatus)):\n\(output.suffix(3000))") }
        var values: [String: String] = [:]
        for line in output.split(separator: "\n") {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            if fields.count == 2 { values[fields[0]] = fields[1] }
        }
        values["output"] = String(output.suffix(1500))
        return values
    }
}
