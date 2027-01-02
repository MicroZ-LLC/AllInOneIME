@testable import AllInOneIMEMac
import Foundation
import os
import Testing

@Suite(.serialized)
struct WatchRestTests {
    private enum Step { case enter, exit, wake, answer, sleep }

    private func rests(after steps: [Step]) -> Bool {
        var rest = WatchRest()
        for step in steps {
            switch step {
            case .enter: _ = rest.entered()
            case .exit: rest.exited()
            case .wake: _ = rest.wokeUp()
            case .answer: rest.answered()
            case .sleep: rest.fellAsleep()
            }
        }
        return rest.startsNow()
    }

    @Test func theWatchRestsOnlyOnceTheMainThreadAnsweredAndFellAsleep() {
        #expect(!rests(after: [.enter]), "nothing known of the main thread yet")
        #expect(!rests(after: [.enter, .sleep]), "asleep, but it has never answered")
        #expect(!rests(after: [.enter, .wake, .answer]), "answered, but still at work: a hang after the answer has to be seen")
        #expect(rests(after: [.enter, .wake, .answer, .sleep]))
        #expect(rests(after: [.enter, .wake, .answer, .exit, .enter, .sleep]), "AppKit leaves and enters its loop for each event")
    }

    @Test func aLoopInsideAnotherNeedsAnAnswerOfItsOwn() {
        let asleep: [Step] = [.enter, .wake, .answer, .sleep]
        #expect(!rests(after: asleep + [.wake, .enter, .sleep]), "the work that started the inner loop may hold the main queue up")
        #expect(rests(after: asleep + [.wake, .enter, .wake, .answer, .sleep]))
        #expect(!rests(after: asleep + [.wake, .enter, .sleep, .exit]), "back at work")
    }

    @Test func wakingEndsTheRest() {
        var rest = WatchRest(insideRunLoop: true)
        rest.answered()
        rest.fellAsleep()
        let rested = rest.startsNow(), restarts = rest.wokeUp(), resting = rest.isResting, again = rest.wokeUp()
        #expect(rested && restarts, "the ticks have to start again")
        #expect(!resting && !again)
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
