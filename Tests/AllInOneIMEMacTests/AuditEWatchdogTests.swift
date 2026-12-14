import AllInOneIMEMac
import Darwin
import Foundation
import os
import Testing

/// Audit E (0.7.8, after the input method froze its owner's Mac on 2026-12-13), the watchdog: a wait of the main thread
/// of a quarter second or more logged as slow, without a stack; a stall told with the main thread's stack at 1 s and
/// again at 10 and 30 s, with the top frames of every other thread of the process, not only the main one's
/// (`StallWatch`, `MainThreadWatchdog`, `ThreadTops`). Serialized: each test holds the main thread, and a hold of one
/// queued on the main queue ahead of another's first ping would lengthen the wait that test measures.
@Suite(.serialized)
struct AuditEWatchdogTests {
    static let stalledPrefix = "main thread stalled: no answer for "
    static let stackPrefix = "main thread stack while stalled ("
    static let othersPrefix = "other threads while the main one is stalled ("
    static let answersPrefix = "main thread answers again after "
    static let slowPrefix = "main thread was slow: answered after "
    /// What the tests' `stalled` closure adds to the lines told, to count its calls among them.
    static let stalledCalled = "<the stalled closure called>"

    // MARK: - StallWatch: the stages of a stall

    @Test func theStandardWatchIsTheInputMethods() {
        let watch = StallWatch.standard
        #expect(watch.limit == 1 && watch.again == [10, 30] && watch.brief == 0.25)
    }

    /// Ticks a quarter second apart through a 40 s stall: told just past 1, 10 and 30 s, three times, never more; its
    /// end with the whole wait.
    @Test func theStandardWatchTellsAStallPastOneTenAndThirtySecondsOnceEach() {
        var watch = StallWatch.standard
        #expect(watch.tick(now: 0) == (true, nil))
        var told: [StallWatch.Event] = []
        for step in 1...160 {
            let (send, event) = watch.tick(now: Double(step) * 0.25)
            #expect(!send, "a second ping sent at \(Double(step) * 0.25) s while one waits")
            if let event { told.append(event) }
        }
        #expect(told == [.stalled(seconds: 1.25), .stalled(seconds: 10.25), .stalled(seconds: 30.25)])
        #expect(watch.answered(now: 40) == .recovered(seconds: 40))
        #expect(watch.answered(now: 41) == nil, "nothing waiting")
        #expect(watch.tick(now: 41) == (true, nil))
        #expect(watch.tick(now: 42.5) == (false, .stalled(seconds: 1.5)), "the next stall is told again from its start")
    }

    @Test func aStageIsToldPastItsTimeNotAtIt() {
        var watch = StallWatch.standard
        _ = watch.tick(now: 0)
        #expect(watch.tick(now: 1) == (false, nil), "one second is the limit, not past it")
        #expect(watch.tick(now: 1.5) == (false, .stalled(seconds: 1.5)))
        #expect(watch.tick(now: 2) == (false, nil))
        #expect(watch.tick(now: 10) == (false, nil), "ten seconds is the next stage, not past it")
        #expect(watch.tick(now: 10.5) == (false, .stalled(seconds: 10.5)))
        #expect(watch.tick(now: 11) == (false, nil))
        #expect(watch.tick(now: 30) == (false, nil))
        #expect(watch.tick(now: 30.5) == (false, .stalled(seconds: 30.5)))
        for now in stride(from: 31.0, through: 600, by: 0.5) {
            #expect(watch.tick(now: now) == (false, nil), "told again at \(now) s, past the last stage")
        }
        #expect(watch.answered(now: 600) == .recovered(seconds: 600))
    }

    @Test func aWaitOfBriefOrMoreAnsweredIsSlowAndAShorterOneIsNothing() {
        var watch = StallWatch.standard
        _ = watch.tick(now: 0)
        #expect(watch.answered(now: 0.3) == .slow(seconds: 0.3))
        #expect(watch.tick(now: 1) == (true, nil))
        #expect(watch.answered(now: 1.2) == nil, "0.2 s is under the quarter second")
        #expect(watch.tick(now: 2) == (true, nil))
        #expect(watch.answered(now: 2.25) == .slow(seconds: 0.25), "a quarter second is brief: at least it is slow")
        #expect(watch.answered(now: 3) == nil, "nothing waiting")
    }

    @Test func aWaitToldAsAStallEndsAsRecoveredNotSlow() {
        var watch = StallWatch.standard
        _ = watch.tick(now: 0)
        #expect(watch.tick(now: 1.5) == (false, .stalled(seconds: 1.5)))
        #expect(watch.answered(now: 2) == .recovered(seconds: 2))
    }

    /// The watch made as before 0.7.8's audit: no stage after the first, never slow.
    @Test func theOldWatchTellsAStallOnceAndNothingSlow() {
        var watch = StallWatch(limit: 2)
        #expect(watch.again.isEmpty && watch.brief == nil)
        _ = watch.tick(now: 0)
        var told: [StallWatch.Event] = []
        for step in 1...400 {
            if let event = watch.tick(now: Double(step) * 0.25).event { told.append(event) }
        }
        #expect(told == [.stalled(seconds: 2.25)], "told past the limit once, never again")
        #expect(watch.answered(now: 100) == .recovered(seconds: 100))
        _ = watch.tick(now: 200)
        #expect(watch.answered(now: 201.5) == nil, "a wait under the limit without a brief is nothing")
    }

    // MARK: - ThreadTops: every thread's top frames

    /// A thread of the test's own, named, waiting on a semaphore: read from another thread with its name, its id and
    /// (once it is in its wait) the wait's frames.
    @Test func aNamedThreadWaitingIsReadWithItsNameIdAndWait() async throws {
        let waiting = AuditEWaitingThread(name: "AuditE.blocked")
        defer { waiting.release() }
        let id = try await waiting.started()
        var seen: ThreadTop?
        var symbols: [String] = []
        let deadline = Date().addingTimeInterval(20)
        repeat {
            if let top = ThreadTops.read(frames: 8).first(where: { $0.id == id }) {
                seen = top
                symbols = MainThreadStack.symbols(top.frames)
                if symbols.contains(where: Self.isSemaphoreWait) { break }
            }
            try await Task.sleep(for: .milliseconds(20))
        } while Date() < deadline
        let top = try #require(seen, "the waiting thread \(id) isn't among the tops read")
        #expect(top.name == "AuditE.blocked")
        #expect(!top.isMain)
        #expect(!top.frames.isEmpty && top.frames.count <= 8, "\(top.frames.count) frames")
        #expect(symbols.contains(where: Self.isSemaphoreWait), "not the wait's frames: \(symbols)")
        let lines = ThreadTops.lines([top])
        #expect(lines.count == 1)
        let line = try #require(lines.first)
        #expect(line.hasPrefix("AuditE.blocked"), "\(line)")
        #expect(Self.isSemaphoreWait(line), "the frames aren't symbolized in its line: \(line)")
    }

    /// A thread without a name of its own is "thread <id>".
    @Test func aThreadWithoutANameIsToldByItsID() async throws {
        let waiting = AuditEWaitingThread(name: nil)
        defer { waiting.release() }
        let id = try await waiting.started()
        let ownName = waiting.pthreadName()
        var seen: ThreadTop?
        let deadline = Date().addingTimeInterval(20)
        repeat {
            seen = ThreadTops.read().first { $0.id == id }
            if seen == nil { try await Task.sleep(for: .milliseconds(20)) }
        } while seen == nil && Date() < deadline
        let top = try #require(seen, "the waiting thread \(id) isn't among the tops read")
        #expect(top.name == (ownName.isEmpty ? "thread \(id)" : ownName))
        #expect(ThreadTops.lines([top]).first?.hasPrefix(top.name) == true)
    }

    /// Read from a thread other than the main one: the main thread once, the calling thread not at all, at most the
    /// frames asked for.
    @Test func everyThreadButTheCallingOneTheMainOneOnce() async throws {
        let mainID = await MainActor.run { AuditEWaitingThread.currentID() }
        let (own, tops) = Self.readHere()
        #expect(!tops.isEmpty)
        #expect(!tops.contains { $0.id == own }, "the calling thread is in the list")
        #expect(tops.filter(\.isMain).count == 1, "\(tops.filter(\.isMain).count) main threads")
        #expect(tops.first(where: \.isMain)?.id == mainID)
        #expect(Set(tops.map(\.id)).count == tops.count, "a thread listed twice")
        #expect(tops.allSatisfy { $0.frames.count <= 5 }, "more than the 5 frames read by default")
        #expect(ThreadTops.lines(tops).count == tops.count, "not one line per thread")
    }

    /// Read on the main thread: the main thread is the calling one, so none is told as the main one.
    @MainActor @Test func readOnTheMainThreadLeavesItOut() {
        let mainID = AuditEWaitingThread.currentID()
        let tops = ThreadTops.read()
        #expect(!tops.isEmpty, "the test process has threads other than the main one")
        #expect(!tops.contains { $0.isMain || $0.id == mainID })
    }

    /// The calling thread's id and the tops read on it (no suspension point between: the same thread).
    static func readHere() -> (UInt64, [ThreadTop]) {
        let own = AuditEWaitingThread.currentID()
        return (own, ThreadTops.read())
    }

    static func isSemaphoreWait(_ text: String) -> Bool {
        text.contains("semaphore_wait_trap") || text.contains("semaphore_timedwait_trap")
    }

    // MARK: - The watchdog

    /// The main thread held past the limit and the next stage: each stage told with the main thread's stack and the
    /// other threads' tops (a waiting thread of the test's own among them, by its name), `stalled` called once, then the
    /// stall's end. The watchdog is made and the main thread held at once, so its first ping waits through the hold;
    /// what other tests of this process do with the main thread later is after that ping's answer, and not looked at.
    @MainActor @Test func aStallIsToldAtEachStageWithEveryThreadsTopsThenItsEnd() async throws {
        let waiting = AuditEWaitingThread(name: "AuditE.watched")
        defer { waiting.release() }
        _ = try await waiting.started()
        let told = OSAllocatedUnfairLock(initialState: [String]())
        let watchdog = MainThreadWatchdog(limit: 0.3, again: [0.8], brief: 0.1, every: 0.05,
                                          report: { line in told.withLock { $0.append(line) } },
                                          stalled: { _ in told.withLock { $0.append(Self.stalledCalled) } })
        Self.holdUp(seconds: 1.5)  // the main thread held up, as a hang holds it
        let lines = try await Self.lines(told, until: Self.answersPrefix, within: 20)
        withExtendedLifetime(watchdog) {}

        let end = try #require(lines.firstIndex { $0.hasPrefix(Self.answersPrefix) }, "the stall's end wasn't told: \(lines)")
        let during = Array(lines[..<end])
        #expect(during.compactMap(Self.kind) == ["stalled", "stack", "others", "stalled", "stack", "others"],
                "each stage: its line, the main thread's stack, the other threads': \(during)")
        let seconds = during.filter { $0.hasPrefix(Self.stalledPrefix) }.compactMap { Self.seconds($0, after: Self.stalledPrefix) }
        #expect(seconds.count == 2 && seconds.first.map { $0 >= 0.3 } == true && seconds.last.map { $0 >= 0.8 } == true,
                "the stages told at \(seconds)")
        #expect(during.contains { $0.hasPrefix(Self.stackPrefix) && $0.contains("\n") }, "no frames in the stack: \(during)")
        let threadLines = during.flatMap { $0.split(separator: "\n").map(String.init) }
        #expect(threadLines.contains { $0.hasPrefix("AuditE.watched") },
                "the waiting thread isn't among the other threads told: \(during)")
        #expect(during.filter { $0 == Self.stalledCalled }.count == 1, "`stalled` called once per stall, at its first stage")
        let total = try #require(Self.seconds(lines[end], after: Self.answersPrefix), "\(lines[end])")
        #expect(total >= 0.8, "the end told after \(total) s, not the whole wait")
    }

    /// The main thread held under the limit but past `brief`: told as slow, with no stall and no stack. (The limit is
    /// well past the hold: other suites' tests hold the main thread too, and one queued ahead of the first ping adds
    /// its hold to the wait.)
    @MainActor @Test func aShortWaitIsToldAsSlowWithoutAStack() async throws {
        let told = OSAllocatedUnfairLock(initialState: [String]())
        let limit: TimeInterval = 10
        let watchdog = MainThreadWatchdog(limit: limit, again: [], brief: 0.1, every: 0.05,
                                          report: { line in told.withLock { $0.append(line) } },
                                          stalled: { _ in told.withLock { $0.append(Self.stalledCalled) } })
        Self.holdUp(seconds: 0.5)  // held under the limit
        let lines = try await Self.lines(told, until: Self.slowPrefix, within: 2 * limit)
        withExtendedLifetime(watchdog) {}

        // The first ping waited through the hold: what is told first is its answer.
        let first = try #require(lines.first, "nothing told")
        #expect(first.hasPrefix(Self.slowPrefix), "\(lines)")
        let seconds = try #require(Self.seconds(first, after: Self.slowPrefix), "\(first)")
        #expect(seconds >= 0.1 && seconds < limit, "slow after \(seconds) s")
        if let next = lines.dropFirst().first {
            #expect(!next.hasPrefix(Self.stackPrefix) && !next.hasPrefix(Self.othersPrefix), "a stack with a slow answer: \(lines)")
        }
    }

    /// The input method's watch (`StallWatch.standard`'s thresholds, ticks a quarter second apart): a main thread held
    /// 2.5 s is told as stalled once (the next stage is at 10 s), then its end.
    @MainActor @Test func theInputMethodsWatchTellsAStallPastOneSecondOnce() async throws {
        let told = OSAllocatedUnfairLock(initialState: [String]())
        let watchdog = MainThreadWatchdog(limit: StallWatch.standard.limit, again: StallWatch.standard.again, brief: 0.25,
                                          every: 0.25, report: { line in told.withLock { $0.append(line) } })
        Self.holdUp(seconds: 2.5)
        let lines = try await Self.lines(told, until: Self.answersPrefix, within: 20)
        withExtendedLifetime(watchdog) {}

        let end = try #require(lines.firstIndex { $0.hasPrefix(Self.answersPrefix) }, "no answer told: \(lines)")
        let stages = lines[..<end].filter { $0.hasPrefix(Self.stalledPrefix) }
        #expect(stages.count == 1, "a 2.5 s hold told \(stages.count) times with the input method's watch: \(lines)")
        let seconds = stages.first.flatMap { Self.seconds($0, after: Self.stalledPrefix) }
        #expect(seconds.map { $0 >= 1 && $0 < 10 } == true, "\(stages)")
    }

    // MARK: - The input method's watchdog, in its sources

    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// The Swift source at `path` without comments.
    func code(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.range(of: "//").map { line[..<$0.lowerBound] } ?? line }
            .joined(separator: "\n")
    }

    /// The text of the first call of `name` in `code`: from its name to its closing parenthesis.
    static func call(_ name: String, in code: String) -> String? {
        guard let start = code.range(of: name + "(") else { return nil }
        var depth = 0
        for index in code[start.upperBound...].indices {
            switch code[index] {
            case "(": depth += 1
            case ")" where depth == 0: return String(code[start.lowerBound...index])
            case ")": depth -= 1
            default: break
            }
        }
        return nil
    }

    /// HangLog makes the input method's watchdog from `StallWatch.standard` (its defaults are the old watch's), with
    /// ticks a quarter second apart.
    @Test func theInputMethodsWatchdogIsMadeFromTheStandardWatch() throws {
        let hangLog = try code("Sources/AllInOneIME/HangLog.swift")
        let made = try #require(Self.call("MainThreadWatchdog", in: hangLog), "HangLog makes no MainThreadWatchdog")
        #expect(made.contains(".standard"), "the watchdog isn't made from StallWatch.standard: \(made)")
        #expect(made.contains("every: 0.25"), "the watchdog doesn't tick every quarter second: \(made)")
    }

    // MARK: - Helpers

    /// The lines told so far, once one starting with `prefix` is among them (or `seconds` passed).
    static func lines(_ told: OSAllocatedUnfairLock<[String]>, until prefix: String, within seconds: TimeInterval) async throws -> [String] {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline, !told.withLock({ $0.contains { $0.hasPrefix(prefix) } }) {
            try await Task.sleep(for: .milliseconds(50))
        }
        return told.withLock { $0 }
    }

    /// Which of the watchdog's messages `line` starts: nil for a message continuing one before it.
    static func kind(_ line: String) -> String? {
        if line.hasPrefix(stalledPrefix) { return "stalled" }
        if line.hasPrefix(stackPrefix) { return "stack" }
        if line.hasPrefix(othersPrefix) { return "others" }
        if line.hasPrefix(answersPrefix) { return "answers" }
        if line.hasPrefix(slowPrefix) { return "slow" }
        return nil
    }

    /// The seconds told in `line` right after `prefix` ("… after 1.5 s").
    static func seconds(_ line: String, after prefix: String) -> Double? {
        guard line.hasPrefix(prefix) else { return nil }
        return Double(line.dropFirst(prefix.count).prefix { $0 != " " })
    }

    /// Holds up the calling thread (a test's own: no shipped code waits on the main one).
    static func holdUp(seconds: TimeInterval) { Thread.sleep(forTimeInterval: seconds) }
}

/// A thread of a test's own, named `name` (its pthread name too) or not named at all, waiting on a semaphore until
/// released.
final class AuditEWaitingThread: Sendable {
    private let semaphore = DispatchSemaphore(value: 0)
    private let state = OSAllocatedUnfairLock(initialState: (id: UInt64?.none, name: ""))

    init(name: String?) {
        let (semaphore, state) = (semaphore, state)
        let thread = Thread {
            if let name { _ = pthread_setname_np(name) }
            var buffer = [CChar](repeating: 0, count: 64)
            _ = pthread_getname_np(pthread_self(), &buffer, buffer.count)
            let own = String(cString: buffer)
            state.withLock { $0 = (AuditEWaitingThread.currentID(), own) }
            _ = semaphore.wait(timeout: .now() + 120)
        }
        if let name { thread.name = name }
        thread.start()
    }

    /// Its system thread id, once it runs.
    func started() async throws -> UInt64 {
        let deadline = Date().addingTimeInterval(20)
        while Date() < deadline {
            if let id = state.withLock({ $0.id }) {
                try await Task.sleep(for: .milliseconds(50))  // a few instructions more and it is in its wait
                return id
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw CancellationError()
    }

    /// Its pthread name as it read it itself ("" for none).
    func pthreadName() -> String { state.withLock { $0.name } }

    func release() { semaphore.signal() }

    /// The calling thread's system id (`pthread_threadid_np`'s).
    static func currentID() -> UInt64 {
        var id: UInt64 = 0
        _ = pthread_threadid_np(nil, &id)
        return id
    }
}
