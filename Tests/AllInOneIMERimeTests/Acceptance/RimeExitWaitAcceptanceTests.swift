import AllInOneIMECore
import Foundation
import Testing
@testable import AllInOneIMERime
#if canImport(Darwin)
import Darwin
#endif

// The 0.7.8 audit's F2: an exit waits for librime with no limit. `RimeService.endAtExit`, run by exit() (registered
// with atexit, `RimeService.endsAtExit`), takes `startLock` (held through a start on another thread), then waits for the
// learned words' sync and librime's deployment, each for as long as it takes: a librime that stays busy kept the input
// method from ending at all. Required: with `RimeService.exitWaitLimit` set, the process ends within about that long,
// with status 0. In a copy of this test process (exit() ends it), a different step is held up each time.

private enum RimeExitWait {
    static let childKey = "ALLINONEIME_RIME_EXIT_WAIT_CHILD"
    static var child: String? { ProcessInfo.processInfo.environment[childKey] }
    static let exiting = "RIME_EXIT_WAIT_CHILD_EXITING"
    static let limit: TimeInterval = 0.5
    static let rootKey = "ALLINONEIME_RIME_EXIT_WAIT_ROOT"
    static let held = DispatchSemaphore(value: 0)

    // The child alone changes the API table, keeping the original functions to call through to librime.
    static let original = RimeService.shared.api.pointee
    static let creations = Locked(initialState: 0)

    static func block(_ stage: String) -> Never {
        print("BLOCKED_\(stage)")
        fflush(stdout)
        held.signal()
        while true { Thread.sleep(forTimeInterval: 60) }
    }
}

@Suite(.serialized, .enabled(if: RimeExitWait.child == nil))
struct RimeExitWaitAcceptanceTests {
    @Test(.timeLimit(.minutes(2)), arguments: ["start", "sync", "join", "finalize", "trail"])
    func anExitWhileLibrimeStaysBusyEndsTheProcessWithinTheLimit(_ stage: String) throws {
        let text = try runChild(stage)
        #expect(text.contains("BLOCKED_\(stage)"), "the child never reached the stalled step:\n\(text)")
    }

    @Test(.enabled(if: RimeWorker.dataAvailable || RimeWorker.required))
    func sessionCreationIsMeasuredAfterInvalidation() throws {
        let text = try runChild("session")
        let measurements = text.split(separator: "\n").filter { $0.hasPrefix("SESSION_SECONDS ") }
        print(measurements.joined(separator: "\n"))
        try #require(measurements.count == 3, "\(text)")
        let seconds = measurements.compactMap { Double($0.dropFirst("SESSION_SECONDS ".count)) }
        try #require(seconds.count == 3)
        #expect(seconds[0] > 0)
        #expect(seconds[1] > 0)
        #expect(seconds[2] >= 0.05, "the measurement missed a slow create_session after invalidation")
    }

    @Test(.enabled(if: RimeWorker.dataAvailable || RimeWorker.required))
    func prewarmingKeepsTheFirstKeyFromCreatingASessionAfterInvalidation() throws {
        let text = try runChild("prewarm")
        #expect(text.contains("PREWARM_CHECKS_PASSED"), "\(text)")
    }

    private func runChild(_ stage: String) throws -> String {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rime-exit-wait-\(UUID().uuidString)",
                                                                               isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let output = root.appendingPathComponent("output.txt")
        FileManager.default.createFile(atPath: output.path, contents: nil)
        let handle = try FileHandle(forWritingTo: output)
        defer { try? handle.close() }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: try #require(CommandLine.arguments.first))
        // As RimeWorker runs its workers: the test bundle's argument kept, if there is one.
        if let bundle = CommandLine.arguments.firstIndex(of: "--test-bundle-path"), bundle + 1 < CommandLine.arguments.count {
            let path = CommandLine.arguments[bundle + 1]
            process.arguments = ["--test-bundle-path", path, "--filter", "RimeExitWaitChildTests", path, "--testing-library", "swift-testing"]
        } else {
            process.arguments = ["--testing-library", "swift-testing", "--filter", "RimeExitWaitChildTests"]
        }
        var environment = ProcessInfo.processInfo.environment
        environment[RimeExitWait.childKey] = stage
        environment[RimeExitWait.rootKey] = root.path
        process.environment = environment
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        defer { if process.isRunning { kill(process.processIdentifier, SIGKILL) } }
        var text: String { (try? String(contentsOf: output, encoding: .utf8)) ?? "" }

        // The child starts (the test runner, the bundle) and gets to its exit().
        let starting = Date().addingTimeInterval(60)
        while process.isRunning, !text.contains(RimeExitWait.exiting), Date() < starting { Thread.sleep(forTimeInterval: 0.02) }
        try #require(text.contains(RimeExitWait.exiting), "the child got to its exit():\n\(text)")
        let exited = Date()

        // Then it ends within the limit (0.5 s), and some slack; the code as it was waits for the lock forever.
        let ending = exited.addingTimeInterval(5)
        while process.isRunning, Date() < ending { Thread.sleep(forTimeInterval: 0.02) }
        let took = Date().timeIntervalSince(exited)
        if process.isRunning {
            kill(process.processIdentifier, SIGKILL)
            process.waitUntilExit()
            Issue.record("the process hadn't ended 5 s after exit(), with exitWaitLimit = \(RimeExitWait.limit) s:\n\(text)")
            return text
        }
        process.waitUntilExit()
        #expect(took < RimeExitWait.limit + 2.5, "the process ended \(String(format: "%.2f", took)) s after exit()")
        #expect(process.terminationReason == .exit && process.terminationStatus == 0,
                "ended by \(process.terminationReason == .exit ? "exit" : "signal") \(process.terminationStatus):\n\(text)")
        if stage == "session" {
            let name = RimeStartTrail.fileName(pid: process.processIdentifier)
            let trail = try String(contentsOf: root.appendingPathComponent(name), encoding: .utf8)
            #expect(trail.contains("ended at exit"), "the normal exit lost its final record")
        }
        return text
    }
}

@Suite(.serialized, .enabled(if: RimeExitWait.child != nil))
struct RimeExitWaitChildTests {
    @MainActor @Test func exitWithOneStepHeldUp() async throws {
        let stage = try #require(RimeExitWait.child)
        RimeService.exitWaitLimit = RimeExitWait.limit
        let service = RimeService.shared
        if stage != "start" {
            let root = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment[RimeExitWait.rootKey]))
            let needsData = stage == "session" || stage == "prewarm"
            let data = needsData ? RimeFixture.sharedData : root.appendingPathComponent("empty")
            if !needsData { try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true) }
            try service.start(sharedDataDir: data, userDataDir: root.appendingPathComponent("user"), logDir: root)
            try #require(service.waitUntilReady(timeout: 30))
            _ = RimeExitWait.original
        }
        if stage == "prewarm" { try await checkPrewarming(service) } else { try prepare(stage, service) }
        print(RimeExitWait.exiting)
        fflush(stdout)
        exit(0)
    }

    @MainActor private func checkPrewarming(_ service: RimeService) async throws {
        service.api.pointee.create_session = {
            let id = RimeExitWait.original.create_session()
            RimeExitWait.creations.withLock { $0 += 1 }
            return id
        }
        let creations = RimeExitWait.creations
        for stage in ["initial", "sync", "redeploy"] {
            let before = creations.withLock { $0 }
            switch stage {
            case "initial": service.prewarmSession()
            case "sync": try #require(service.syncUserData())
            default: service.redeploy()
            }
            // Give the main queue a chance to prepare the next session as soon as maintenance ends.
            let deadline = Date().addingTimeInterval(15)
            while (!service.isReady || creations.withLock({ $0 }) == before), Date() < deadline {
                try await Task.sleep(for: .milliseconds(20))
            }
            let prepared = creations.withLock { $0 }
            try #require(prepared > before, "no session prepared before the first key (\(stage))")
            let first = try #require(service.makeSession())
            try #require(creations.withLock { $0 } == prepared, "the first key still created a session (\(stage))")
            let second = try #require(service.makeSession())
            try #require(first.isValid && second.isValid && first.id != second.id, "sessions stale or shared (\(stage))")
        }
        print("PREWARM_CHECKS_PASSED")
    }

    private func prepare(_ stage: String, _ service: RimeService) throws {
        let api = service.api
        switch stage {
        case "start":
            _ = RimeService.endsAtExit
            Thread.detachNewThread {
                RimeService.shared.startLock.lock()
                RimeExitWait.block("start")
            }
            try #require(RimeExitWait.held.wait(timeout: .now() + 5) == .success)
        case "sync":
            // Skipping the sync altogether and proceeding to teardown would also exit quickly.
            api.pointee.join_maintenance_thread = { _exit(4) }
            api.pointee.run_task = { task in
                let result = RimeExitWait.original.run_task(task)
                if let task, String(cString: task) == "user_dict_sync" { RimeExitWait.block("sync") }
                return result
            }
            try #require(service.syncUserData())
            try #require(RimeExitWait.held.wait(timeout: .now() + 5) == .success)
            try #require(service.isSyncing)
        case "join":
            api.pointee.join_maintenance_thread = {
                RimeExitWait.original.join_maintenance_thread()
                RimeExitWait.block("join")
            }
        case "finalize":
            api.pointee.finalize = {
                RimeExitWait.original.finalize()
                RimeExitWait.block("finalize")
            }
        case "trail":
            // Stall only the writes *after* finalize, as a disk write might. No app watchdog in this child.
            api.pointee.finalize = {
                RimeExitWait.original.finalize()
                guard let queue = Mirror(reflecting: RimeService.trail).descendant("queue") as? DispatchQueue else { _exit(3) }
                queue.suspend()
                print("BLOCKED_trail")
                fflush(stdout)
            }
        case "session":
            for index in 0..<3 {
                if index > 0 {
                    try #require(service.syncUserData())
                    try #require(service.waitUntilReady(timeout: 10))
                }
                if index == 2 {
                    api.pointee.create_session = {
                        Thread.sleep(forTimeInterval: 0.05)
                        return RimeExitWait.original.create_session()
                    }
                }
                try #require(service.makeSession() != nil)
                print("SESSION_SECONDS \(service.lastSessionDuration)")
            }
        default: Issue.record("unknown child scenario")
        }
    }
}
