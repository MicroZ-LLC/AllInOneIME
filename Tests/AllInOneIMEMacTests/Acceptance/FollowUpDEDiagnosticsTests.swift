import AllInOneIMEMac
import AllInOneIMETestSupport
import Foundation
import Testing

// Follow-up D/E of 0.7.8's review, the diagnostics' findings (E5, E6), each reproduced before it is fixed.

/// E5: the input method's watch (`StallWatch.standard`: slow from a quarter second, a stall from 1 s) with the input
/// method's ticks (HangLog's, an eighth of a second apart). A wait answered past the limit is a stall whether or not a
/// tick came between the limit and the answer: classified by how long it took, never as slow.
struct FollowUpDEStallClassificationTests {
    /// The main thread answers 1.02 s after the ping, past the 1 s limit, before the tick that would have told the stall
    /// (due at 1 s, late by its timer's leeway: the last one came at 0.875 s): what is told is a stall of 1.02 s (its
    /// end, or the stall itself), not "slow".
    @Test func aWaitPastTheLimitAnsweredBeforeTheNextTickIsAStallNotSlow() {
        var watch = StallWatch.standard
        #expect(watch.tick(now: 0) == (true, nil))
        for step in 1...7 {
            let now = Double(step) * 0.125
            #expect(watch.tick(now: now) == (false, nil), "told at \(now) s, under the limit")
        }
        let event = watch.answered(now: 1.02)
        switch event {
        case let .recovered(seconds)?, let .stalled(seconds)?:
            #expect(abs(seconds - 1.02) < 0.001, "the stall told with \(seconds) s, not the 1.02 s it lasted")
        default:
            Issue.record("a 1.02 s wait (the limit is 1 s) ending between ticks was told as \(String(describing: event)), not as a stall")
        }
    }

    /// The same on a busy Mac, its ticks a quarter second apart and the one after 0.95 s not in yet: a wait answered
    /// after 1.15 s is a stall, not slow.
    @Test func aWaitPastTheLimitIsAStallWhereverTheTicksFall() {
        var watch = StallWatch.standard
        #expect(watch.tick(now: 0) == (true, nil))
        for now in [0.2, 0.45, 0.7, 0.95] {
            #expect(watch.tick(now: now) == (false, nil), "told at \(now) s, under the limit")
        }
        let event = watch.answered(now: 1.15)
        switch event {
        case let .recovered(seconds)?, let .stalled(seconds)?:
            #expect(abs(seconds - 1.15) < 0.001, "the stall told with \(seconds) s, not the 1.15 s it lasted")
        default:
            Issue.record("a 1.15 s wait ending between ticks was told as \(String(describing: event)), not as a stall")
        }
    }

    /// The control (passes today, and must after the fix): a wait under the limit is still slow, and a wait told as a
    /// stall at a tick still ends as recovered.
    @Test func aWaitUnderTheLimitIsStillSlowAndATickToldStallStillRecovers() {
        var watch = StallWatch.standard
        _ = watch.tick(now: 0)
        #expect(watch.answered(now: 0.95) == .slow(seconds: 0.95))
        _ = watch.tick(now: 1)
        #expect(watch.tick(now: 2) == (false, .stalled(seconds: 1)))
        #expect(watch.answered(now: 2.5) == .recovered(seconds: 1.5))
    }
}

/// E6: a complete crash report of the input method's, already in DiagnosticReports when the input method starts (the
/// crash before this launch, its report written by then), is in `RecentProblems` at once, so a `@reportissue` right
/// after the launch tells it. The child is HangLog.swift itself with a few lines of the test's, in a home of its own (its
/// own DiagnosticReports folder): nothing of the Mac's is read.
struct FollowUpDECrashReportTests {
    @Test func aCompleteCrashReportPresentAtLaunchReachesRecentProblemsAtOnce() async throws {
        let report = try await FollowUpDEHangLogChild.run()
        #expect(report["written"] == "true", "the child couldn't write its report: \(report)")
        let seen = try #require(report["seenAfter"].flatMap(Double.init),
                                "the crash report present at launch never reached RecentProblems within 10 s: \(report)")
        #expect(seen < 3, "the complete report present at launch reached RecentProblems only after \(seen) s (an immediate @reportissue misses it): \(report)")
        #expect(report["name"] == "EXC_BAD_ACCESS:SIGSEGV", "\(report)")
        #expect(report["crashes"] == "1", "\(report)")
        #expect(report["lines"]?.hasPrefix("Recent problems (24 h): 1 crash") == true, "what @reportissue tells: \(report)")
    }
}

/// HangLog.swift compiled with a `main` of the test's (`program`): it writes a complete crash report into its own
/// DiagnosticReports, modified two minutes before it starts HangLog, then looks at `RecentProblems` every 50 ms for 10 s.
/// Told back as "REPORT key=value" lines.
enum FollowUpDEHangLogChild {
    struct Failure: Error, CustomStringConvertible { var description: String }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    static func run() async throws -> [String: String] {
        let executable = try compiled.get()
        let home = TestScratch.temporary("followupde-hang-home-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let output = TestScratch.temporary("followupde-hang-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: output.path, contents: nil)
        let handle = try FileHandle(forWritingTo: output)
        defer {
            try? handle.close()
            try? FileManager.default.removeItem(at: output)
        }
        let process = Process()
        process.executableURL = executable
        process.environment = ProcessInfo.processInfo.environment.merging([
            "CFFIXED_USER_HOME": home.path, "HOME": home.path,
            "AWS_CONFIG_FILE": "/nonexistent", "AWS_SHARED_CREDENTIALS_FILE": "/nonexistent",
        ]) { $1 }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(60)
        while process.isRunning, Date() < deadline { try await Task.sleep(for: .milliseconds(50)) }
        if process.isRunning {
            process.terminate()
            try await Task.sleep(for: .milliseconds(500))
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
        try handle.synchronize()
        let said = (try? String(contentsOf: output, encoding: .utf8)) ?? ""
        guard !process.isRunning, process.terminationStatus == 0 else {
            throw Failure(description: "the child failed (\(process.terminationStatus)):\n\(said)")
        }
        var report: [String: String] = [:]
        for line in said.split(separator: "\n") where line.hasPrefix("REPORT ") {
            let pair = line.dropFirst("REPORT ".count)
            guard let equals = pair.firstIndex(of: "=") else { continue }
            report[String(pair[..<equals])] = String(pair[pair.index(after: equals)...])
        }
        guard !report.isEmpty else { throw Failure(description: "the child reported nothing:\n\(said)") }
        return report
    }

    static func compile() throws -> URL {
        let scratch = TestScratch.temporary("followupde-hang-child-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("Main.swift")
        try program.write(to: main, atomically: true, encoding: .utf8)
        let hangLog = repository.appendingPathComponent("Sources/AllInOneIME/HangLog.swift").path
        let executable = scratch.appendingPathComponent("followupde-hang")
        let swiftc = try SourceCompiler.compile(repository: repository, sources: [hangLog, main.path], executable: executable,
                                                parseAsLibrary: true, timeout: 600)
        guard swiftc.status == 0 else { throw Failure(description: "compiling the child:\n\(swiftc.output)") }
        return executable
    }

    static let program = #"""
    import AllInOneIMECore
    import AllInOneIMEMac
    import Foundation
    import os

    /// HangLog's log (the input method's is InputController.swift's): a subsystem of the test's.
    let log = Logger(subsystem: "com.example.allinoneime.followupde.hanglog", category: "hang")

    func say(_ key: String, _ value: Any) {
        print("REPORT \(key)=\(value)")
        fflush(stdout)
    }

    @main enum FollowUpDEHangLogMain {
        static func main() {
            let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DiagnosticReports")
            // Never the Mac's own: the child's home is the test's.
            guard let home = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"], folder.path.hasPrefix(home + "/") else {
                print("FAIL not the test's home: \(folder.path)")
                exit(4)
            }
            let crashed = Date().addingTimeInterval(-120)
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SS Z"
                let names = DateFormatter()
                names.locale = Locale(identifier: "en_US_POSIX")
                names.dateFormat = "yyyy-MM-dd-HHmmss"
                let header = "{\"bug_type\":\"309\",\"timestamp\":\"\(formatter.string(from: crashed))\",\"name\":\"AllInOneIME\"}\n"
                let body = """
                    {"exception":{"type":"EXC_BAD_ACCESS","signal":"SIGSEGV"},"faultingThread":0,\
                    "threads":[{"frames":[{"imageIndex":0,"symbol":"KeyGuard.answer(_:generation:)","symbolLocation":12}]}],\
                    "usedImages":[{"name":"AllInOneIME"}]}
                    """
                let file = folder.appendingPathComponent("AllInOneIME-\(names.string(from: crashed)).ips")
                try (header + body).write(to: file, atomically: true, encoding: .utf8)
                // Written by macOS before this launch: modified then.
                try FileManager.default.setAttributes([.modificationDate: crashed], ofItemAtPath: file.path)
                say("written", true)
            } catch {
                say("written", false)
                say("error", String(describing: error))
                exit(0)
            }
            let started = Date()
            let watchdog = HangLog.start()
            var seen: TimeInterval?
            while seen == nil, Date().timeIntervalSince(started) < 10 {
                RunLoop.main.run(until: Date().addingTimeInterval(0.05))
                if RecentProblems.shared.withLock({ $0.problems.contains { $0.kind == .crash } }) {
                    seen = Date().timeIntervalSince(started)
                }
            }
            say("seenAfter", seen.map { String(format: "%.2f", $0) } ?? "none")
            let problems = RecentProblems.shared.withLock { $0 }
            let crashes = problems.problems.filter { $0.kind == .crash }
            say("crashes", crashes.count)
            say("name", crashes.last?.name ?? "none")
            say("lines", problems.lines(now: Date()).joined(separator: " | "))
            withExtendedLifetime(watchdog) {}
            exit(0)
        }
    }
    """#
}
