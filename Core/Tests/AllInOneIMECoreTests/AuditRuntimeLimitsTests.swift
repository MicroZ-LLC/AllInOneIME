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
