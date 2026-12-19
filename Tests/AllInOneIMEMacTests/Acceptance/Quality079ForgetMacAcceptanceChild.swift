import AllInOneIMETestSupport
import Foundation
import Testing

/// The children of the Quality079ForgetMac… suites: all of Sources/AllInOneIME (an executable target, which can't be
/// imported) compiled with main.swift's dispatch replaced by `base` and a suite's ways, as KeptDraftAppSwitchChild does
/// it. Each way runs in a process of its own, in a home of the test's (CFFIXED_USER_HOME, HOME: the config, the recent
/// questions and the sync record are the child's, never the user's; `base` checks that before it touches a file and
/// stops otherwise), with the AWS files pointed at nothing, a keychain in memory and a folder of the home as iCloud
/// Drive. Nothing is asked of a model: the answers are the child's own (`ForgetHeldModel`). A way prints
/// "REPORT key=value" lines.
///
/// A home can be run in twice (`run(_:_:home:)`): a way that ends the process midway (a crash), then a launch again.
enum Quality079ForgetMacChild {
    struct Failure: Error, CustomStringConvertible { var description: String }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    /// A child: what is compiled after main.swift's `let arguments = …`, and the enums whose `run(_:)` dispatch the ways.
    struct Kind: Sendable {
        var name: String
        var parts: [String]
        var ways: [String]
    }

    /// The suites' children, each compiled once.
    final class Built: @unchecked Sendable {
        private let lock = NSLock()
        private var done: [String: Result<URL, Error>] = [:]
        func executable(_ kind: Kind) throws -> URL {
            try lock.withLock {
                if let made = done[kind.name] { return try made.get() }
                let made = Result { try compile(kind) }
                done[kind.name] = made
                return try made.get()
            }
        }
    }
    static let built = Built()

    /// A fresh home for one test (removed by `remove`).
    static func home() throws -> URL {
        let home = TestScratch.temporary("q079-forget-home-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        return home
    }

    /// The home removed, folders a way made read-only first made writable again.
    static func remove(_ home: URL) {
        let fm = FileManager.default
        if let all = fm.enumerator(at: home, includingPropertiesForKeys: nil) {
            for case let url as URL in all { try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path) }
        }
        try? fm.removeItem(at: home)
    }

    /// `way` of the child `kind` in `home`: its "REPORT key=value" lines (and "status").
    static func run(_ kind: Kind, _ way: String, home: URL) throws -> [String: String] {
        let executable = try built.executable(kind)
        let process = Process()
        process.executableURL = executable
        process.arguments = [way]
        process.currentDirectoryURL = repository
        process.environment = ProcessInfo.processInfo.environment.merging([
            "CFFIXED_USER_HOME": home.path, "HOME": home.path,
            "AWS_CONFIG_FILE": "/nonexistent", "AWS_SHARED_CREDENTIALS_FILE": "/nonexistent",
            "ALLINONEIME_LOGIN_SHELL_TIMEOUT": "2",
        ]) { $1 }
        let log = TestScratch.temporary("q079-forget-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer {
            try? handle.close()
            try? FileManager.default.removeItem(at: log)
        }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(120)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.5)
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            throw Failure(description: "the child (\(way)) didn't finish in 120 s:\n\((try? String(contentsOf: log, encoding: .utf8)) ?? "")")
        }
        let output = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        guard process.terminationReason == .exit, process.terminationStatus == 0 else {
            throw Failure(description: "the child (\(way)) failed (\(process.terminationStatus)):\n\(output.suffix(4000))")
        }
        var report: [String: String] = ["output": String(output.suffix(3000))]
        for line in output.split(separator: "\n") where line.hasPrefix("REPORT ") {
            let pair = line.dropFirst("REPORT ".count)
            guard let equals = pair.firstIndex(of: "=") else { continue }
            report[String(pair[..<equals])] = String(pair[pair.index(after: equals)...])
        }
        return report
    }

    /// One way in a fresh home.
    static func run(_ kind: Kind, _ way: String) throws -> [String: String] {
        let home = try home()
        defer { remove(home) }
        return try run(kind, way, home: home)
    }

    private static func compile(_ kind: Kind) throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("q079-forget-child-\(kind.name)-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `let arguments = …` line") }
        let tried = kind.ways.map { "\($0).run(way)" }.joined(separator: " || ")
        let run = """

        MainActor.assumeIsolated {
            let way = arguments.first ?? ""
            guard Forget.checkHome() else { exit(3) }
            guard \(tried) else {
                print("FAIL no way \\(way)")
                exit(3)
            }
            fflush(stdout)
            exit(0)
        }

        """
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + base + kind.parts.joined() + run + ControllerParts.after(kind))
            .write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("q079forget-\(kind.name)")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else {
            let errors = swift.output.split(separator: "\n").filter { $0.contains("error:") }
            throw Failure(description: "compiling Sources/AllInOneIME with the child \(kind.name):\n"
                          + (errors.isEmpty ? swift.output : errors.joined(separator: "\n")))
        }
        return executable
    }

    /// The fields' harnesses (KeptDraftControllerTests' and ControllerOffMainTests': `OffMain`, `OffMainField`,
    /// `KeptDrafts`) after this child's dispatch, for the children whose ways type into a field; their own dispatch is
    /// never reached.
    enum ControllerParts {
        static func after(_ kind: Kind) -> String {
            kind.ways.contains("ForgetFieldWays") ? KeptDraftControllerTests.harness + ControllerOffMainChild.harness : ""
        }
    }

    /// What every child has: the home checked, the files' places, the questions seeded and read, Settings' model, the
    /// questions' file queue held and drained, this Mac's sync on a folder of the home.
    static let base = #"""

    // MARK: - Quality079ForgetMac: the base (in place of main.swift's dispatch)

    Platform.current.secrets = .inMemory()
    MainActor.assumeIsolated { SettingsModel.looksUpKeys = false }

    /// Opened from any thread, waited for on another.
    final class ForgetGate: @unchecked Sendable {
        private let semaphore = DispatchSemaphore(value: 0)
        func open() { semaphore.signal() }
        func wait() { semaphore.wait() }
    }

    final class ForgetHeld: @unchecked Sendable {
        var gate: ForgetGate?
    }

    final class ForgetFlag: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false
        var on: Bool {
            get { lock.withLock { value } }
            set { lock.withLock { value = newValue } }
        }
    }

    @MainActor
    enum Forget {
        static let secret = "What did the doctor say about my test results"
        static let secretAnswer = "A made-up answer about the results"
        static let shared = "A shared question from before"
        static var settings: SettingsModel?

        static var home: URL { URL(fileURLWithPath: ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? "/nonexistent") }
        static var drive: URL { home.appendingPathComponent("drive", isDirectory: true) }
        static var stateURL: URL { home.appendingPathComponent("sync-record/state.json") }
        /// The forgotten mark (`ICloudSyncEngine.forgetQuestionsSeen`'s `forgottenURL`, internal to the core: its name).
        static var markURL: URL { stateURL.deletingLastPathComponent().appendingPathComponent("questions-forgotten") }
        static var questionsURL: URL { QuestionHistoryStore.url }
        static var icloudQuestionsURL: URL {
            drive.appendingPathComponent(ICloudSync.folderName).appendingPathComponent(ICloudSync.questionsFile)
        }

        /// The config, the recent questions and the sync record are in the child's home, or nothing is done.
        static func checkHome() -> Bool {
            let root = home.standardizedFileURL.path
            let places = [Config.defaultURL, QuestionHistory.defaultURL, QuestionHistoryStore.url, ICloudSync.State.defaultURL]
            let outside = places.filter { !$0.standardizedFileURL.path.hasPrefix(root + "/") }
            guard root != "/nonexistent", outside.isEmpty else {
                print("FAIL not in the test's home (\(root)): \(outside.map(\.path))")
                return false
            }
            return true
        }

        static func say(_ key: String, _ value: Any) {
            print("REPORT \(key)=\(value)")
            fflush(stdout)
        }

        static func must(_ what: String, _ body: () throws -> Void) {
            do { try body() } catch {
                print("FAIL setup: \(what): \(error)")
                exit(3)
            }
        }

        @discardableResult
        static func pump(_ seconds: TimeInterval, until done: () -> Bool = { false }) -> Bool {
            let deadline = Date().addingTimeInterval(seconds)
            while Date() < deadline {
                if done() { return true }
                RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.002))
            }
            return done()
        }

        /// The config file: English only, nothing that reaches out, the canned model as the AI; Remember and sync as asked.
        static func writeConfig(remember: Bool = true, sync: Bool = false) {
            var config = Config.default
            config.setOrder([Language.english])
            config.autocomplete = false
            config.findRaycastScripts = false
            config.ai = .provider(.apple)  // no CLI session: the canned model answers @question
            config.rememberQuestions = remember
            config.iCloudSync = ICloudSyncSettings(enabled: sync, learnedWords: false, recentQuestions: sync)
            must("the config") { try config.write(to: Config.defaultURL) }
        }

        /// The questions file as it is on disk now (written directly: what the app kept before).
        static func seed(_ questions: [String]) {
            let entries = questions.enumerated().map { index, question in
                QuestionHistory.Entry(question: question, answer: question == secret ? secretAnswer : "An answer",
                                      date: Date().addingTimeInterval(-Double(index) - 60))
            }
            must("the questions") { try QuestionHistory(entries: entries).write(to: questionsURL) }
        }

        static func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }
        static func rememberSaved() -> String { (try? Config.load(from: Config.defaultURL)).map { "\($0.rememberQuestions)" } ?? "unreadable" }
        static func onDisk() -> [String] { QuestionHistory.load(from: questionsURL).entries.map(\.question) }
        static func shown() -> [String] { QuestionHistoryStore.history.entries.map(\.question) }
        static func inICloud() -> String { (try? String(contentsOf: icloudQuestionsURL, encoding: .utf8)) ?? "" }

        /// Settings' model on the config file, as the window has it.
        @discardableResult
        static func openSettings() -> SettingsModel {
            let model = SettingsModel(configURL: Config.defaultURL, persists: true)
            settings = model
            return model
        }

        /// The switch turned off in Settings, as its binding does (`setRememberQuestions`); `saved`: and the switch's
        /// `.onChange` save after it.
        static func turnOff(saved: Bool) {
            let model = settings ?? openSettings()
            model.setRememberQuestions(false)
            if saved { model.save() }
        }

        /// The questions' file queue held until the gate opens (a write of the questions under way, a slow disk): what is
        /// handed to it meanwhile (a clear, a question recorded) waits. Held in the `done` of a write of nothing, which
        /// the queue runs after it let go of `QuestionHistory`'s file lock: a sync run's commit isn't held up.
        static func holdFileQueue() -> ForgetGate {
            let gate = ForgetGate(), holding = ForgetGate()
            let url = home.appendingPathComponent("hold/held.json")
            QuestionHistory.updateLater(at: url, { _ in }, done: { _ in holding.open(); gate.wait() })
            holding.wait()
            return gate
        }

        /// Everything handed to the questions' file queue by now done, and what it hands back to the main thread.
        @discardableResult
        static func drainFileQueue() -> Bool {
            let done = ForgetFlag()
            let url = home.appendingPathComponent("hold/drain.json")
            QuestionHistory.updateLater(at: url, { _ in }, done: { _ in DispatchQueue.main.async { done.on = true } })
            return pump(20) { done.on }
        }

        /// This Mac's sync (the app's controller) on a folder of the home as iCloud Drive; nothing of Rime or the keychain.
        static func useTemporaryICloud() {
            must("the drive") { try FileManager.default.createDirectory(at: drive, withIntermediateDirectories: true) }
            let sync = ICloudSyncController.shared
            sync.engine = ICloudSyncEngine(folder: ICloudSyncFolder(url: drive.appendingPathComponent(ICloudSync.folderName)),
                                           stateURL: stateURL, environment: ICloudSync.Environment(hasKey: { _ in false }, awsProfiles: nil),
                                           machineID: { "q079-forget-this-mac" })
            sync.applyChanges = { _ in }
            sync.keys = nil
            sync.syncRime = { _ in false }
            sync.stopRime = { _ in }
        }

        /// A run of this Mac's sync, waited for.
        static func syncRun() -> Bool {
            let sync = ICloudSyncController.shared
            sync.run()
            return pump(30) { !sync.running }
        }
    }

    """#
}
