import AllInOneIMEMac
import Foundation
import Testing

struct UseAfterClickTests {
    private func isSeen(presses: [(time: TimeInterval, clicks: Int)] = [], lastKey: TimeInterval = 40, lastPress: TimeInterval = 99.9) -> Bool {
        var use = UseAfterClick(from: 100, doubleClick: 0.5)
        for press in presses { use.pressed(at: press.time, clicks: press.clicks) }
        return use.isSeen(lastKey: lastKey, lastPress: lastPress)
    }

    @Test func whatChoseTheTaskIsNotAUse() {
        #expect(!isSeen())
        #expect(!isSeen(presses: [(99.9, 1)]))
        #expect(!isSeen(lastKey: 99.99, lastPress: 40))
    }

    @Test(arguments: [100.01, 100.3, 100.7, 104]) func aKeyOrAClickCountsFromTheStart(time: TimeInterval) {
        #expect(isSeen(lastKey: time))
        #expect(isSeen(presses: [(time, 1)]))
        #expect(isSeen(presses: [(time, 1), (time + 0.2, 2)]), "a double click elsewhere")
    }

    @Test func theSecondClickOfADoubleClickOnTheTaskIsNotAUse() {
        #expect(!isSeen(presses: [(100.2, 2)], lastPress: 100.1))
        #expect(isSeen(presses: [(100.2, 2), (100.4, 1)]))
        #expect(isSeen(presses: [(100.8, 2)]))
    }

    @Test func aClickOnlyTheCountersTellOfCountsOnceItIsNoDoubleClick() {
        #expect(!isSeen(lastPress: 100.4))
        #expect(isSeen(lastPress: 100.6))
    }
}
