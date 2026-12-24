import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import Testing

@Suite(.serialized)
@MainActor
struct AuditCReviewClipboardReaderTests {
    @Test func aReadWhoseLimitPassedBeforeItsTurnNeverRuns() async {
        let gate = AuditCGate()
        defer { gate.open() }
        let started = Locked(initialState: false), late = AuditCRuns()
        let first = Task.detached {
            await ClipboardReader.read(within: 60) {
                started.withLock { $0 = true }
                gate.wait(atMost: 60)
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
        #expect(waited < 30, "waited \(waited) s for a read given 0.05 s")

        try? await Task.sleep(for: .milliseconds(400))
        gate.open()
        #expect(await first.value == 1, "the first read not done in time")
        let after = await ClipboardReader.read(within: 30) { 3 }
        #expect(after == 3)
        await AuditCWait.settle()
        #expect(late.count == 0, "the read answered nil at its limit ran its body \(late.count) time(s) once the queue got to it")
    }
}
