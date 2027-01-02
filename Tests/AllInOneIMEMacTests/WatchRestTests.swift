@testable import AllInOneIMEMac
import Foundation
import os
import Testing

@Suite(.serialized)
struct WatchRestTests {

    @Test func theWatchRestsOnlyOnceTheMainThreadAnsweredAndFellAsleep() {
        var rest = WatchRest()
        #expect(!rest.startsNow(), "nothing known of the main thread yet")
        rest.fellAsleep()
        #expect(!rest.startsNow(), "asleep, but it hasn't answered: its queue may be held up")
        #expect(!rest.wokeUp(), "it wasn't resting")
        rest.answered()
        #expect(!rest.startsNow(), "answered, but still at work: a hang after the answer has to be seen")
        rest.fellAsleep()
        #expect(rest.startsNow() && rest.isResting)
    }

    @Test func wakingEndsTheRestAndAsksForANewAnswer() {
        var rest = WatchRest()
        rest.answered()
        rest.fellAsleep()
        #expect(rest.startsNow())
        #expect(rest.wokeUp(), "the ticks have to start again")
        #expect(!rest.isResting)
        rest.fellAsleep()
        #expect(!rest.startsNow(), "the answer before the wake says nothing of the work after it")
    }

    @MainActor @Test func theTicksStopWhileTheMainThreadSleepsAndAStallAfterwardsIsTold() async throws {
        let ticks = OSAllocatedUnfairLock(initialState: 0), told = OSAllocatedUnfairLock(initialState: [String]())
        let watchdog = MainThreadWatchdog(limit: 0.5, again: [], brief: 0.2, every: 0.05, clock: {
            if !Thread.isMainThread { ticks.withLock { $0 += 1 } }
            return ProcessInfo.processInfo.systemUptime
        }, report: { line in told.withLock { $0.append(line) } })
        var fewest = Int.max
        for _ in 0..<20 where fewest > 5 {
            let before = ticks.withLock { $0 }
            try await Task.sleep(for: .seconds(1))
            fewest = min(fewest, ticks.withLock { $0 } - before)
        }
        #expect(fewest <= 5, "at least \(fewest) ticks a second, of 20, with the main thread asleep")

        MainThreadWatchdogTests.holdUp(seconds: 1.5)
        for _ in 0..<100 where !told.withLock({ $0.contains { $0.hasPrefix(AuditEWatchdogTests.answersPrefix) } }) {
            try await Task.sleep(for: .milliseconds(100))
        }
        withExtendedLifetime(watchdog) {}
        let lines = told.withLock { $0 }
        #expect(lines.contains { $0.hasPrefix(AuditEWatchdogTests.stalledPrefix) }, "\(lines)")
        #expect(lines.contains { $0.hasPrefix(AuditEWatchdogTests.answersPrefix) }, "\(lines)")
    }
}
