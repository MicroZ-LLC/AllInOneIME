import AllInOneIMEMac
import Foundation
import Testing

@Suite(.serialized)
struct ClipboardReaderQueueOrderTests {
    private final class Overlap: @unchecked Sendable {
        private let lock = NSLock()
        private var running = 0
        private(set) var maximum = 0

        func run<T>(sleeping seconds: TimeInterval, returning value: T) -> T {
            lock.withLock { running += 1; maximum = max(maximum, running) }
            Thread.sleep(forTimeInterval: seconds)
            lock.withLock { running -= 1 }
            return value
        }

        var most: Int { lock.withLock { maximum } }
    }

    @Test func aReadBehindAHungReadNeverRunsBesideOneOnTheNewQueue() async {
        let overlap = Overlap()

        async let x: String? = ClipboardReader.read(within: 0.3) { Thread.sleep(forTimeInterval: 1.0); return "X" }
        try? await Task.sleep(for: .milliseconds(100))

        async let w: String? = ClipboardReader.read(within: 5) { overlap.run(sleeping: 0.2, returning: "W") }

        try? await Task.sleep(for: .milliseconds(500))
        async let y: String? = ClipboardReader.read(within: 5) { overlap.run(sleeping: 1.5, returning: "Y") }

        let (xValue, wValue, yValue) = await (x, w, y)

        #expect(xValue == nil)
        #expect(wValue == "W")
        #expect(yValue == "Y")
        #expect(overlap.most == 1, "W (old queue) ran at the same time as Y (new queue)")
    }
}
