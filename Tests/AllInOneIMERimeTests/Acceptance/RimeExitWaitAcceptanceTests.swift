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
// with status 0. In a copy of this test process (exit() ends it): librime isn't started; another thread takes
// `startLock` and never lets it go, as a start that never ends would.

private enum RimeExitWait {
    static let childKey = "ALLINONEIME_RIME_EXIT_WAIT_CHILD"
    static var child: String? { ProcessInfo.processInfo.environment[childKey] }
    static let exiting = "RIME_EXIT_WAIT_CHILD_EXITING"
    static let limit: TimeInterval = 0.5
}

@Suite(.serialized, .enabled(if: RimeExitWait.child == nil))
struct RimeExitWaitAcceptanceTests {
    @Test(.timeLimit(.minutes(2)))
    func anExitWhileLibrimeStaysBusyEndsTheProcessWithinTheLimit() throws {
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
        environment[RimeExitWait.childKey] = "1"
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
            return
        }
        process.waitUntilExit()
        #expect(took < RimeExitWait.limit + 2.5, "the process ended \(String(format: "%.2f", took)) s after exit()")
        #expect(process.terminationReason == .exit && process.terminationStatus == 0,
                "ended by \(process.terminationReason == .exit ? "exit" : "signal") \(process.terminationStatus):\n\(text)")
    }
}

/// The child: sets the limit, has another thread hold `startLock` for good, and exits.
@Suite(.serialized, .enabled(if: RimeExitWait.child != nil))
struct RimeExitWaitChildTests {
    @Test func exitWhileAStartHoldsTheLock() {
        _ = RimeService.endsAtExit
        RimeService.exitWaitLimit = RimeExitWait.limit
        let held = DispatchSemaphore(value: 0)
        Thread.detachNewThread {
            RimeService.shared.startLock.lock()
            held.signal()
            while true { Thread.sleep(forTimeInterval: 60) }
        }
        held.wait()
        print(RimeExitWait.exiting)
        fflush(stdout)
        exit(0)
    }
}
