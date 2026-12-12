import AllInOneIMEMac
import Foundation
import os
import Testing

/// The main thread's watch (`StallWatch`, `MainThreadWatchdog`, `MainThreadStack`) and the exception log's message
/// split (`ExceptionLog.chunked`): a stall told once and its end once, the stack of a main thread that waits read from
/// another thread as it waits, nothing told while it answers.
struct MainThreadWatchdogTests {
    // MARK: - When a stall is told

    @Test func aPingAnsweredInTimeTellsNothingAndTheNextTickSendsAnother() {
        var watch = StallWatch(limit: 2)
        #expect(watch.tick(now: 10) == (true, nil))
        #expect(watch.tick(now: 11) == (false, nil), "one ping in flight at a time")
        #expect(watch.answered(now: 11.5) == nil)
        #expect(watch.tick(now: 12) == (true, nil))
    }

    @Test func aStallIsToldOnceAfterTheLimitAndItsEndOnceWithHowLongItTook() {
        var watch = StallWatch(limit: 2)
        _ = watch.tick(now: 100)
        #expect(watch.tick(now: 102) == (false, nil), "two seconds is the limit, not past it")
        #expect(watch.tick(now: 103) == (false, .stalled(seconds: 3)))
        #expect(watch.tick(now: 200) == (false, nil), "told once per stall")
        #expect(watch.answered(now: 480) == .recovered(seconds: 380))
        #expect(watch.answered(now: 481) == nil, "nothing waiting")
        #expect(watch.tick(now: 481) == (true, nil))
        #expect(watch.tick(now: 484) == (false, .stalled(seconds: 3)), "the next stall is told again")
    }

    // MARK: - The log's messages

    @Test func linesAreJoinedIntoMessagesUnderTheLimitInOrder() {
        let lines = (0..<40).map { "frame \($0) SomeImage someSymbol + \($0 * 4)" }
        let chunks = ExceptionLog.chunked(lines, limit: 200)
        #expect(chunks.count > 1)
        #expect(chunks.allSatisfy { $0.utf8.count <= 200 })
        #expect(chunks.joined(separator: "\n") == lines.joined(separator: "\n"))
        #expect(ExceptionLog.chunked([]).isEmpty)
    }

    @Test func aLineLongerThanTheLimitIsCutToIt() {
        let chunks = ExceptionLog.chunked(["short", String(repeating: "é", count: 300), "after"], limit: 100)
        #expect(chunks.count == 3 && chunks.allSatisfy { $0.utf8.count <= 100 })
        #expect(chunks.first == "short" && chunks.last == "after")
    }

    // MARK: - The watch on the main thread

    /// The main thread's stack read from another thread while it waits (in a sleep here), as `sample` shows it.
    @MainActor @Test func theMainThreadsStackIsReadFromAnotherThreadAsItWaits() {
        let stack = MainThreadStack()
        let read = OSAllocatedUnfairLock(initialState: [String]())
        let reader = Thread {
            Thread.sleep(forTimeInterval: 0.3)
            let frames = MainThreadStack.symbols(stack.addresses())
            read.withLock { $0 = frames }
        }
        reader.start()
        Self.holdUp(seconds: 1)
        let frames = read.withLock { $0 }.joined(separator: "\n")
        #expect(frames.contains("__semwait_signal") || frames.contains("nanosleep"), "not the sleep's frames: \(frames)")
        #expect(frames.contains("sleepForTimeInterval"), "\(frames)")
    }

    /// The main thread held up past the limit: a stall told from the watchdog's thread with a stack, then its end once
    /// it answers again. (The other tests of this process use the main thread too: theirs may be told as well; which
    /// one is told when is `StallWatch`'s tests', and the stack the test above's.)
    @MainActor @Test func aMainThreadHeldUpIsToldThenItsEnd() async throws {
        let lines = OSAllocatedUnfairLock(initialState: [String]())
        let watchdog = MainThreadWatchdog(limit: 0.3, every: 0.1) { line in lines.withLock { $0.append(line) } }
        try await Task.sleep(for: .milliseconds(200))
        Self.holdUp(seconds: 1)  // the main thread held up, as a hang holds it
        for _ in 0..<50 where !lines.withLock({ $0.contains { $0.hasPrefix("main thread answers again after ") } }) {
            try await Task.sleep(for: .milliseconds(100))
        }
        let told = lines.withLock { $0 }
        withExtendedLifetime(watchdog) {}
        #expect(told.contains { $0.hasPrefix("main thread stalled: no answer for ") }, "\(told)")
        #expect(told.contains { $0.hasPrefix("main thread stack while stalled (") && $0.contains("\n") }, "\(told)")
        #expect(told.contains { $0.hasPrefix("main thread answers again after ") }, "\(told)")
    }

    /// Holds up the calling thread (a test's own: no shipped code waits on the main one).
    static func holdUp(seconds: TimeInterval) { Thread.sleep(forTimeInterval: seconds) }
}
