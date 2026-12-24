import Foundation
import Testing

struct RimeQuitMainThreadAcceptanceTests {
    @Test func deploymentCanFinishWhileTheMainLoopIsStillRunning() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rime-quit-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let main = try InputMenuWritesTests.source("main.swift")
        let quit = try #require(InputMenuWritesTests.body(of: "finishQuit", in: main))
        let source = root.appendingPathComponent("Quit.swift")
        try (Self.child + "\n" + quit).write(to: source, atomically: true, encoding: .utf8)
        let executable = root.appendingPathComponent("quit")
        let build = try SourceCompiler.compile(repository: StringCatalogTests.root, sources: [source.path],
                                               executable: executable, parseAsLibrary: true, timeout: 90)
        try #require(build.status == 0, "\(build.output)")
        let run = try StartChildProcess.run(executable, [root.path], timeout: 30)
        try #require(run.status == 0, "\(run.output)")
        let events = run.output.split(separator: "\n").filter { $0.hasPrefix("QUIT_") }
        #expect(events == ["QUIT_JOIN", "QUIT_MAIN_RESPONDED", "QUIT_REPLY"], "\(run.output)")
        let results = run.output.split(separator: "\n").filter { $0.hasPrefix("RESULTS_") || $0 == "QUIT_REPLY" }
        #expect(results == ["RESULTS_OFF_MAIN", "QUIT_REPLY"], "\(run.output)")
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
        func keepResults() -> @Sendable () -> Void {
            return {
                print(Thread.isMainThread ? "RESULTS_ON_MAIN" : "RESULTS_OFF_MAIN")
                fflush(stdout)
            }
        }
    }

    @main enum Child {
        static let original = RimeService.shared.api.pointee

        static func event(_ name: String) {
            print("QUIT_" + name)
            fflush(stdout)
        }

        @MainActor static func main() throws {
            let root = URL(fileURLWithPath: CommandLine.arguments[1])
            let data = root.appendingPathComponent("empty")
            try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
            RimeService.exitWaitLimit = 1
            let service = RimeService.shared
            try service.start(sharedDataDir: data, userDataDir: root.appendingPathComponent("user"), logDir: root)
            guard service.waitUntilReady(timeout: 15) else { _exit(2) }
            _ = original
            service.api.pointee.join_maintenance_thread = {
                Child.event("JOIN")
                let answered = DispatchSemaphore(value: 0)
                RunLoop.main.perform(inModes: [.common, .modalPanel]) {
                    Child.event("MAIN_RESPONDED")
                    answered.signal()
                }
                guard answered.wait(timeout: .now() + 3) == .success else { _exit(3) }
                Child.original.join_maintenance_thread()
            }
            finishQuit {
                RunLoop.main.perform(inModes: [.common, .modalPanel]) {
                    Child.event("REPLY")
                    exit(0)
                }
            }
            RunLoop.main.run()
        }
    }
    """#
}
