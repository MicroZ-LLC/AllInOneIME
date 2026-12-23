import AllInOneIMEMac
import Darwin
import Foundation
import os
import Testing

@Suite(.serialized)
struct AuditEWatchdogTests {
    static let stalledPrefix = "main thread stalled: no answer for "
    static let stackPrefix = "main thread stack while stalled ("
    static let othersPrefix = "other threads while the main one is stalled ("
    static let answersPrefix = "main thread answers again after "
    static let slowPrefix = "main thread was slow: answered after "
    static let stalledCalled = "<the stalled closure called>"

    @Test func theStandardWatchIsTheInputMethods() {
        let watch = StallWatch.standard
        #expect(watch.limit == 1 && watch.again == [10, 30] && watch.brief == 0.25)
    }

    @Test func theStandardWatchTellsAStallAtOneTenAndThirtySecondsOnceEach() {
        var watch = StallWatch.standard
        #expect(watch.tick(now: 0) == (true, nil))
        var told: [StallWatch.Event] = []
        for step in 1...160 {
            let (send, event) = watch.tick(now: Double(step) * 0.25)
            #expect(!send, "a second ping sent at \(Double(step) * 0.25) s while one waits")
            if let event { told.append(event) }
        }
        #expect(told == [.stalled(seconds: 1), .stalled(seconds: 10), .stalled(seconds: 30)])
        #expect(watch.answered(now: 40) == .recovered(seconds: 40))
        #expect(watch.answered(now: 41) == nil, "nothing waiting")
        #expect(watch.tick(now: 41) == (true, nil))
        #expect(watch.tick(now: 42.5) == (false, .stalled(seconds: 1.5)), "the next stall is told again from its start")
    }

    @Test func aStageIsToldAtItsTimeAndOnlyOnce() {
        var watch = StallWatch.standard
        _ = watch.tick(now: 0)
        for time in [1.0, 10.0, 30.0] {
            #expect(watch.tick(now: time - 0.01) == (false, nil))
            #expect(watch.tick(now: time) == (false, .stalled(seconds: time)))
            #expect(watch.tick(now: time + 0.01) == (false, nil))
        }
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

    @MainActor @Test func readOnTheMainThreadLeavesItOut() {
        let mainID = AuditEWaitingThread.currentID()
        let tops = ThreadTops.read()
        #expect(!tops.isEmpty, "the test process has threads other than the main one")
        #expect(!tops.contains { $0.isMain || $0.id == mainID })
    }

    static func readHere() -> (UInt64, [ThreadTop]) {
        let own = AuditEWaitingThread.currentID()
        return (own, ThreadTops.read())
    }

    static func isSemaphoreWait(_ text: String) -> Bool {
        text.contains("semaphore_wait_trap") || text.contains("semaphore_timedwait_trap")
    }

    @MainActor @Test func aStallIsToldAtEachStageWithEveryThreadsTopsThenItsEnd() async throws {
        let waiting = AuditEWaitingThread(name: "AuditE.watched")
        defer { waiting.release() }
        _ = try await waiting.started()
        let told = OSAllocatedUnfairLock(initialState: [String]())
        let clock = AuditEStagedClock { told.withLock { $0.filter { $0.hasPrefix(Self.othersPrefix) }.count } }
        let watchdog = MainThreadWatchdog(limit: 0.3, again: [0.8], brief: 0.1, every: 0.05, clock: { clock.now() },
                                          report: { line in told.withLock { $0.append(line) } },
                                          stalled: { _ in told.withLock { $0.append(Self.stalledCalled) } })
        Self.holdUp(atMost: 60) { clock.isPastBothStages }
        let lines = try await Self.lines(told, until: Self.answersPrefix, within: 60)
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

    @MainActor @Test func aShortWaitIsToldAsSlowWithoutAStack() async throws {
        let told = OSAllocatedUnfairLock(initialState: [String]())
        let limit: TimeInterval = 10
        let watchdog = MainThreadWatchdog(limit: limit, again: [], brief: 0.1, every: 0.05,
                                          report: { line in told.withLock { $0.append(line) } },
                                          stalled: { _ in told.withLock { $0.append(Self.stalledCalled) } })
        Self.holdUp(seconds: 0.5)
        let lines = try await Self.lines(told, until: Self.slowPrefix, within: 2 * limit)
        withExtendedLifetime(watchdog) {}

        let first = try #require(lines.first, "nothing told")
        #expect(first.hasPrefix(Self.slowPrefix), "\(lines)")
        let seconds = try #require(Self.seconds(first, after: Self.slowPrefix), "\(first)")
        #expect(seconds >= 0.1 && seconds < limit, "slow after \(seconds) s")
        if let next = lines.dropFirst().first {
            #expect(!next.hasPrefix(Self.stackPrefix) && !next.hasPrefix(Self.othersPrefix), "a stack with a slow answer: \(lines)")
        }
    }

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

    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    func code(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.range(of: "//").map { line[..<$0.lowerBound] } ?? line }
            .joined(separator: "\n")
    }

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

    @Test func theInputMethodsWatchdogIsMadeFromTheStandardWatch() throws {
        let hangLog = try code("Sources/AllInOneIME/HangLog.swift")
        let made = try #require(Self.call("MainThreadWatchdog", in: hangLog), "HangLog makes no MainThreadWatchdog")
        #expect(made.contains(".standard"), "the watchdog isn't made from StallWatch.standard: \(made)")
        let every = try #require(made.range(of: "every: "), "no explicit tick interval: \(made)")
        let interval = try #require(Double(made[every.upperBound...].prefix { $0.isNumber || $0 == "." }))
        #expect(interval > 0 && interval <= 0.25, "the watchdog can miss a quarter-second wait: \(made)")
    }

    static func lines(_ told: OSAllocatedUnfairLock<[String]>, until prefix: String, within seconds: TimeInterval) async throws -> [String] {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline, !told.withLock({ $0.contains { $0.hasPrefix(prefix) } }) {
            try await Task.sleep(for: .milliseconds(50))
        }
        return told.withLock { $0 }
    }

    static func kind(_ line: String) -> String? {
        if line.hasPrefix(stalledPrefix) { return "stalled" }
        if line.hasPrefix(stackPrefix) { return "stack" }
        if line.hasPrefix(othersPrefix) { return "others" }
        if line.hasPrefix(answersPrefix) { return "answers" }
        if line.hasPrefix(slowPrefix) { return "slow" }
        return nil
    }

    static func seconds(_ line: String, after prefix: String) -> Double? {
        guard line.hasPrefix(prefix) else { return nil }
        return Double(line.dropFirst(prefix.count).prefix { $0 != " " })
    }

    static func holdUp(seconds: TimeInterval) { Thread.sleep(forTimeInterval: seconds) }

    static func holdUp(atMost seconds: TimeInterval, until done: () -> Bool) {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline, !done() { Thread.sleep(forTimeInterval: 0.02) }
    }
}

final class AuditEStagedClock: Sendable {
    private let stagesTold: @Sendable () -> Int
    private let state = OSAllocatedUnfairLock(initialState: (started: false, pastBothStages: false))

    init(stagesTold: @escaping @Sendable () -> Int) { self.stagesTold = stagesTold }

    var isPastBothStages: Bool { state.withLock { $0.pastBothStages } }

    func now() -> TimeInterval {
        let stages = stagesTold(), onWatchdog = !Thread.isMainThread
        return state.withLock { state in
            defer { state.started = true }
            guard state.started else { return 0 }
            if stages >= 2, onWatchdog { state.pastBothStages = true }
            return stages == 0 ? 0.7 : 0.9
        }
    }
}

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

    func started() async throws -> UInt64 {
        let deadline = Date().addingTimeInterval(20)
        while Date() < deadline {
            if let id = state.withLock({ $0.id }) {
                try await Task.sleep(for: .milliseconds(50))
                return id
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw CancellationError()
    }

    func pthreadName() -> String { state.withLock { $0.name } }

    func release() { semaphore.signal() }

    static func currentID() -> UInt64 {
        var id: UInt64 = 0
        _ = pthread_threadid_np(nil, &id)
        return id
    }
}
