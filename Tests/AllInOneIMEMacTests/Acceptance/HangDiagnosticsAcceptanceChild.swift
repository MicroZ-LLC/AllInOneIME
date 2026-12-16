import AllInOneIMETestSupport
import Foundation
import Testing

// The child of ExceptionLogAcceptanceTests and HangLogAcceptanceTests: a small program compiled from the Mac library
// (`ExceptionLog`, `MainThreadWatchdog`), the input method's own HangLog.swift, and a few lines of Objective-C that
// raise an exception and catch it at once, as the system's frameworks swallowed the one in the hang. `ExceptionLog` is
// installed once a process and counts each exception name for the whole run, so each case (`way`) runs in a process of
// its own, started fresh. An uncaught exception is handed to the uncaught exception handler as the runtime does with
// one, without ending the process (no crash report). HangLog's log is a subsystem of the test's own, read back from
// the child's own unified log (OSLogStore, this process only). Nothing leaves the Mac; nothing a user typed is used (a
// made-up marker stands for it).
enum HangDiagnosticsAcceptanceChild {
    // Exception names and thread names, one set per case, so no case sees another's.
    static let onThread = "AIOAcceptanceSwallowedOnThread"
    static let onMain = "AIOAcceptanceSwallowedOnMain"
    static let threadName = "aio-acceptance-raiser"
    static let repeated = "AIOAcceptanceRepeated"
    static let other = "AIOAcceptanceOtherName"
    static let longReason = "AIOAcceptanceLongReason"
    static let wideReason = "AIOAcceptanceWideReason"
    static let shortReason = "AIOAcceptanceShortReason"
    static let uncaught = "AIOAcceptanceUncaught"
    static let hangException = "AIOAcceptanceHangLogException"
    static let hangThread = "aio-acceptance-hang-raiser"
    /// The Objective-C function that raises and catches: its symbol is in the stack of every exception it raises.
    static let raiser = "aio_acceptance_raise_and_catch"

    struct Failure: Error, CustomStringConvertible { var description: String }

    /// What a run of the child saw.
    struct Outcome: Decodable {
        struct Record: Decodable {
            var name: String
            var reason: String
            var thread: String
            var onMain: Bool
            var stack: [String]
            var uncaught: Bool
        }

        /// A line HangLog logged: when (`at`: seconds after the main thread was held; below 0, before), and whether
        /// before the main thread was held, while it was, or after it was let go.
        struct Entry: Decodable {
            var phase: String
            var message: String
            var at: Double
        }

        /// What the exception log reported, in order.
        var records: [Record]
        /// "reported <name>" when the report came, "caught" when the Objective-C catch ran, "earlier handler <name>"
        /// when the uncaught exception handler set before the log was called.
        var events: [String]
        var values: [String: String]
        var logs: [Entry]

        func records(named name: String) -> [Record] { records.filter { $0.name == name } }
        func logs(_ phase: String) -> [String] { logs.filter { $0.phase == phase }.map(\.message) }
    }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    /// The child run in `way`, given at most `timeout` seconds.
    static func run(_ way: String, timeout: TimeInterval = 120) async throws -> Outcome {
        let (status, said) = try await invoke(way, timeout: timeout)
        guard let line = said.split(separator: "\n").last(where: { $0.hasPrefix("RESULT ") }) else {
            throw Failure(description: "the child (\(way)) told no result, \(status):\n\(said)")
        }
        return try JSONDecoder().decode(Outcome.self, from: Data(line.dropFirst("RESULT ".count).utf8))
    }

    static func invoke(_ way: String, timeout: TimeInterval = 30) async throws -> (Int32, String) {
        let home = TestScratch.temporary("hang-home-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let executable = try compiled.get()
        let output = TestScratch.temporary("hang-diagnostics-\(way)-\(UUID().uuidString).log")
        // A file, not a pipe: what the child prints can fill a pipe's buffer.
        FileManager.default.createFile(atPath: output.path, contents: nil)
        let handle = try FileHandle(forWritingTo: output)
        defer {
            try? handle.close()
            try? FileManager.default.removeItem(at: output)
        }
        let process = Process()
        process.executableURL = executable
        process.arguments = [way]
        process.currentDirectoryURL = repository
        process.environment = ProcessInfo.processInfo.environment.merging([
            "CFFIXED_USER_HOME": home.path, "AWS_CONFIG_FILE": "/nonexistent", "AWS_SHARED_CREDENTIALS_FILE": "/nonexistent",
        ]) { $1 }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning, Date() < deadline { try await Task.sleep(for: .milliseconds(50)) }
        if process.isRunning {
            process.terminate()
            try await Task.sleep(for: .milliseconds(500))
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
        try handle.synchronize()
        let said = (try? String(contentsOf: output, encoding: .utf8)) ?? ""
        guard !process.isRunning else { throw Failure(description: "child timed out in \(way)") }
        return (process.terminationReason == .uncaughtSignal ? -process.terminationStatus : process.terminationStatus, said)
    }

    static func compile() throws -> URL {
        let scratch = TestScratch.temporary("hang-diagnostics-acceptance-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let raise = scratch.appendingPathComponent("Raise.m"), raiseObject = scratch.appendingPathComponent("Raise.o")
        try raiseSource.write(to: raise, atomically: true, encoding: .utf8)
        let clang = try command(URL(fileURLWithPath: "/usr/bin/xcrun"),
                                ["clang", "-c", "-fobjc-arc", "-fobjc-exceptions", raise.path, "-o", raiseObject.path],
                                log: scratch.appendingPathComponent("clang.log"), timeout: 120)
        guard clang.status == 0 else { throw Failure(description: "compiling Raise.m:\n\(clang.output)") }
        let main = scratch.appendingPathComponent("Main.swift")
        let child = try program + "\nfunc prepareApp() {\n" + appStartup() + "\n}\n"
        try child.write(to: main, atomically: true, encoding: .utf8)
        let hangLog = repository.appendingPathComponent("Sources/AllInOneIME/HangLog.swift").path
        let executable = scratch.appendingPathComponent("hang-diagnostics")
        let swiftc = try SourceCompiler.compile(repository: repository, sources: [hangLog, main.path],
                                                extraObjects: [raiseObject.path], executable: executable,
                                                parseAsLibrary: true, timeout: 600)
        guard swiftc.status == 0 else { throw Failure(description: "compiling the child:\n\(swiftc.output)") }
        return executable
    }

    private static func command(_ executable: URL, _ arguments: [String], log: URL,
                                timeout: TimeInterval) throws -> (status: Int32, output: String) {
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning, Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            return (-1, "timed out: \(arguments.joined(separator: " "))")
        }
        return (process.terminationStatus, (try? String(contentsOf: log, encoding: .utf8)) ?? "")
    }

    /// Raises an Objective-C exception and catches it at once (`caught` called from the catch), as a framework that
    /// swallows one does; and one nothing catches, as far as the program goes: handed to the uncaught exception handler,
    /// as the runtime does before it ends the process (which this leaves out).
    static let raiseSource = #"""
    #import <AppKit/AppKit.h>
    \#(appKitSource)

    __attribute__((noinline, visibility("default")))
    int aio_acceptance_raise_and_catch(const char *name, const char *reason, void (*caught)(void)) {
        @try {
            [NSException raise:[NSString stringWithUTF8String:name] format:@"%@", [NSString stringWithUTF8String:reason]];
        } @catch (NSException *exception) {
            if (caught) caught();
            return 1;
        }
        return 0;
    }

    __attribute__((noinline, visibility("default")))
    void aio_acceptance_raise_uncaught(const char *name, const char *reason) {
        @try {
            [NSException raise:[NSString stringWithUTF8String:name] format:@"%@", [NSString stringWithUTF8String:reason]];
        } @catch (NSException *exception) {
            NSUncaughtExceptionHandler *handler = NSGetUncaughtExceptionHandler();
            if (handler) handler(exception);
        }
    }
    """#

    static let program = #"""
    import AllInOneIMEMac
    import AllInOneIMECore
    import Foundation
    import OSLog

    let subsystem = "com.example.allinoneime.acceptance.hanglog"
    /// HangLog's log (the input method's own is InputController.swift's): a subsystem of the test's, read back below.
    let log = Logger(subsystem: subsystem, category: "hang")

    @_silgen_name("aio_acceptance_raise_and_catch")
    func raiseAndCatch(_ name: UnsafePointer<CChar>, _ reason: UnsafePointer<CChar>,
                       _ caught: @convention(c) () -> Void) -> Int32

    @_silgen_name("aio_acceptance_raise_uncaught")
    func raiseUncaught(_ name: UnsafePointer<CChar>, _ reason: UnsafePointer<CChar>)

    /// What the program saw, told at the end as one line of JSON ("RESULT {...}").
    final class Seen: @unchecked Sendable {
        static let shared = Seen()
        private let lock = NSLock()
        private var records: [[String: Any]] = []
        private var events: [String] = []
        private var values: [String: String] = [:]
        private var logs: [[String: Any]] = []

        func report(_ raised: RaisedException) {
            locked {
                events.append("reported " + raised.name)
                records.append(["name": raised.name, "reason": raised.reason, "thread": raised.thread,
                                "onMain": raised.onMain, "stack": raised.stack, "uncaught": raised.uncaught])
            }
        }
        func event(_ event: String) { locked { events.append(event) } }
        func set(_ key: String, _ value: String) { locked { values[key] = value } }
        func entry(_ phase: String, _ message: String, at: Double) {
            locked { logs.append(["phase": phase, "message": message, "at": at]) }
        }
        private func locked(_ body: () -> Void) {
            lock.lock()
            body()
            lock.unlock()
        }

        func finish() -> Never {
            lock.lock()
            let all: [String: Any] = ["records": records, "events": events, "values": values, "logs": logs]
            lock.unlock()
            do {
                let json = try JSONSerialization.data(withJSONObject: all)
                FileHandle.standardOutput.write(Data("RESULT ".utf8) + json + Data("\n".utf8))
                exit(0)
            } catch {
                print("no JSON: \(error)")
                exit(3)
            }
        }
    }

    \#(auditProgram)

    @main enum HangDiagnosticsChild {
        static func main() {
            switch CommandLine.arguments.dropFirst().first ?? "" {
            case "swallowed": swallowed()
            case "limit": limit()
            case "reasons": reasons()
            case "chain": chain()
            case "hanglog": hangLog()
            case "slow": briefStall()
            case "late": lateCrash(partialAtLaunch: true)
            case "created": lateCrash(partialAtLaunch: false)
            case "old": lateCrash(partialAtLaunch: false, arrives: false)
            case "appkit": prepareApp(); appKitEvent()
            case "control": appKitEvent()
            default:
                print("no such way: \(CommandLine.arguments)")
                exit(2)
            }
        }

        /// One raised and caught on a named thread of its own, one on the main thread.
        static func swallowed() {
            ExceptionLog.install { Seen.shared.report($0) }
            let done = DispatchSemaphore(value: 0)
            let thread = Thread {
                let caught = raiseAndCatch("\#(onThread)", "raised on a thread of its own", { Seen.shared.event("caught") })
                Seen.shared.set("caughtOnThread", "\(caught)")
                done.signal()
            }
            thread.name = "\#(threadName)"
            thread.start()
            if done.wait(timeout: .now() + 60) == .timedOut { Seen.shared.set("threadTimedOut", "true") }
            let caught = raiseAndCatch("\#(onMain)", "raised on the main thread", { Seen.shared.event("caught") })
            Seen.shared.set("caughtOnMain", "\(caught)")
            Seen.shared.finish()
        }

        /// Six of one name, then one of another.
        static func limit() {
            ExceptionLog.install { Seen.shared.report($0) }
            for _ in 1...6 { _ = raiseAndCatch("\#(repeated)", "raised again", {}) }
            _ = raiseAndCatch("\#(other)", "another name", {})
            Seen.shared.finish()
        }

        /// A reason of 500 characters, one of 300 Chinese characters, a short one.
        static func reasons() {
            ExceptionLog.install { Seen.shared.report($0) }
            _ = raiseAndCatch("\#(longReason)", String(repeating: "0123456789", count: 50), {})
            _ = raiseAndCatch("\#(wideReason)", String(repeating: "中", count: 300), {})
            _ = raiseAndCatch("\#(shortReason)", "a short reason", {})
            Seen.shared.finish()
        }

        /// An uncaught exception handler set before the log is installed; then an uncaught exception.
        static func chain() {
            NSSetUncaughtExceptionHandler { exception in Seen.shared.event("earlier handler " + exception.name.rawValue) }
            ExceptionLog.install { Seen.shared.report($0) }
            raiseUncaught("\#(uncaught)", "nothing catches this one")
            Seen.shared.finish()
        }

        /// The input method's start (`HangLog.start()`), then an exception swallowed on a thread of its own, its reason
        /// quoting what stands for typed text; then the main thread held for three seconds and let go. The
        /// main thread runs its run loop, as the input method's does (`dispatchMain()` would end the main thread and
        /// leave the main queue to another, whose stack the watchdog doesn't read).
        static func hangLog() {
            let since = Date().addingTimeInterval(-1)
            let watchdog = HangLog.start()
            let typed = "typed-\(UUID().uuidString)", control = "control-\(UUID().uuidString)"
            Seen.shared.set("typed", typed)
            // Whether this Mac shows private values in its log at all: if it does, a private value can't be told apart.
            log.error("privacy control: \(control, privacy: .private)")
            let driver = Thread {
                drive(since: since, typed: typed, control: control)
                withExtendedLifetime(watchdog) {}
                Seen.shared.finish()
            }
            driver.start()
            while true { _ = RunLoop.main.run(mode: .default, before: .distantFuture) }
        }

        static let holding = "acceptance: the main thread is held"
        static let lettingGo = "acceptance: the main thread is let go"

        static func drive(since: Date, typed: String, control: String) {
            let done = DispatchSemaphore(value: 0)
            let raiser = Thread {
                _ = raiseAndCatch("\#(hangException)", "could not insert \"\(typed)\"", {})
                done.signal()
            }
            raiser.name = "\#(hangThread)"
            raiser.start()
            _ = done.wait(timeout: .now() + 60)
            let gate = DispatchSemaphore(value: 0), held = DispatchSemaphore(value: 0)
            DispatchQueue.main.async {
                // Told by the main thread itself as it stops: the stall's lines are timed from here.
                log.error("\(holding, privacy: .public)")
                held.signal()
                _ = gate.wait(timeout: .now() + 6)
                Seen.shared.set("mainWentOn", "true")
            }
            _ = held.wait(timeout: .now() + 60)
            // Reading OSLogStore can take longer than the watchdog's next stage. Release first.
            Thread.sleep(forTimeInterval: 3)
            log.error("\(lettingGo, privacy: .public)")
            gate.signal()
            Seen.shared.set("endSeen", "\(waitForEntry(after: lettingGo, since: since, timeout: 60))")
            // Two more of the watchdog's seconds: anything it logs twice is in by then.
            Thread.sleep(forTimeInterval: 2.5)
            let all = entries(since: since)
            let heldAt = all.first { $0.1 == holding }?.0 ?? Date.distantFuture
            var phase = "before"
            var stallSeen = false
            for (date, message) in all {
                if message == holding { phase = "held"; continue }
                if message == lettingGo { phase = "after"; continue }
                if phase == "held" { stallSeen = true }
                Seen.shared.entry(phase, message, at: date.timeIntervalSince(heldAt))
            }
            Seen.shared.set("stallSeen", "\(stallSeen)")
            Seen.shared.set("controlVisible", "\(all.contains { $0.1.contains(control) })")
        }

        /// Whether a line came after `marker` in the log (within `timeout` seconds).
        static func waitForEntry(after marker: String, since: Date, timeout: TimeInterval) -> Bool {
            let deadline = Date().addingTimeInterval(timeout)
            while Date() < deadline {
                let all = entries(since: since)
                if let at = all.firstIndex(where: { $0.1 == marker }), at < all.count - 1 { return true }
                Thread.sleep(forTimeInterval: 0.25)
            }
            return false
        }

        /// This process's lines in HangLog's log since `since`, in order.
        static func entries(since: Date) -> [(Date, String)] {
            do {
                let store = try OSLogStore(scope: .currentProcessIdentifier)
                let found = try store.getEntries(at: store.position(date: since),
                                                 matching: NSPredicate(format: "subsystem == %@", subsystem))
                return found.compactMap { $0 as? OSLogEntryLog }.map { ($0.date, $0.composedMessage) }
            } catch {
                Seen.shared.set("logStoreError", "\(error)")
                return []
            }
        }
    }
    """#
}
