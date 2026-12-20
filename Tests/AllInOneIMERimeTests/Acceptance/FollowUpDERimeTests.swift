import AllInOneIMECore
import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMERime
#if canImport(Darwin)
import Darwin
#endif

private enum FollowUpDEChild {
    struct Run {
        var text: String
        var exitedCleanly: Bool
        var finished: Bool

        var marks: String { text.split(separator: "\n").filter { $0.hasPrefix("FOLLOWUP_") }.joined(separator: "\n") }
    }

    static func finished(_ scenario: String) -> String { "RIME_WORKER_FINISHED:\(scenario)" }

    static func run(_ scenario: String, suite: String) throws -> Run {
        let root = TestScratch.temporary("followup-de-\(scenario)-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let output = root.appendingPathComponent("output.txt")
        FileManager.default.createFile(atPath: output.path, contents: nil)
        let handle = try FileHandle(forWritingTo: output)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: try #require(CommandLine.arguments.first))
        if let bundle = CommandLine.arguments.firstIndex(of: "--test-bundle-path"), bundle + 1 < CommandLine.arguments.count {
            let path = CommandLine.arguments[bundle + 1]
            process.arguments = ["--test-bundle-path", path, "--filter", suite, path, "--testing-library", "swift-testing"]
        } else {
            process.arguments = ["--testing-library", "swift-testing", "--filter", suite]
        }
        var environment = ProcessInfo.processInfo.environment
        environment[RimeWorker.scenarioKey] = scenario
        process.environment = environment
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(240)
        while process.isRunning, Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        process.waitUntilExit()
        let text = (try? String(contentsOf: output, encoding: .utf8)) ?? ""
        return Run(text: text, exitedCleanly: process.terminationReason == .exit && process.terminationStatus == 0,
                   finished: text.contains(finished(scenario)))
    }
}

private enum QuitRace {
    static let original = RimeService.shared.api.pointee
    static let hold: TimeInterval = 5
    static let overlapMark = "FOLLOWUP_D6_FINALIZE_DURING_SESSION_CALL"
    static let lateMark = "FOLLOWUP_D6_SESSION_CALL_AFTER_FINALIZE"
    static let finalizedMark = "FOLLOWUP_D6_FINALIZED"

    static let holding = Locked(initialState: false)
    static let keyEntered = DispatchSemaphore(value: 0)
    static let finalizeBegan = DispatchSemaphore(value: 0)
    static let state = Locked(initialState: (inLibrime: 0, finalizing: false))

    static func mark(_ line: String) {
        print(line)
        fflush(stdout)
    }

    static func enter(_ call: String) -> Bool {
        let late = state.withLock { state -> Bool in
            if state.finalizing { return true }
            state.inLibrime += 1
            return false
        }
        if late { mark("\(lateMark) \(call) on the \(Thread.isMainThread ? "main" : "another") thread") }
        return !late
    }

    static func leave() {
        state.withLock { $0.inLibrime -= 1 }
    }

    static func install() {
        _ = original
        let api = RimeService.shared.api
        api.pointee.process_key = { session, keycode, mask in
            guard QuitRace.enter("process_key") else { return 0 }
            defer { QuitRace.leave() }
            if QuitRace.holding.withLock({ holding in defer { holding = false }; return holding }) {
                QuitRace.keyEntered.signal()
                _ = QuitRace.finalizeBegan.wait(timeout: .now() + QuitRace.hold)
            }
            return QuitRace.original.process_key(session, keycode, mask)
        }
        api.pointee.get_context = { session, context in
            guard QuitRace.enter("get_context") else { return 0 }
            defer { QuitRace.leave() }
            return QuitRace.original.get_context(session, context)
        }
        api.pointee.get_status = { session, status in
            guard QuitRace.enter("get_status") else { return 0 }
            defer { QuitRace.leave() }
            return QuitRace.original.get_status(session, status)
        }
        api.pointee.get_commit = { session, commit in
            guard QuitRace.enter("get_commit") else { return 0 }
            defer { QuitRace.leave() }
            return QuitRace.original.get_commit(session, commit)
        }
        api.pointee.get_option = { session, option in
            guard QuitRace.enter("get_option") else { return 0 }
            defer { QuitRace.leave() }
            return QuitRace.original.get_option(session, option)
        }
        api.pointee.set_option = { session, option, value in
            guard QuitRace.enter("set_option") else { return }
            defer { QuitRace.leave() }
            QuitRace.original.set_option(session, option, value)
        }
        api.pointee.find_session = { session in
            guard QuitRace.enter("find_session") else { return 0 }
            defer { QuitRace.leave() }
            return QuitRace.original.find_session(session)
        }
        api.pointee.destroy_session = { session in
            guard QuitRace.enter("destroy_session") else { return 0 }
            defer { QuitRace.leave() }
            return QuitRace.original.destroy_session(session)
        }
        api.pointee.finalize = {
            let during = QuitRace.state.withLock { state -> Int in
                state.finalizing = true
                return state.inLibrime
            }
            if during > 0 {
                QuitRace.mark("\(QuitRace.overlapMark): \(during) session call(s) in librime as its finalize began, "
                    + "on the \(Thread.isMainThread ? "main" : "quit worker's") thread")
            }
            QuitRace.finalizeBegan.signal()
            let deadline = Date().addingTimeInterval(10)
            while QuitRace.state.withLock({ $0.inLibrime }) > 0, Date() < deadline { Thread.sleep(forTimeInterval: 0.005) }
            QuitRace.original.finalize()
            QuitRace.mark(QuitRace.finalizedMark)
        }
    }

    @MainActor static func run() async throws {
        _ = try RimeFixture.startup.get()
        let service = RimeService.shared
        RimeService.exitWaitLimit = nil
        install()
        var session: RimeSession? = try #require(service.makeSession())
        let n = try #require(RimeKey.map(key("n")))
        let quitOver = Locked(initialState: false)
        Thread.detachNewThread {
            guard QuitRace.keyEntered.wait(timeout: .now() + 30) == .success else {
                return QuitRace.mark("FOLLOWUP_D6_KEY_NEVER_IN_LIBRIME")
            }
            RimeService.shutDownBeforeExit()
            quitOver.withLock { $0 = true }
        }
        holding.withLock { $0 = true }
        _ = session?.processKey(n.keycode, mask: n.mask)
        _ = session?.snapshot()
        _ = session?.takeCommit()
        let deadline = Date().addingTimeInterval(60)
        while !quitOver.withLock({ $0 }), Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(quitOver.withLock { $0 }, "RimeService.shutDownBeforeExit() on the quit worker never returned")
        _ = session?.processKey(n.keycode, mask: n.mask)
        _ = session?.snapshot()
        _ = session?.takeCommit()
        _ = session?.isValid
        session = nil
    }
}

@Suite(.enabled(if: RimeWorker.dataAvailable || RimeWorker.required))
struct FollowUpDEQuitRimeTests {
    static let scenario = "followup-d6-quit"

    @Test(.timeLimit(.minutes(5)))
    func librimeIsNotFinalizedUnderAKeyOnTheMainThread() async throws {
        if let scenario = RimeWorker.scenario {
            guard scenario == Self.scenario else { return }
            try await QuitRace.run()
            print(FollowUpDEChild.finished(Self.scenario))
            return
        }
        let run = try FollowUpDEChild.run(Self.scenario, suite: "FollowUpDEQuitRimeTests")
        #expect(!run.text.contains(QuitRace.overlapMark),
                "librime's finalize (the quit worker's RimeService.shutDownBeforeExit) began while the main thread's key was still in librime:\n\(run.marks)")
        #expect(!run.text.contains(QuitRace.lateMark), "a session call reached librime after its finalize began:\n\(run.marks)")
        #expect(run.text.contains(QuitRace.finalizedMark), "librime was never finalized before the exit:\n\(run.text)")
        #expect(run.exitedCleanly && run.finished, "the child didn't run through:\n\(run.text)")
    }
}

private enum SyncRace {
    static let original = RimeService.shared.api.pointee
    static let hold: TimeInterval = 5
    static let overlapMark = "FOLLOWUP_D7_CLEANUP_DURING_CREATE_SESSION"
    static let cleanupMark = "FOLLOWUP_D7_CLEANUP_ALONE"

    static let holding = Locked(initialState: false)
    static let held = Locked(initialState: false)
    static let cleanupBegan = DispatchSemaphore(value: 0)
    static let creating = Locked(initialState: 0)
    static let cleanups = Locked(initialState: 0)

    static func mark(_ line: String) {
        print(line)
        fflush(stdout)
    }

    static func install() {
        _ = original
        let api = RimeService.shared.api
        api.pointee.create_session = {
            SyncRace.creating.withLock { $0 += 1 }
            defer { SyncRace.creating.withLock { $0 -= 1 } }
            if SyncRace.holding.withLock({ holding in defer { holding = false }; return holding }) {
                SyncRace.held.withLock { $0 = true }
                _ = SyncRace.cleanupBegan.wait(timeout: .now() + SyncRace.hold)
            }
            return SyncRace.original.create_session()
        }
        api.pointee.cleanup_all_sessions = {
            let during = SyncRace.creating.withLock { $0 }
            SyncRace.cleanups.withLock { $0 += 1 }
            SyncRace.mark(during > 0
                ? "\(SyncRace.overlapMark): \(during) create_session call(s) in librime as cleanup_all_sessions began"
                : SyncRace.cleanupMark)
            SyncRace.cleanupBegan.signal()
            let deadline = Date().addingTimeInterval(10)
            while SyncRace.creating.withLock({ $0 }) > 0, Date() < deadline { Thread.sleep(forTimeInterval: 0.005) }
            SyncRace.original.cleanup_all_sessions()
        }
    }

    @MainActor static func run(_ caller: String) async throws {
        _ = try RimeFixture.startup.get()
        let service = RimeService.shared
        install()
        holding.withLock { $0 = true }
        service.prewarmSession()
        let entering = Date().addingTimeInterval(30)
        while !held.withLock({ $0 }), Date() < entering { try await Task.sleep(for: .milliseconds(10)) }
        try #require(held.withLock { $0 }, "the prewarm never created a session")
        let synced = Locked(initialState: false)
        if caller == "sync" {
            try #require(service.syncUserData { _ in synced.withLock { $0 = true } },
                         "the sync was refused while the prewarm made a session")
        } else {
            service.redeploy()
        }
        let ending = Date().addingTimeInterval(120)
        func over() -> Bool {
            caller == "sync" ? synced.withLock { $0 } : service.isReady && cleanups.withLock { $0 } > 0
        }
        while !over(), Date() < ending { try await Task.sleep(for: .milliseconds(20)) }
        try #require(over(), "the \(caller) never ended")
        mark("FOLLOWUP_D7_CLEANUPS \(cleanups.withLock { $0 })")
    }
}

@Suite(.serialized, .enabled(if: RimeWorker.dataAvailable || RimeWorker.required))
struct FollowUpDESyncRimeTests {
    static func scenario(_ caller: String) -> String { "followup-d7-\(caller)" }

    @Test(.timeLimit(.minutes(5)), arguments: ["sync", "redeploy"])
    func droppingTheSessionsNeverOverlapsThePrewarmsCreateSession(_ caller: String) async throws {
        if let scenario = RimeWorker.scenario {
            guard scenario == Self.scenario(caller) else { return }
            try await SyncRace.run(caller)
            print(FollowUpDEChild.finished(scenario))
            return
        }
        let run = try FollowUpDEChild.run(Self.scenario(caller), suite: "FollowUpDESyncRimeTests")
        #expect(!run.text.contains(SyncRace.overlapMark),
                "the \(caller)'s cleanup_all_sessions ran while the prewarm queue's create_session was in librime:\n\(run.marks)")
        #expect(run.text.contains(SyncRace.overlapMark) || run.text.contains(SyncRace.cleanupMark),
                "the \(caller) never dropped the sessions:\n\(run.text)")
        #expect(run.exitedCleanly && run.finished, "the child didn't run through:\n\(run.text)")
    }
}
