import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import Testing

/// TerminalPaste's write rule with the clipboard read off the main thread: before each write of ours, clipboard history
/// looks at the clipboard (`TerminalPaste.lookBeforeWrite`: a poll), then the paste takes its snapshot of the clipboard
/// through the same reader (`ClipboardSnapshot.take(_:access:within:)`) and writes once it is back. The look's read is
/// ahead of the snapshot's on the reader's one queue, and what it found is handed to the main thread before the
/// snapshot is: the copy made just before the paste is recorded before our write, never taken for one replaced meanwhile.
@MainActor
struct AuditCClipboardOrderTests {
    @Test func aCopyLookedAtBeforeOurWriteIsRecordedBeforeTheSnapshotIsBack() async throws {
        let folder = try ClipboardHistoryRecordingTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (recorder, pasteboard, _) = AuditCClipboardRecorderOffMainTests.recorder(in: folder)
        pasteboard.copy("copied just before the paste")
        #expect(recorder.poll(limit: 20) == .reading)
        // The snapshot's read, after the look's on the reader's queue.
        let snapshot = await ClipboardReader.read(within: 2) { true }
        #expect(snapshot == true, "the snapshot's read not in time")
        #expect(AuditCClipboardRecorderOffMainTests.texts(recorder) == ["copied just before the paste"],
                "not recorded before the snapshot was back: \(AuditCClipboardRecorderOffMainTests.texts(recorder))")
        // Our write, then: the copy stays recorded.
        pasteboard.copy("the paste's own", types: ["public.utf8-plain-text", "org.nspasteboard.TransientType"])
        await AuditCWait.settle(100)
        #expect(AuditCClipboardRecorderOffMainTests.texts(recorder) == ["copied just before the paste"])
    }
}
