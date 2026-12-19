import AllInOneIMETestSupport
import Foundation
import Testing

// Issue #362 (0.7.7), decision (c), the behavioural part (the source reading is Freeze362NotificationTests). Each
// notification a Settings page listens for (`.onReceive(NotificationCenter…)`) is posted from a thread of its own while
// the real Settings window shows each page in turn, in a child compiled from Sources/AllInOneIME with Swift's dynamic
// actor-isolation checks (the SettingsOffMainTests pattern). A subscriber that runs its closure on the posting thread
// runs main-actor code off the main thread: the child stops there. Wanted: it reaches DONE for every notification
// (each subscriber hops to the main thread with `.receive(on:)`) and that none of the models the pages observe
// (`OffMainPublishLog.watch`) is sent off the main thread, nor SwiftUI tells a thread issue (runtime issues, read from the
// child's own log). Closures that only change a view's @State leave nothing to see here: the source reading covers them. `config-changed` is the control that already hops.
@Suite(.serialized)
struct Freeze362NotificationHopTests {
    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    @Test(arguments: ["reopened", "show-page", "focus-key", "became-key", "resigned-key", "became-active"])
    func aNotificationPostedOffTheMainThreadChangesNoViewOffIt(way: String) throws {
        let output = try Self.run(way)
        let lines = output.split(separator: "\n").map(String.init)
        #expect(lines.last == "DONE", "stopped after \(lines.last ?? "nothing") (a subscriber ran off the main thread?):\n\(output)")
        #expect(!lines.contains { $0.hasPrefix("OFFMAIN") || $0.hasPrefix("ISSUE") },
                "a model changed, or SwiftUI told of a thread, off the main thread:\n\(output)")
    }

    /// Controls, passing today: `config-changed` is the one site that hops already (the child's setup works, a posting
    /// thread alone stops nothing); `suggestions` has sites that only change a view's @State or a model that publishes
    /// nothing observable here, so only the source reading (Freeze362NotificationTests) can tell them.
    @Test(arguments: ["config-changed", "suggestions"])
    func aNotificationWhoseSubscribersShowNothingOffTheMainThreadStopsNothing(way: String) throws {
        let lines = try Self.run(way).split(separator: "\n").map(String.init)
        #expect(lines.last == "DONE", "\(lines.suffix(5))")
        #expect(!lines.contains { $0.hasPrefix("OFFMAIN") || $0.hasPrefix("ISSUE") }, "\(lines)")
    }

    static let compiled: Result<URL, Error> = Result { try compile() }

    struct CompileFailure: Error, CustomStringConvertible { let description: String }

    static func run(_ way: String) throws -> String {
        let executable = try compiled.get()
        let fm = FileManager.default
        let home = TestScratch.temporary("freeze362-notification-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }
        let log = home.appendingPathComponent("output.log")
        fm.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = executable
        process.arguments = [way]
        process.currentDirectoryURL = repository
        process.environment = ProcessInfo.processInfo.environment.merging([
            "CFFIXED_USER_HOME": home.path, "HOME": home.path, "AWS_CONFIG_FILE": "/nonexistent",
            "AWS_SHARED_CREDENTIALS_FILE": "/nonexistent", "ALLINONEIME_LOGIN_SHELL_TIMEOUT": "2",
        ]) { $1 }
        process.standardOutput = handle
        process.standardError = FileHandle.nullDevice
        try process.run()
        let deadline = Date().addingTimeInterval(180)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        let said = ((try? String(contentsOf: log, encoding: .utf8)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return said + (process.isRunning ? "\nTIMED OUT" : "")
    }

    /// main.swift up to its dispatch, then the child's; the rest of Sources/AllInOneIME as it is.
    private static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("freeze362-notification-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw CompileFailure(description: "main.swift: no `let arguments = …`") }
        let mainFile = scratch.appendingPathComponent("main.swift"), child = scratch.appendingPathComponent("Freeze362NotificationChild.swift")
        try (String(main[..<cut.upperBound]) + "MainActor.assumeIsolated { Freeze362NotificationChild.run(arguments.first ?? \"\") }\n")
            .write(to: mainFile, atomically: true, encoding: .utf8)
        try Freeze362NotificationChild.source.write(to: child, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("freeze362-notification")
        let swift = try SourceCompiler.compile(repository: repository,
                                               sources: ["-enable-actor-data-race-checks", mainFile.path, child.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else {
            let errors = swift.output.split(separator: "\n").filter { $0.contains("error:") }
            throw CompileFailure(description: errors.isEmpty ? swift.output : errors.joined(separator: "\n"))
        }
        return executable
    }
}
