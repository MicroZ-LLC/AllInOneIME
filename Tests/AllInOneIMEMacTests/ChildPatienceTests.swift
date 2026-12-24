import Foundation
import Testing

struct ChildPatienceTests {
    @Test func aSlowChildThatGoesOnIsWaitedFor() {
        #expect(Self.endedAt(watchedFor: 1100) { $0 / 100 } == nil, "a picture each 100 s")
    }

    @Test func aChildThatStopsIsEndedAfterTheQuietTime() {
        #expect(Self.endedAt(watchedFor: 1100) { _ in 0 } == 180, "it never drew")
        #expect(Self.endedAt(watchedFor: 1100) { $0 < 170 ? 0 : 1 } == 350, "it stopped after its first picture at 170 s")
    }

    @Test func aChildThatNeverEndsMeetsTheUpperLimit() {
        #expect(Self.endedAt(watchedFor: 2000) { $0 } == 1200)
    }

    static func endedAt(watchedFor seconds: Int, progress: (Int) -> Int) -> Int? {
        let start = Date(timeIntervalSince1970: 0)
        var patience = ChildPatience(quiet: 180, atMost: 1200, now: start)
        for second in 1...seconds where patience.isOver(progress: progress(second), now: start.addingTimeInterval(Double(second))) {
            return second
        }
        return nil
    }
}
