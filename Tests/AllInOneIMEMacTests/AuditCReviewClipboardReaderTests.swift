import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import Testing

/// The review of 0.7.8's freeze audit, part C: `ClipboardReader` runs one read at a time on one queue, and answers nil to
/// a read not done within its limit. A read queued behind one still running whose limit passes before its turn is
/// answered nil then, and must never run its body afterwards: nobody waits for what it reads any more, and each such
/// read left to run holds every read after it up (an app slow to hand its data over, asked again for nothing).
@Suite(.serialized)
@MainActor
struct AuditCReviewClipboardReaderTests {
    /// A read held on the queue (about half a second: an app slow to hand its data over); behind it a read given 0.05 s,
    /// answered nil at its limit. Once the first is done and the queue has moved on, the second's body hasn't run.
    @Test func aReadWhoseLimitPassedBeforeItsTurnNeverRuns() async {
        let gate = AuditCGate()
        defer { gate.open() }
        let started = Locked(initialState: false), late = AuditCRuns()
        let first = Task.detached {
            await ClipboardReader.read(within: 2) {
                started.withLock { $0 = true }
                gate.wait()
                return 1
            }
        }
        #expect(await AuditCWait.eventually { started.withLock { $0 } }, "the first read never started")
        let asked = Date()
        let second = await ClipboardReader.read(within: 0.05) {
            late.ran()
            return 2
        }
        let waited = Date().timeIntervalSince(asked)
        #expect(second == nil, "answered \(String(describing: second)) though the read before it still ran")
        #expect(waited < 1, "waited \(waited) s for a read given 0.05 s")

        try? await Task.sleep(for: .milliseconds(400))
        gate.open()
        #expect(await first.value == 1, "the first read not done in time")
        // The queue at the second read's turn, and past it.
        let after = await ClipboardReader.read(within: 2) { 3 }
        #expect(after == 3)
        await AuditCWait.settle()
        #expect(late.count == 0, "the read answered nil at its limit ran its body \(late.count) time(s) once the queue got to it")
    }
}
