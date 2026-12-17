import AllInOneIMEMac
import Foundation
import Testing

/// A read waiting behind a hung read, on the old queue, must not run beside a read on the new queue. Read X hangs past
/// its limit, so the reads after it go on a new queue. Read W was queued behind X before that, so it waits on the old
/// queue. When X ends, W must still wait for the read on the new queue (Y): two clipboard reads at once can crash.
@Suite(.serialized)
struct ClipboardReaderQueueOrderTests {
    /// Counts the bodies running now, and the most there ever were at once.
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

        // X: runs 1.0 s, its limit is 0.3 s. It is on the queue first. It is not counted: a read
        // past its limit is meant to run on beside the reads on the new queue.
        async let x: String? = ClipboardReader.read(within: 0.3) { Thread.sleep(forTimeInterval: 1.0); return "X" }
        try? await Task.sleep(for: .milliseconds(100))

        // W: queued right after X, so it waits on the old queue. Its limit is long.
        async let w: String? = ClipboardReader.read(within: 5) { overlap.run(sleeping: 0.2, returning: "W") }

        // Y: starts after X's limit has passed, so it goes on the new queue, and runs 1.5 s. X ends at about 1.0 s,
        // while Y is still running.
        try? await Task.sleep(for: .milliseconds(500))
        async let y: String? = ClipboardReader.read(within: 5) { overlap.run(sleeping: 1.5, returning: "Y") }

        let (xValue, wValue, yValue) = await (x, w, y)

        #expect(xValue == nil)
        #expect(wValue == "W")
        #expect(yValue == "Y")
        #expect(overlap.most == 1, "W (old queue) ran at the same time as Y (new queue)")
    }
}
