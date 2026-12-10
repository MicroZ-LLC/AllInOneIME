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
        exec /usr/bin/python3 -c '
        import signal, sys, time
        signal.signal(signal.SIGTERM, signal.SIG_IGN)
        chunk = b"A" * 131072
        for _ in range(40):
            sys.stdout.buffer.write(chunk)
            sys.stdout.buffer.flush()
            time.sleep(0.02)
        '
        """
        try Data(body.utf8).write(to: scriptURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
        let script = try #require(try ScriptCommand.read(body, file: scriptURL, executable: true)?.get())
        var maxStreamedChars = 0
        var caughtTooMuch = false
        do {
            for try await update in CommandRunner.run(script, arguments: [], environment: ["PATH": "/usr/bin:/bin"]) {
                maxStreamedChars = max(maxStreamedChars, update.text.count)
            }
        } catch let err as CommandRunner.RunError {
            if case .tooMuchOutput = err { caughtTooMuch = true }
        }
        #expect(caughtTooMuch)
        #expect(maxStreamedChars <= CommandRunner.maxOutputBytes)
    }
    #endif

    @Test func quickJSToArrayRespectsBudgetAndTimeLimitOnDAGAndProxyLoop() throws {
        let ctx = try #require(QuickJSEngine(memoryLimit: 2 * 1024 * 1024).makeContext() as? QuickJSContext)
        _ = ctx.limitTime(to: 0.05)
        let jsVal = try #require(ctx.evaluate("let a = [1]; for (let i = 0; i < 20; i++) a = [a, a]; a"))
        let start = Date()
        _ = jsVal.toArray()
        let took = Date().timeIntervalSince(start)
        #expect(took < 0.5, "toArray() must bound total nodes and respect clock (took \(took)s)")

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
