import AllInOneIMECore
@testable import AllInOneIMEMac
import AllInOneIMETestSupport
import Foundation
import Testing

/// The 0.7.8 audit's H31: something git starts in the background (a credential-cache daemon) inherits its standard
/// output and error and keeps them open after git has exited. `ProcessGitRunner.run` read each pipe to its end, and
/// once git had exited waited up to 5 s for those reads, then returned what they had: nothing, as neither had reached
/// its end. Required: once git has exited, `run` returns within about a second and a half, with what git printed
/// before it exited.
struct GitRunnerPipesAcceptanceTests {
    /// A reader can live as long as a helper holding the pipe open. It should have no bytes left after handoff,
    /// even as more arrive from the helper.
    @Test func takingTheOutputEmptiesBothBuffersAndDiscardsLaterWrites() {
        let captured = ProcessGitRunner.Captured()
        let output = Data("output".utf8), errors = Data("errors".utf8)
        captured.add(output, error: false)
        captured.add(errors, error: true)
        let (out, err) = captured.take()
        #expect(out == output)
        #expect(err == errors)
        expectEmptyAfterMoreWrites(captured)
    }

    @Test func timingOutAlsoEmptiesBothBuffersAndDiscardsLaterWrites() {
        let captured = ProcessGitRunner.Captured()
        captured.add(Data("output".utf8), error: false)
        captured.add(Data("errors".utf8), error: true)
        #expect(throws: ExtensionSourceError.timedOut(0.2)) {
            _ = try ProcessGitRunner.runNow(URL(fileURLWithPath: "/bin/sleep"), ["10"],
                                            directory: FileManager.default.temporaryDirectory,
                                            environment: [:], timeout: 0.2, captured: captured)
        }
        expectEmptyAfterMoreWrites(captured)
    }

    private func expectEmptyAfterMoreWrites(_ captured: ProcessGitRunner.Captured) {
        captured.add(Data("late output".utf8), error: false)
        captured.add(Data("late errors".utf8), error: true)
        let (output, errors) = captured.take()
        #expect(output.isEmpty)
        #expect(errors.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func aBackgroundProcessHoldingGitsPipesNeitherHoldsUpNorEmptiesTheResult() async throws {
        let directory = TestScratch.temporary("git-runner-pipes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let background = directory.appendingPathComponent("background.pid")
        defer {
            // The sleep git left behind.
            if let text = try? String(contentsOf: background, encoding: .utf8),
               let pid = Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)) {
                kill(pid, SIGKILL)
            }
            try? FileManager.default.removeItem(at: directory)
        }
        // A git that starts a daemon in the background (sharing its stdout and stderr), says what it did, and exits.
        let git = directory.appendingPathComponent("git")
        let script = """
            #!/bin/sh
            sleep 30 &
            echo $! > '\(background.path)'
            echo "Already up to date."
            echo "From ssh://git.example.com/team/extensions" >&2
            exit 0
            """
        try Data(script.utf8).write(to: git)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: git.path)
        let runner = ProcessGitRunner(executable: git, environment: ["PATH": "/usr/bin:/bin"], timeout: 20)

        let started = Date()
        let result = try await runner.run(["pull", "--ff-only"], in: directory)
        let took = Date().timeIntervalSince(started)

        #expect(took < 2, "run returned \(String(format: "%.1f", took)) s after it started; git itself exits at once")
        #expect(result.status == 0)
        #expect(result.output == "Already up to date.\n", "output: \(result.output.debugDescription)")
        #expect(result.errors == "From ssh://git.example.com/team/extensions\n", "errors: \(result.errors.debugDescription)")
    }
}
