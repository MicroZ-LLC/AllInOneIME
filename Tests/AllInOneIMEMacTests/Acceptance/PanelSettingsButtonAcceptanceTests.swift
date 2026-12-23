import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct PanelSettingsButtonAcceptanceTests {
    @Test func withoutShowsSettingsThereIsNoGearAndTheLayoutIsUnchanged() throws {
        try SettingsButtonChild.run("absent")
    }

    @Test func theGearSitsAtTheRightEndOfTheFooterLine() throws {
        try SettingsButtonChild.run("geometry")
    }

    @Test func theFooterAndDetailNeverOverlapTheGearInAnyLanguage() throws {
        try SettingsButtonChild.run("narrow")
    }

    @Test func theGearIsAMonochromeIconWithoutBorderAndTheDetailDrawsClearOfIt() throws {
        try SettingsButtonChild.run("pixels")
    }

    @Test func hoveringTheGearGivesItABackgroundUntilThePointerLeaves() throws {
        try SettingsButtonChild.run("hover")
    }

    @Test func aClickOnTheGearOpensSettingsAndNothingElse() throws {
        try SettingsButtonChild.run("click")
    }

    @Test func theGearHasATooltipInTheInterfaceLanguage() throws {
        try SettingsButtonChild.run("tooltip")
    }

    @Test func voiceOverFindsOneButtonThatPressesLikeAClick() throws {
        try SettingsButtonChild.run("accessibility")
    }

    @Test func aModelWithoutTheGearAfterOneWithItLeavesNothingBehind() throws {
        try SettingsButtonChild.run("removed")
    }
}

private enum SettingsButtonChild {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static let compiled: Result<URL, Error> = Result { try compile() }

    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }

    static func run(_ scenario: String) throws {
        let executable = try compiled.get()
        let catalog = try CoreCheckout.file("Resources/Localizable.xcstrings").path
        let result = try command(executable, [scenario, catalog], timeout: 60)
        #expect(result.status == 0 && result.output.contains("SETTINGS BUTTON PASS \(scenario)"), "\(result.output.suffix(5000))")
    }

    static func command(_ executable: URL, _ arguments: [String], timeout: TimeInterval) throws -> (status: Int32, output: String) {
        let log = TestScratch.temporary("panel-settings-button-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close(); try? FileManager.default.removeItem(at: log) }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = repository
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
            throw Failure("the settings button child timed out")
        }
        try handle.synchronize()
        return (process.terminationStatus, (try? String(contentsOf: log, encoding: .utf8)) ?? "")
    }

    static func compile() throws -> URL {
        let scratch = TestScratch.temporary("panel-settings-button-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("Main.swift")
        try PanelSettingsButtonProgram.source.write(to: main, atomically: true, encoding: .utf8)
        let sources = ["CandidatePanel.swift", "CandidatePanel+Cells.swift", "CandidatePanel+Chat.swift",
                       "CandidatePanel+ChatSelection.swift", "CandidatePanel+ChatContinue.swift", "CommandIcons.swift",
                       "LiveSettings.swift"]
            .map { repository.appendingPathComponent("Sources/AllInOneIME/" + $0).path }
        let executable = scratch.appendingPathComponent("settings-button")
        let result = try SourceCompiler.compile(repository: repository, sources: sources + [main.path],
            executable: executable, parseAsLibrary: true, timeout: 300)
        guard result.status == 0 else { throw Failure(result.output) }
        return executable
    }
}
