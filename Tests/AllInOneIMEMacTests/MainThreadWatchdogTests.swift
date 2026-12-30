import AllInOneIMEMac
import Foundation
import os
import Testing

struct MainThreadWatchdogTests {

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

    @MainActor @Test func theMainThreadsStackIsReadFromAnotherThreadAsItWaits() {
        let stack = MainThreadStack()
        let read = OSAllocatedUnfairLock(initialState: [String]())
        let waiting = DispatchSemaphore(value: 0), done = DispatchSemaphore(value: 0)
        let reader = Thread {
            _ = waiting.wait(timeout: .now() + 30)
            let deadline = Date().addingTimeInterval(30)
            repeat {
                let frames = MainThreadStack.symbols(stack.addresses())
                read.withLock { $0 = frames }
                if frames.contains(where: { $0.contains("semaphore_wait_trap") || $0.contains("semaphore_timedwait_trap") }) { break }
            } while Date() < deadline
            done.signal()
        }
        reader.start()
        waiting.signal()
        let answered = done.wait(timeout: .now() + 60)
        let frames = read.withLock { $0 }.joined(separator: "\n")
        #expect(answered == .success, "the reader never finished")
        #expect(frames.contains("semaphore_wait_trap") || frames.contains("semaphore_timedwait_trap"),
                "not the wait's frames: \(frames)")
        #expect(frames.contains("dispatch_semaphore_wait"), "the frames past the wait's aren't followed: \(frames)")
    }

    @MainActor @Test func aMainThreadHeldUpIsToldThenItsEnd() async throws {
        let lines = OSAllocatedUnfairLock(initialState: [String]())
        let watchdog = MainThreadWatchdog(limit: 0.3, every: 0.1) { line in lines.withLock { $0.append(line) } }
        try await Task.sleep(for: .milliseconds(200))
        Self.holdUp(seconds: 1)
        let awaited = ["main thread stack while stalled (", "main thread answers again after "]
        for _ in 0..<600 where !lines.withLock({ lines in awaited.allSatisfy { start in lines.contains { $0.hasPrefix(start) } } }) {
            try await Task.sleep(for: .milliseconds(100))
        }
        let told = lines.withLock { $0 }
        withExtendedLifetime(watchdog) {}
        #expect(told.contains { $0.hasPrefix("main thread stalled: no answer for ") }, "\(told)")
        #expect(told.contains { $0.hasPrefix("main thread stack while stalled (") && $0.contains("\n") }, "\(told)")
        #expect(told.contains { $0.hasPrefix("main thread answers again after ") }, "\(told)")
    }

    static func holdUp(seconds: TimeInterval) { Thread.sleep(forTimeInterval: seconds) }
}
