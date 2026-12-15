import AllInOneIMECore
import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMERime

/// The first key can be fast even when opening the dictionaries blocked the main thread just before it.
struct RimePrewarmThreadAcceptanceTests {
    private static let scenario = "prewarm-thread"
    private static let original = RimeService.shared.api.pointee
    private static let onMain = Locked<[Bool]>(initialState: [])

    @Test(.enabled(if: RimeWorker.dataAvailable || RimeWorker.required))
    func sessionCreationLeavesTheMainThreadFree() async throws {
        if RimeWorker.scenario == Self.scenario {
            try await checkCreationThreads()
            print("RIME_WORKER_FINISHED:\(Self.scenario)")
            return
        }

        // Only a child may replace the process-wide create_session function.
        let root = TestScratch.temporary("rime-prewarm-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let output = root.appendingPathComponent("output.txt")
        FileManager.default.createFile(atPath: output.path, contents: nil)
        let handle = try FileHandle(forWritingTo: output)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: try #require(CommandLine.arguments.first))
        let filter = "RimePrewarmThreadAcceptanceTests"
        if let bundle = CommandLine.arguments.firstIndex(of: "--test-bundle-path"), bundle + 1 < CommandLine.arguments.count {
            let path = CommandLine.arguments[bundle + 1]
            process.arguments = ["--test-bundle-path", path, "--filter", filter, path, "--testing-library", "swift-testing"]
        } else {
            process.arguments = ["--testing-library", "swift-testing", "--filter", filter]
        }
        var environment = ProcessInfo.processInfo.environment
        environment[RimeWorker.scenarioKey] = Self.scenario
        process.environment = environment
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        try RimeWorker.finish(.init(scenario: Self.scenario, process: process, output: output, handle: handle))
    }

    @MainActor private func checkCreationThreads() async throws {
        _ = try RimeFixture.startup.get()
        let service = RimeService.shared
        _ = Self.original
        service.api.pointee.create_session = {
            let id = RimePrewarmThreadAcceptanceTests.original.create_session()
            RimePrewarmThreadAcceptanceTests.onMain.withLock { $0.append(Thread.isMainThread) }
            return id
        }
        for stage in ["launch", "sync", "redeploy"] {
            let before = Self.onMain.withLock { $0.count }
            switch stage {
            case "launch": service.prewarmSession()
            case "sync": try #require(service.syncUserData())
            default: service.redeploy()
            }
            let deadline = Date().addingTimeInterval(30)
            while (!service.isReady || Self.onMain.withLock({ $0.count }) == before), Date() < deadline {
                try await Task.sleep(for: .milliseconds(20))
            }
            let calls = Self.onMain.withLock { Array($0.dropFirst(before)) }
            #expect(calls == [false], "expected one off-main create_session after \(stage)")
        }
    }
}
