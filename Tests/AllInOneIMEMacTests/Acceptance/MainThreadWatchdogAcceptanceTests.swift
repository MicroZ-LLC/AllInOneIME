import AllInOneIMEMac
import Foundation
import Testing

// Acceptance tests for the main-thread watchdog (0.7.8, after the installed input method hung: its main thread waited
// for good on SwiftUI's lock, which a thread whose Objective-C exception had been swallowed left taken). From the
// spec: a background timer pings the main queue about every second; when the main thread hasn't answered for more than
// 2 seconds, it logs one stall event (how long, and the main thread's stack), not one per tick; when the main thread
// answers again, one recovery event with the stall's whole length. It never kills, blocks or stops anything.
//
// The decision is tested on `StallWatch`, given its times by hand. The watchdog itself (`MainThreadWatchdog`) runs on
// a clock the test moves by hand (its `clock`), its lines collected (its `report`): its timer ticks every few
// milliseconds of real time, but every second it judges by is the test's, so nothing depends on how busy the machine
// is. To stall the main thread, the test holds it on a semaphore, always let go (about a second of real time).
// The lines are told apart by where they come and by the length they carry ("2.5 s"), not by their wording.

/// The decision: when a stall is told, and its end.
struct StallWatchAcceptanceTests {
    @Test func nothingIsToldUntilTheMainThreadHasNotAnsweredForMoreThanTheLimit() {
        var watch = StallWatch(limit: 2)
        #expect(watch.tick(now: 50).send, "the first tick doesn't ping the main thread")
        for now in [50.5, 51, 51.5, 52] {
            #expect(watch.tick(now: now).event == nil, "told after \(now - 50) s without an answer (not more than 2 s)")
        }
        #expect(watch.tick(now: 52.5).event == .stalled(seconds: 2.5))
    }

    @Test func aLongStallIsToldOnceAndItsEndOnceWithItsWholeLength() {
        var watch = StallWatch(limit: 2)
        _ = watch.tick(now: 0)
        var told: [StallWatch.Event] = []
        for second in 1...300 {  // five minutes of ticks, one a second, never answered
            if let event = watch.tick(now: TimeInterval(second)).event { told.append(event) }
        }
        #expect(told == [.stalled(seconds: 3)], "told while stalled: \(told)")
        #expect(watch.answered(now: 300.5) == .recovered(seconds: 300.5))
        #expect(watch.answered(now: 300.6) == nil, "the end of the stall told twice")
        let (send, event) = watch.tick(now: 301)
        #expect(send && event == nil, "after the stall: send \(send), told \(String(describing: event))")
        #expect(watch.answered(now: 301.05) == nil, "a prompt answer after the stall told something")
    }

    @Test func aMainThreadThatAnswersWithinTheLimitTellsNothing() {
        var watch = StallWatch(limit: 2)
        var pings = 0
        for second in 0..<600 {  // ten minutes, each ping answered in 50 ms
            let now = TimeInterval(second)
            let (send, event) = watch.tick(now: now)
            #expect(event == nil, "told at \(now) s: \(String(describing: event))")
            if send {
                pings += 1
                #expect(watch.answered(now: now + 0.05) == nil, "told at \(now + 0.05) s")
            }
        }
        #expect(pings == 600, "pings sent, one a tick while each was answered: \(pings)")
        // Slow, but not more than the limit: still nothing.
        _ = watch.tick(now: 1000)
        #expect(watch.tick(now: 1001).event == nil)
        #expect(watch.tick(now: 1002).event == nil)
        #expect(watch.answered(now: 1002) == nil)
    }

    @Test func eachStallIsToldNotOnlyTheFirst() {
        var watch = StallWatch(limit: 2)
        _ = watch.tick(now: 0)
        #expect(watch.tick(now: 3).event == .stalled(seconds: 3))
        #expect(watch.answered(now: 4) == .recovered(seconds: 4))
        _ = watch.tick(now: 5)
        #expect(watch.tick(now: 6).event == nil)
        #expect(watch.tick(now: 8).event == .stalled(seconds: 3))
        #expect(watch.tick(now: 9).event == nil)
        #expect(watch.answered(now: 10) == .recovered(seconds: 5))
    }
}

/// The watchdog itself, on the test's clock, with its default limit.
@Suite(.serialized)
struct MainThreadWatchdogAcceptanceTests {
    @Test func aMainThreadThatAnswersLogsNothing() async throws {
        let clock = HandClock(), lines = Lines()
        let watchdog = await MainActor.run {
            MainThreadWatchdog(every: 0.02, clock: { clock.now() }, report: { lines.add($0) })
        }
        // Ten seconds of the test's time, half a second a step; at each, the main thread answers what was sent to it.
        for step in 1...20 {
            clock.set(TimeInterval(step) / 2)
            try #require(await clock.ticked(), "the watchdog's timer stopped ticking")
            await MainActor.run {}
        }
        #expect(lines.all.isEmpty, "logged while the main thread answered: \(lines.all)")
        withExtendedLifetime(watchdog) {}
    }

    @Test func aLongStallIsLoggedOnceWithTheMainThreadsStackAndItsEndOnce() async throws {
        let clock = HandClock(), lines = Lines(), hold = MainHold()
        defer { hold.letGo() }  // on every path: a test never leaves the main thread held
        let watchdog = await MainActor.run {
            MainThreadWatchdog(every: 0.02, clock: { clock.now() }, report: { lines.add($0) })
        }
        try #require(await clock.ticked(), "the watchdog's timer doesn't tick")
        hold.start()
        try #require(await hold.held.wait(timeout: 30), "the main thread never got to the hold")
        try #require(await clock.ticked())  // a ping now waits for its answer, sent at 0 on the test's clock

        for now in [1.0, 1.5, 2.0] {
            clock.set(now)
            try #require(await clock.ticked())
            #expect(lines.all.isEmpty, "logged after \(now) s without an answer (the limit: more than 2 s): \(lines.all)")
        }
        clock.set(2.5)
        try #require(await clock.ticked())
        let stall = lines.all
        #expect(Self.durations(in: stall) == [2.5], "the stall's lines (one event, with how long): \(stall)")
        #expect(stall.joined(separator: "\n").contains("semaphore"),
                "the main thread's stack (held on a semaphore) isn't in the stall's lines: \(stall)")

        for now in [3.0, 5, 10, 30] {
            clock.set(now)
            try #require(await clock.ticked())
            #expect(lines.all == stall, "logged again while still stalled, at \(now) s: \(lines.all.dropFirst(stall.count))")
        }

        hold.letGo()
        try #require(await hold.wentOn.wait(timeout: 30), "the main thread didn't go on once let go")
        try #require(await lines.wait(forCount: stall.count + 1, timeout: 30), "nothing logged when the main thread answered")
        try #require(await clock.ticked())
        await MainActor.run {}
        let end = Array(lines.all.dropFirst(stall.count))
        #expect(end.count == 1, "the end of the stall logged as: \(end)")
        let length = try #require(Self.durations(in: end).first, "no length in the stall's end: \(end)")
        #expect(length >= 2.5, "the stall's end says \(length) s, less than the stall told (2.5 s)")
        #expect(length >= 29.9, "the stall's end says \(length) s, not its whole length (30 s without an answer)")

        // The watchdog goes on watching; with the main thread answering, nothing more.
        for step in 1...6 {
            clock.set(30 + TimeInterval(step) / 2)
            try #require(await clock.ticked(), "the watchdog stopped ticking after the stall")
            await MainActor.run {}
        }
        #expect(lines.all.count == stall.count + 1, "logged after the stall's end: \(lines.all.dropFirst(stall.count + 1))")
        withExtendedLifetime(watchdog) {}
    }
}

extension MainThreadWatchdogAcceptanceTests {
    /// The lengths ("2.5 s", "30s") in `lines`, in order: an event's how long. A stack's frames carry none.
    static func durations(in lines: [String]) -> [Double] {
        guard let pattern = try? NSRegularExpression(pattern: #"(?<![\w.])(\d+(?:\.\d+)?) ?s\b"#) else { return [] }
        return lines.flatMap { line in
            pattern.matches(in: line, range: NSRange(line.startIndex..., in: line)).compactMap { match in
                Range(match.range(at: 1), in: line).flatMap { Double(line[$0]) }
            }
        }
    }

    /// The test's clock: what the watchdog reads as now, moved by hand. Each read off the main thread is counted: a
    /// tick of the watchdog's timer, which has to read the time on its own thread to see the main thread not answering.
    final class HandClock: @unchecked Sendable {
        private let lock = NSLock()
        private var time: TimeInterval = 0
        private var reads = 0

        func now() -> TimeInterval {
            lock.lock()
            defer { lock.unlock() }
            if !Thread.isMainThread { reads += 1 }
            return time
        }

        func set(_ now: TimeInterval) {
            lock.lock()
            time = now
            lock.unlock()
        }

        private var ticks: Int {
            lock.lock()
            defer { lock.unlock() }
            return reads
        }

        /// Whether two more ticks came (within `timeout` real seconds): the first of them read the time as set, and
        /// was done with it before the second began.
        func ticked(timeout: TimeInterval = 30) async -> Bool {
            let start = ticks, deadline = Date().addingTimeInterval(timeout)
            while ticks < start + 2 {
                if Date() > deadline { return false }
                try? await Task.sleep(for: .milliseconds(5))
            }
            return true
        }
    }

    /// What the watchdog reported, in order.
    final class Lines: @unchecked Sendable {
        private let lock = NSLock()
        private var lines: [String] = []

        func add(_ line: String) {
            lock.lock()
            lines.append(line)
            lock.unlock()
        }

        var all: [String] {
            lock.lock()
            defer { lock.unlock() }
            return lines
        }

        func wait(forCount count: Int, timeout: TimeInterval) async -> Bool {
            let deadline = Date().addingTimeInterval(timeout)
            while all.count < count {
                if Date() > deadline { return false }
                try? await Task.sleep(for: .milliseconds(5))
            }
            return true
        }
    }

    final class Flag: @unchecked Sendable {
        private let lock = NSLock()
        private var raised = false

        func raise() {
            lock.lock()
            raised = true
            lock.unlock()
        }

        var isRaised: Bool {
            lock.lock()
            defer { lock.unlock() }
            return raised
        }

        func wait(timeout: TimeInterval) async -> Bool {
            let deadline = Date().addingTimeInterval(timeout)
            while !isRaised {
                if Date() > deadline { return false }
                try? await Task.sleep(for: .milliseconds(5))
            }
            return true
        }
    }

    /// The main thread held on a semaphore (a stall), until let go.
    final class MainHold: @unchecked Sendable {
        let held = Flag(), wentOn = Flag()
        private let gate = DispatchSemaphore(value: 0)
        private let released = Flag()

        func start() {
            DispatchQueue.main.async { [self] in
                held.raise()
                gate.wait()
                wentOn.raise()
            }
        }

        /// Once; again does nothing.
        func letGo() {
            guard !released.isRaised else { return }
            released.raise()
            gate.signal()
        }
    }
}
