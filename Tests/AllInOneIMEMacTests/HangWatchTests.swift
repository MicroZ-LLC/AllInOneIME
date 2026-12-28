import Foundation
import os
import Testing
@testable import AllInOneIMEMac

struct HangWatchTests {
    private static let interval: TimeInterval = 0.02
    private static let patience: TimeInterval = 0.2
    private static let hang = patience * 5

    static func stall(for time: TimeInterval) { Thread.sleep(forTimeInterval: time) }

    @Test func anAppWhoseMainThreadHangsIsEnded() async {
        await #expect(processExitsWith: .signal(SIGABRT)) {
            let watch = HangWatch(every: 0.02, patience: 0.2)
            HangWatchTests.stall(for: 30)
            watch.end()
        }
    }

    @Test func aHangIsToldOnce() async throws {
        let told = OSAllocatedUnfairLock(initialState: 0)
        let watch = HangWatch(every: Self.interval, patience: Self.patience) { told.withLock { $0 += 1 } }
        for _ in 0..<500 where told.withLock({ $0 }) == 0 { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .seconds(Self.hang))
        #expect(told.withLock { $0 } == 1)
        watch.end()
    }

    @Test func aLivingMainThreadIsNotTakenForAHungOne() async throws {
        let told = OSAllocatedUnfairLock(initialState: 0)
        let watch = HangWatch(every: 0.3, patience: 3) { told.withLock { $0 += 1 } }
        await withCheckedContinuation { done in
            Thread {
                for _ in 0..<200 {
                    watch.mainThreadIsAlive()
                    Thread.sleep(forTimeInterval: 0.02)
                }
                done.resume()
            }.start()
        }
        #expect(told.withLock { $0 } == 0)
        for _ in 0..<500 where told.withLock({ $0 }) == 0 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(told.withLock { $0 } == 1)
        watch.end()
    }

    @Test func newsWaitsWhileAHangIsDealtWith() async throws {
        let steps = OSAllocatedUnfairLock(initialState: [String]())
        let watch = HangWatch(every: Self.interval, patience: Self.patience) {
            steps.withLock { $0.append("hung") }
            Thread.sleep(forTimeInterval: 0.5)
            steps.withLock { $0.append("dealt with") }
        }
        for _ in 0..<2000 where steps.withLock({ $0.isEmpty }) { try await Task.sleep(for: .milliseconds(5)) }
        watch.mainThreadIsAlive()
        steps.withLock { $0.append("news") }
        #expect(steps.withLock { $0 } == ["hung", "dealt with", "news"])
        watch.end()
    }

    @Test func tenSecondsOfSilenceAreAHangHoweverFewChecksCame() {
        var silence = Silence(at: 100)
        #expect([101, 104, 107, 109.9, 110, 111].map { silence.isAHang(at: $0, patience: HangWatch.patience) } == [false, false, false, false, true, false])
    }

    @Test func anAppThatWasPausedHasTimeToSpeak() {
        var silence = Silence(at: 100)
        #expect([101, 102, 160, 160.5, 161.5].map { silence.isAHang(at: $0, patience: HangWatch.patience) } == [false, false, false, false, true])
    }

    @Test func aHungAppIsEndedBeforeItsLockPassesKeysBehindTheCover() {
        #expect(HangWatch.patience + HangWatch.checkEvery < KeyboardLockState.heldWithoutNews)
    }

    @Test func nothingIsToldAfterTheEnd() async throws {
        let told = OSAllocatedUnfairLock(initialState: 0)
        let watch = HangWatch(every: Self.interval, patience: Self.patience) { told.withLock { $0 += 1 } }
        watch.end()
        try await Task.sleep(for: .seconds(Self.hang))
        #expect(told.withLock { $0 } == 0)
    }
}
