import AllInOneIMECore
import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMERime
#if canImport(Darwin)
import Darwin
#endif

// The 0.7.8 follow-up review's D6 and D7: librime asked two things at once from two threads.
//
// D6: on SIGTERM, `finishQuit` runs `RimeService.shutDownBeforeExit()` on a quit worker, which finalizes librime, while
// the main thread may still be handling a key: a session call checks `isCurrentGeneration` and then calls librime with
// nothing held, so a key already past that check is still in librime (a slow lookup, a Lua filter) as librime is
// finalized under it. Required: librime's `finalize` never begins while a session call is in librime, and no session
// call reaches librime once it began.
//
// D7: `syncUserData` drops every session (`cleanup_all_sessions`) without `sessionCreateLock`, while the prewarm queue
// may be in `create_session` under that lock (`prepareIfNeeded`). Required: the two never overlap; a redeploy, which
// drops them the same way (`bumpGeneration`, then `cleanup_all_sessions`), is held to the same.
//
// Each runs in a copy of this test process (`RimeWorker.scenarioKey`, its tests filtered to its own suite), with
// librime started on the real data: entries of librime's C API table are replaced there, to hold a call inside librime
// for a few seconds and to see which calls overlap. A held call waits for the other to begin, a few seconds at most, so
// the overlap is found at once where it happens; where the code keeps them apart, the held call ends after its wait
// and the other runs after it. The overlap is ended before librime's own function runs (the child runs on to report it,
// where the app could crash).

/// A scenario's child: this test process run again with `RimeWorker.scenarioKey` set, its tests filtered to `suite`.
private enum FollowUpDEChild {
    struct Run {
        var text: String
        var exitedCleanly: Bool
        var finished: Bool

        /// The lines the scenario printed (its marks).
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
        // As RimeWorker runs its workers: the test bundle's argument kept, if there is one.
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

// MARK: - D6: librime finalized on the quit worker while the main thread's key is in librime

/// The child's view of librime's session calls and its `finalize`.
private enum QuitRace {
    static let original = RimeService.shared.api.pointee
    /// How long the key stays in librime, at most, for the quit to finalize librime meanwhile.
    static let hold: TimeInterval = 5
    static let overlapMark = "FOLLOWUP_D6_FINALIZE_DURING_SESSION_CALL"
    static let lateMark = "FOLLOWUP_D6_SESSION_CALL_AFTER_FINALIZE"
    static let finalizedMark = "FOLLOWUP_D6_FINALIZED"

    /// The next `process_key` is held in librime (`hold`).
    static let holding = Locked(initialState: false)
    static let keyEntered = DispatchSemaphore(value: 0)
    static let finalizeBegan = DispatchSemaphore(value: 0)
    /// Session calls in librime now, and whether its finalize began.
    static let state = Locked(initialState: (inLibrime: 0, finalizing: false))

    static func mark(_ line: String) {
        print(line)
        fflush(stdout)
    }

    /// A session call about to reach librime: false (noted, not passed on: librime is ended) once finalize began.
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
                // The key in librime: the quit goes on meanwhile.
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
            // librime itself is ended once they are out of it.
            let deadline = Date().addingTimeInterval(10)
            while QuitRace.state.withLock({ $0.inLibrime }) > 0, Date() < deadline { Thread.sleep(forTimeInterval: 0.005) }
            QuitRace.original.finalize()
            QuitRace.mark(QuitRace.finalizedMark)
        }
    }

    /// A key on the main thread, held in librime's `process_key`; meanwhile the quit worker ends librime, as SIGTERM's
    /// `finishQuit` does (`RimeService.shutDownBeforeExit()` on a thread of its own). Then the main thread's next calls.
    @MainActor static func run() async throws {
        _ = try RimeFixture.startup.get()
        let service = RimeService.shared
        // The quit's own wait for librime unbounded: what it waits for, not how long, is under test.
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
        // The key as InputMethodKit hands it in, on the main thread, and what the session reads after it.
        _ = session?.processKey(n.keycode, mask: n.mask)
        _ = session?.snapshot()
        _ = session?.takeCommit()
        // The main thread free (its run loop turning) until the quit worker is done.
        let deadline = Date().addingTimeInterval(60)
        while !quitOver.withLock({ $0 }), Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(quitOver.withLock { $0 }, "RimeService.shutDownBeforeExit() on the quit worker never returned")
        // Keys still coming after it: none reaches librime.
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

// MARK: - D7: the sessions dropped for a sync (or a redeploy) while the prewarm queue creates one

/// The child's view of librime's `create_session` and `cleanup_all_sessions`.
private enum SyncRace {
    static let original = RimeService.shared.api.pointee
    /// How long the prewarm's `create_session` stays in librime, at most, for the sessions to be dropped meanwhile.
    static let hold: TimeInterval = 5
    static let overlapMark = "FOLLOWUP_D7_CLEANUP_DURING_CREATE_SESSION"
    static let cleanupMark = "FOLLOWUP_D7_CLEANUP_ALONE"

    /// The next `create_session` is held in librime (`hold`).
    static let holding = Locked(initialState: false)
    /// The held one began.
    static let held = Locked(initialState: false)
    static let cleanupBegan = DispatchSemaphore(value: 0)
    /// `create_session` calls in librime now.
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
                // A slow create_session (a cold dictionary, a busy disk) on the prewarm queue.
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
            // librime's own cleanup runs once they are out of it.
            let deadline = Date().addingTimeInterval(10)
            while SyncRace.creating.withLock({ $0 }) > 0, Date() < deadline { Thread.sleep(forTimeInterval: 0.005) }
            SyncRace.original.cleanup_all_sessions()
        }
    }

    /// The prewarm queue's `create_session` held in librime; meanwhile the main thread starts the sync (`caller`
    /// "sync", as Sync Now and the timed sync do) or a redeploy ("redeploy"), and it runs to its end.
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
        // To its end: the sync's `done`, or librime ready again after the redeploy (its sessions dropped).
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
