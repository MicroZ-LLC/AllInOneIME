import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct RimeQuitLeavesAcceptanceTests {
    private struct Run {
        let events: [String]
        let seconds: TimeInterval
        let output: String
    }

    private static let built = Result { () throws -> URL in
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rime-quit-leaves-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let main = try InputMenuWritesTests.source("main.swift")
        let quit = try #require(InputMenuWritesTests.body(of: "finishQuit", in: main))
        let answer = try #require(InputMenuWritesTests.body(of: "applicationShouldTerminate", in: main))
        let delegate = "final class IMEAppDelegate: NSObject, NSApplicationDelegate {\n    \(answer)}\n"
        let source = root.appendingPathComponent("Quit.swift")
        try [child, delegate, String(quit)].joined(separator: "\n").write(to: source, atomically: true, encoding: .utf8)
        let executable = root.appendingPathComponent("quit")
        let build = try SourceCompiler.compile(repository: StringCatalogTests.root, sources: [source.path],
                                               executable: executable, parseAsLibrary: true, timeout: 90)
        try #require(build.status == 0, "\(build.output)")
        return executable
    }

    private func quit(_ librime: String) throws -> Run {
        let executable = try Self.built.get()
        let root = executable.deletingLastPathComponent().appendingPathComponent(librime)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let run = try StartChildProcess.run(executable, [root.path, librime], timeout: 30)
        let ended = Date().timeIntervalSince1970
        try #require(run.status == 0, "\(run.output)")
        let lines = run.output.split(separator: "\n").map(String.init)
        let asked = try #require(lines.first { $0.hasPrefix("ASKED_AT ") }.flatMap { Double($0.dropFirst("ASKED_AT ".count)) },
                                 "\(run.output)")
        return Run(events: lines.filter { $0.hasPrefix("QUIT_") }, seconds: ended - asked, output: run.output)
    }

    @Test func theAppAnswersAppKitWhenLibrimeEndedInTime() throws {
        let run = try quit("ends")
        #expect(run.events == ["QUIT_FINALIZED", "QUIT_REPLY true", "QUIT_ATEXIT"], "\(run.output)")
    }

    @Test func theAppAnswersAppKitWhenLibrimeWasNeverStarted() throws {
        let run = try quit("never-started")
        #expect(run.events == ["QUIT_REPLY true", "QUIT_ATEXIT"], "\(run.output)")
    }

    @Test(arguments: ["deploying", "finalizing"])
    func theProcessLeavesAtOnceWithoutExitsCleaningUpWhenLibrimeIsStillAtWork(_ librime: String) throws {
        let run = try quit(librime)
        #expect(run.events == ["QUIT_HELD"], "\(run.output)")
        #expect(run.seconds < 1.8, "left \(run.seconds) s after the quit, with a limit of 0.3 s: only the 2 s stop ended it")
    }

    private static let child = #"""
    import AllInOneIMECore
    import AllInOneIMEMac
    @testable import AllInOneIMERime
    import AppKit

    let sharedConverter = Converter()
    extension SessionServices { static let englishWordsWriter = EnglishWords.Writer() }
    enum WeekStatsShared { static let given: WeekStatsStore? = nil }
    struct SettingsWindow {
        static let shared = SettingsWindow()
        func saveOnQuit() -> QuitCleanup.Job? { nil }
    }
    @MainActor struct ScriptTasks {
        static let shared = ScriptTasks()
        func keepResults() -> @Sendable () -> Void { {} }
    }

    func event(_ name: String) {
        print("QUIT_" + name)
        fflush(stdout)
    }

    final class ChildApplication: NSApplication {
        override func reply(toApplicationShouldTerminate shouldTerminate: Bool) {
            event("REPLY \(shouldTerminate)")
            super.reply(toApplicationShouldTerminate: shouldTerminate)
        }
    }

    @main enum Child {
        static let original = RimeService.shared.api.pointee
        @MainActor static let delegate = IMEAppDelegate()

        static func hold() {
            event("HELD")
            while true { Thread.sleep(forTimeInterval: 60) }
        }

        static func startLibrime(_ root: URL) throws {
            let data = root.appendingPathComponent("empty")
            try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
            let service = RimeService.shared
            try service.start(sharedDataDir: data, userDataDir: root.appendingPathComponent("user"), logDir: root)
            guard service.waitUntilReady(timeout: 15) else { _exit(2) }
            _ = original
        }

        @MainActor static func main() throws {
            let librime = CommandLine.arguments[2]
            if librime != "never-started" { try startLibrime(URL(fileURLWithPath: CommandLine.arguments[1])) }
            let api = RimeService.shared.api
            switch librime {
            case "ends":
                api.pointee.finalize = {
                    Child.original.finalize()
                    event("FINALIZED")
                }
            case "deploying": api.pointee.join_maintenance_thread = { Child.hold() }
            case "finalizing": api.pointee.finalize = { Child.hold() }
            default: break
            }
            RimeService.exitWaitLimit = librime == "ends" ? 1.5 : 0.3
            atexit { event("ATEXIT") }
            let app = ChildApplication.shared
            app.setActivationPolicy(.prohibited)
            app.delegate = delegate
            DispatchQueue.main.async {
                print("ASKED_AT \(Date().timeIntervalSince1970)")
                fflush(stdout)
                NSApp.terminate(nil)
            }
            app.run()
        }
    }
    """#
}
