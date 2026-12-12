import AllInOneIMEQuickJS
import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// Regression tests for CommandRunner maxOutput capping and QuickJS DAG / Proxy loop bounds.
struct AuditRuntimeLimitsTests {
    #if !os(Windows)
    @Test func commandRunnerCapsOutputAtMaxOutputDuringStopGrace() async throws {
        let dir = TestScratch.temporary("audit-rt-10-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let scriptURL = dir.appendingPathComponent("flood.sh")
        let body = """
        #!/bin/sh
        # @raycast.schemaVersion 1
        # @raycast.title flood
        # @raycast.mode fullOutput
        trap '' TERM
        s="AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
        s="$s$s$s$s$s$s$s$s"
        s="$s$s$s$s$s$s$s$s"
        while true; do
          printf '%s%s%s%s\n' "$s" "$s" "$s" "$s"
          sleep 0.02
        done
        """
        try Data(body.utf8).write(to: scriptURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
        let script = try #require(try ScriptCommand.read(body, file: scriptURL, executable: true)?.get())
        var maxStreamedChars = 0
        var caughtError: CommandRunner.RunError?
        do {
            for try await update in CommandRunner.run(script, arguments: [], environment: ["PATH": "/usr/bin:/bin"]) {
                maxStreamedChars = max(maxStreamedChars, update.text.count)
            }
        } catch let err as CommandRunner.RunError {
            caughtError = err
        }
        #expect(caughtError == .tooMuchOutput)
        #expect(maxStreamedChars <= CommandRunner.maxOutputBytes)
    }

    /// Fake launcher that overflows stdout before `launch(_:)` returns, forcing `stop(.tooMuchOutput)` to run while
    /// `CommandRunner.Run.process` is still nil and verifying that `start` still terminates the process once stored.
    private final class EarlyFloodLauncher: ProcessLauncher, @unchecked Sendable {
        final class HangingProcess: LaunchedProcess, @unchecked Sendable {
            private let lock = NSLock()
            private var _running = true
            private var _terminated = false
            private let stdoutWrite: FileHandle
            private let stderrWrite: FileHandle
            private let onExit: (@Sendable (any LaunchedProcess) -> Void)?
            let terminatedSignal = DispatchSemaphore(value: 0)

            var processIdentifier: Int32 { 4242 }
            var isRunning: Bool { lock.withLock { _running } }
            var treeIsRunning: Bool { isRunning }
            var terminationStatus: Int32 { 15 }
            var wasTerminated: Bool { lock.withLock { _terminated } }

            init(stdoutWrite: FileHandle, stderrWrite: FileHandle, onExit: (@Sendable (any LaunchedProcess) -> Void)?) {
                self.stdoutWrite = stdoutWrite
                self.stderrWrite = stderrWrite
                self.onExit = onExit
            }

            func waitUntilExit() {}

            @discardableResult
            func terminate() -> Bool {
                stop(markTerminated: true)
                return true
            }

            @discardableResult
            func kill() -> Bool {
                stop(markTerminated: true)
                return true
            }

            func forceCleanup() {
                stop(markTerminated: false)
            }

            private func stop(markTerminated: Bool) {
                let first: Bool = lock.withLock {
                    if markTerminated { _terminated = true }
                    guard _running else { return false }
                    _running = false
                    return true
                }
                if markTerminated { terminatedSignal.signal() }
                guard first else { return }
                try? stdoutWrite.close()
                try? stderrWrite.close()
                onExit?(self)
            }
        }

        let launched = Locked<HangingProcess?>(initialState: nil)
        var canLaunch: Bool { true }
        var environment: [String: String] { ["PATH": "/usr/bin:/bin"] }
        var loginEnvironment: [String: String] { environment }
        func isRunnable(_ program: URL) -> Bool { true }

        func launch(_ spec: LaunchSpec) throws -> any LaunchedProcess {
            guard case let .pipe(stdout) = spec.standardOutput,
                  case let .pipe(stderr) = spec.standardError else {
                throw CommandRunner.RunError.notFound("pipe")
            }
            let process = HangingProcess(stdoutWrite: stdout.fileHandleForWriting,
                                         stderrWrite: stderr.fileHandleForWriting,
                                         onExit: spec.onExit)
            launched.withLock { $0 = process }
            // Overflow `maxOutput` (128 bytes) before returning so `capture` calls `stop(.tooMuchOutput)` while
            // `Run.process` is still nil.
            try stdout.fileHandleForWriting.write(contentsOf: Data(repeating: 0x41, count: 256))
            // Give the pipe readabilityHandler time to observe the overflow before `start` stores `self.process`.
            Thread.sleep(forTimeInterval: 0.15)
            return process
        }
    }

    @Test func commandRunnerTerminatesProcessWhenOutputOverflowsBeforeProcessIsStored() async throws {
        let launcher = EarlyFloodLauncher()
        let platform = Platform(processes: launcher)

        let task = Task<CommandRunner.RunError?, Error> {
            try await Platform.$override.withValue(platform) {
                do {
                    _ = try await CommandRunner.output(["/bin/sh", "-c", "true"], stdin: nil, timeout: 10, maxOutput: 128,
                                                       environment: ["PATH": "/usr/bin:/bin"])
                    return nil
                } catch let error as CommandRunner.RunError {
                    return error
                }
            }
        }

        // Wait up to 1.5s for the process to be launched and terminated; clean up if it hung so the test fails fast.
        let deadline = Date().addingTimeInterval(1.5)
        while Date() < deadline {
            if let proc = launcher.launched.withLock({ $0 }), proc.wasTerminated { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        let proc = try #require(launcher.launched.withLock { $0 })
        let terminatedInTime = proc.wasTerminated
        if !terminatedInTime { proc.forceCleanup() }

        let caught = try await task.value
        #expect(terminatedInTime, "process must be terminated when output overflows before start stores process")
        #expect(caught == .tooMuchOutput)
    }
    #endif

    private static func countConvertedNodes(_ value: Any) -> Int {
        if let array = value as? [Any] { return 1 + array.reduce(0) { $0 + countConvertedNodes($1) } }
        if let dict = value as? [String: Any] { return 1 + dict.values.reduce(0) { $0 + countConvertedNodes($1) } }
        return 1
    }

    @Test func quickJSToArrayRespectsBudgetAndTimeLimitOnDAGAndProxyLoop() throws {
        // Use a generous time limit (5s) so the node budget itself (65,536 nodes) — not the clock — bounds conversion.
        let ctx = try #require(QuickJSEngine(memoryLimit: 8 * 1024 * 1024).makeContext() as? QuickJSContext)
        _ = ctx.limitTime(to: 5.0)
        let wideVal = try #require(ctx.evaluate("let w = []; for (let i = 0; i < 70000; i++) w.push(i); w"))
        let wideArray = try #require(wideVal.toArray())
        #expect(wideArray.count == 65_536, "node budget must cap wide arrays at 65,536 elements")

        let dagVal = try #require(ctx.evaluate("let a = [1]; for (let i = 0; i < 17; i++) a = [a, a]; a"))
        let start = Date()
        let dagArray = try #require(dagVal.toArray())
        let took = Date().timeIntervalSince(start)
        let dagNodes = Self.countConvertedNodes(dagArray)
        #expect(dagNodes > 0 && dagNodes <= 65_537, "node budget must bound DAG conversion (got \(dagNodes) nodes)")
        #expect(took < 1.0, "toArray() must finish quickly under node budget (took \(took)s)")

        let ctx2 = try #require(QuickJSEngine(memoryLimit: 2 * 1024 * 1024).makeContext() as? QuickJSContext)
        _ = ctx2.limitTime(to: 0.05)
        let proxy = try #require(ctx2.evaluate("new Proxy({}, { getPrototypeOf() { return new Proxy({}, { getPrototypeOf() { return {}; } }); } })"))
        let selfProxy = try #require(ctx2.evaluate("let p; p = new Proxy({a: 1}, { getPrototypeOf() { return p; } }); p"))
        let start2 = Date()
        _ = proxy.toDictionary()
        let dict = selfProxy.toDictionary()
        #expect(Date().timeIntervalSince(start2) < 0.5)
        #expect(dict?["a"] as? Int == 1)
    }
}
