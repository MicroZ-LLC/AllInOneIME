import Foundation
import Testing
@testable import AllInOneIMERime
#if canImport(Darwin)
import Darwin
#endif

/// A scenario run in a copy of this test process (`RimeWorkerTests`), with a folder of its own: librime starts once per
/// process, so a test that starts it with its own user folder (or shared data) needs a process of its own. The
/// scenarios, by name: `LunarDatabaseTests.scenarios`, `PersonalDictionaryBuildTests.scenarios`, `RedeployTests.scenarios`,
/// `TraditionalChineseRimeTests.scenarios`, `RemovedCandidatesFilterRimeTests.scenarios`,
/// `RemovedDerivedCandidatesRimeTests.scenarios`, `ShuangpinSchemaTests.scenarios`, `ZhuyinSchemaTests.scenarios`,
/// `WubiSchemaTests.scenarios`, `QuickSchemaTests.scenarios`, `CandidateKeysSchemeTests.scenarios`, `DeploymentLogTests.scenarios`,
/// `ShapeCodeRimeTests.scenarios`, `ConcurrentStartRimeTests.scenarios`, `BracketKeysEnglishCandidateRimeTests.scenarios`,
/// `LuaStandInRimeTests.scenarios`, `Audit078ARimeSchemaTests.scenarios`.
enum RimeWorker {
    static let scenarioKey = "ALLINONEIME_RIME_WORKER"
    static let rootKey = "ALLINONEIME_RIME_WORKER_ROOT"
    static var scenario: String? { ProcessInfo.processInfo.environment[scenarioKey] }
    static var dataAvailable: Bool {
        FileManager.default.fileExists(atPath: RimeFixture.sharedData.appendingPathComponent("build/rime_ice.table.bin").path)
    }
    static var required: Bool { RimeFixture.dataRequired }
    static let scenarios = LunarDatabaseTests.scenarios.merging(PersonalDictionaryBuildTests.scenarios) { first, _ in first }
        .merging(RedeployTests.scenarios) { first, _ in first }
        .merging(TraditionalChineseRimeTests.scenarios) { first, _ in first }
        .merging(RemovedCandidatesFilterRimeTests.scenarios) { first, _ in first }
        .merging(RemovedDerivedCandidatesRimeTests.scenarios) { first, _ in first }
        .merging(ShuangpinSchemaTests.scenarios) { first, _ in first }
        .merging(ZhuyinSchemaTests.scenarios) { first, _ in first }
        .merging(WubiSchemaTests.scenarios) { first, _ in first }
        .merging(QuickSchemaTests.scenarios) { first, _ in first }
        .merging(CandidateKeysSchemeTests.scenarios) { first, _ in first }
        .merging(DeploymentLogTests.scenarios) { first, _ in first }
        .merging(ShapeCodeRimeTests.scenarios) { first, _ in first }
        .merging(ConcurrentStartRimeTests.scenarios) { first, _ in first }
        .merging(BracketKeysEnglishCandidateRimeTests.scenarios) { first, _ in first }
        .merging(LuaStandInRimeTests.scenarios) { first, _ in first }
        .merging(Audit078ARimeSchemaTests.scenarios) { first, _ in first }

    /// Runs `scenario` in `root` (made here) and waits for it: it must exit cleanly, having run.
    static func run(_ scenario: String, root: URL) throws {
        try finish(launch(scenario, root: root))
    }

    /// A worker started (`launch`), with what it prints going to `output`.
    struct Launched {
        let scenario: String
        let process: Process
        let output: URL
        let handle: FileHandle
    }

    /// Starts `scenario` in `root` (made here) and returns at once: `finish` waits for it. Several run at once this way.
    static func launch(_ scenario: String, root: URL) throws -> Launched {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let output = root.appendingPathComponent("output.txt")
        FileManager.default.createFile(atPath: output.path, contents: nil)
        let handle = try FileHandle(forWritingTo: output)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: try #require(CommandLine.arguments.first))
        // As PersonalDictionaryRimeAcceptanceTests runs its workers: the test bundle's argument kept, if there is one.
        if let bundle = CommandLine.arguments.firstIndex(of: "--test-bundle-path"), bundle + 1 < CommandLine.arguments.count {
            let path = CommandLine.arguments[bundle + 1]
            process.arguments = ["--test-bundle-path", path, "--filter", "RimeWorkerTests", path, "--testing-library", "swift-testing"]
        } else {
            process.arguments = ["--testing-library", "swift-testing", "--filter", "RimeWorkerTests"]
        }
        var environment = ProcessInfo.processInfo.environment
        environment[scenarioKey] = scenario
        environment[rootKey] = root.path
        process.environment = environment
        process.standardOutput = handle
        process.standardError = handle
        do { try process.run() } catch { try? handle.close(); throw error }
        return Launched(scenario: scenario, process: process, output: output, handle: handle)
    }

    /// Waits for a worker `launch` started: it must exit cleanly, having run.
    static func finish(_ launched: Launched) throws {
        let (scenario, process, output) = (launched.scenario, launched.process, launched.output)
        defer { try? launched.handle.close() }
        let deadline = Date().addingTimeInterval(240)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        process.waitUntilExit()
        let text = (try? String(contentsOf: output, encoding: .utf8)) ?? ""
        try #require(process.terminationReason == .exit && process.terminationStatus == 0, "\(scenario):\n\(text)")
        try #require(text.contains("RIME_WORKER_FINISHED:\(scenario)"), "\(scenario) didn't run:\n\(text)")
    }
}

@Suite(.serialized, .enabled(if: RimeWorker.scenario != nil))
struct RimeWorkerTests {
    @Test func runScenario() throws {
        let scenario = try #require(RimeWorker.scenario)
        let root = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment[RimeWorker.rootKey]))
        let run = try #require(RimeWorker.scenarios[scenario], "unknown scenario \(scenario)")
        try run(root)
        print("RIME_WORKER_FINISHED:\(scenario)")
    }
}
