import AllInOneIMETestSupport
import Foundation
import Testing

/// The child of HangSuspectsAcceptanceTests: all of Sources/AllInOneIME (an executable target, which can't be imported),
/// main.swift's dispatch (what follows `let arguments = …`) replaced by the child's, and the child's own files
/// (`HangSuspectsChildSources`). Compiled once for the whole suite; each way (`panel`, `settings`, `legend`, `publish`,
/// `watched`) runs once, in a process of its own, in a home of its own (a fresh folder: no config or history of the
/// user's) and defaults emptied before and after it (`run`), with the AWS files pointed at nothing, a keychain in memory
/// and every request answered by a stub on the Mac (the ways that open Settings or the start), and the menu bar panel
/// on the self-test's stand-ins (nothing reaches Notes, EventKit or Claude Code). Its windows are invisible and
/// click-through. The installed input method is never started or opened.
///
/// The child prints one line per check, "key<TAB>pass|fail<TAB>detail", and "DONE" once the way ran to its end.
enum HangSuspectsChild {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    static let panel: Result<[String: String], Error> = Result { try run("panel") }
    static let settings: Result<[String: String], Error> = Result { try run("settings") }
    static let legend: Result<[String: String], Error> = Result { try run("legend") }
    static let publish: Result<[String: String], Error> = Result { try run("publish") }
    static let watched: Result<[String: String], Error> = Result { try run("watched") }

    /// `way`'s report, by its name.
    static func report(_ way: String) -> Result<[String: String], Error>? {
        switch way {
        case "panel": panel
        case "settings": settings
        case "legend": legend
        case "publish": publish
        case "watched": watched
        default: nil
        }
    }

    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    /// `key` passed in `way`'s report; else what it said, what else failed and how its output ended.
    static func expect(_ way: Result<[String: String], Error>, _ key: String) throws {
        let report = try way.get()
        let failed = report.filter { $0.value == "fail" }.keys.sorted().joined(separator: ", ")
        let result = try #require(report[key], "no \(key) in the child's report; its output ends:\n\(report["output"] ?? "")")
        #expect(result == "pass", "\(key): \(report["detail.\(key)"]?.prefix(3000) ?? "") (failed: \(failed))")
    }

    /// The way ran to its end (no crash, no hang, no unknown way).
    static func expectDone(_ way: Result<[String: String], Error>) throws {
        let report = try way.get()
        #expect(report["done"] == "yes", "the child stopped (\(report["status"] ?? "?")); its output ends:\n\(report["output"] ?? "")")
    }

    // MARK: - Compiling

    private static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("hang-suspects-acceptance-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `let arguments = …` line") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + "MainActor.assumeIsolated { HangSuspectsHarness.run(arguments) }\nexit(0)\n")
            .write(to: mainFile, atomically: true, encoding: .utf8)
        var childFiles: [String] = []
        for (name, source) in HangSuspectsChildSources.files {
            let file = scratch.appendingPathComponent(name)
            try source.write(to: file, atomically: true, encoding: .utf8)
            childFiles.append(file.path)
        }
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("hang-suspects-acceptance")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + childFiles + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else {
            let errors = swift.output.split(separator: "\n").filter { $0.contains("error:") }
            throw Failure(description: "compiling Sources/AllInOneIME with the child:\n"
                          + (errors.isEmpty ? swift.output : errors.joined(separator: "\n")))
        }
        return executable
    }

    // MARK: - Running

    /// The child run in `way`, in a home of its own: its checks by key ("detail.<key>" what it saw), "done", "status"
    /// and the end of its output.
    private static func run(_ way: String) throws -> [String: String] {
        let fm = FileManager.default
        let executable = try compiled.get()
        let home = TestScratch.temporary("hang-suspects-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }
        // A file, not a pipe: what the child prints can fill a pipe's buffer.
        let log = TestScratch.temporary("hang-suspects-\(way)-\(UUID().uuidString).log")
        fm.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer {
            try? handle.close()
            try? fm.removeItem(at: log)
        }
        // The fresh home doesn't hold the child's defaults: an executable without a bundle keeps UserDefaults.standard in
        // the domain named after it, in the real user's preferences (cfprefsd doesn't follow CFFIXED_USER_HOME), shared
        // by every run on this Mac. That domain is removed before the run, so nothing an earlier one stored counts (the
        // start seen: Settings instead of the start), and after it, so nothing is left behind; and the start is not seen
        // in the child's arguments (their domain comes first), whatever that domain holds meanwhile.
        let domain = executable.lastPathComponent
        forgetDefaults(of: domain)
        defer { forgetDefaults(of: domain) }
        let process = Process()
        process.executableURL = executable
        process.arguments = [way, "-startSeen", "NO"]
        process.currentDirectoryURL = repository
        process.environment = ProcessInfo.processInfo.environment.merging([
            "CFFIXED_USER_HOME": home.path, "HOME": home.path,
            "AWS_CONFIG_FILE": "/nonexistent", "AWS_SHARED_CREDENTIALS_FILE": "/nonexistent",
            "ALLINONEIME_LOGIN_SHELL_TIMEOUT": "2",
        ]) { $1 }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(180)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        var status = "status \(process.terminationStatus)"
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.5)
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            status = "still running after 180 s"
        } else if process.terminationReason == .uncaughtSignal {
            status = "ended by signal \(process.terminationStatus)"
        }
        try handle.synchronize()
        let output = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        var values: [String: String] = [:]
        for line in output.split(separator: "\n") {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            if fields.count == 3, fields[1] == "pass" || fields[1] == "fail" {
                values[fields[0]] = fields[1]
                values["detail.\(fields[0])"] = fields[2]
            }
        }
        values["done"] = output.split(separator: "\n").contains("DONE") ? "yes" : "no"
        values["status"] = status
        values["output"] = String(output.suffix(4000))
        return values
    }

    /// `domain`'s defaults gone: emptied in cfprefsd (which would otherwise still hand them out) by `defaults delete`,
    /// whose change is in the file by the time it ends (one made by this process, which lives on, was written seconds
    /// later or as it ended, after the file was removed), then that file, left as an empty dictionary, removed from the
    /// real user's preferences.
    private static func forgetDefaults(of domain: String) {
        let defaults = Process()
        defaults.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        defaults.arguments = ["delete", domain]
        defaults.standardOutput = FileHandle.nullDevice
        defaults.standardError = FileHandle.nullDevice  // "Domain … not found" when there is nothing to delete
        if (try? defaults.run()) != nil {
            let deadline = Date().addingTimeInterval(10)
            while defaults.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        }
        guard let user = getpwuid(getuid()) else { return }
        let file = URL(fileURLWithPath: String(cString: user.pointee.pw_dir))
            .appendingPathComponent("Library/Preferences/\(domain).plist")
        try? FileManager.default.removeItem(at: file)
    }
}
