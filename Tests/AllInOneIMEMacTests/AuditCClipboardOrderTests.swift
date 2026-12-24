import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import Testing

@MainActor
struct AuditCClipboardOrderTests {
    @Test func aCopyLookedAtBeforeOurWriteIsRecordedBeforeTheSnapshotIsBack() async throws {
        let folder = try ClipboardHistoryRecordingTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (recorder, pasteboard, _) = AuditCClipboardRecorderOffMainTests.recorder(in: folder)
        recorder.readLimit = 30
        pasteboard.copy("copied just before the paste")
        #expect(recorder.poll(limit: 20) == .reading)
        let snapshot = await ClipboardReader.read(within: 30) { true }
        #expect(snapshot == true, "the snapshot's read not in time")
        #expect(AuditCClipboardRecorderOffMainTests.texts(recorder) == ["copied just before the paste"],
                "not recorded before the snapshot was back: \(AuditCClipboardRecorderOffMainTests.texts(recorder))")
        pasteboard.copy("the paste's own", types: ["public.utf8-plain-text", "org.nspasteboard.TransientType"])
        await AuditCWait.settle(100)
        #expect(AuditCClipboardRecorderOffMainTests.texts(recorder) == ["copied just before the paste"])
    }
}
