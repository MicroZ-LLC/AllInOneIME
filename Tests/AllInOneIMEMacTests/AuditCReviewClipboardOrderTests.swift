import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Foundation
import Testing

@Suite(.serialized)
@MainActor
struct AuditCReviewClipboardOrderTests {
    final class Allowed: ClipboardSource, @unchecked Sendable {
        let clipboard: SystemClipboard

        init(_ name: NSPasteboard.Name) { clipboard = SystemClipboard(name: name) }

        var changeCount: Int { clipboard.changeCount }
        var access: ClipboardAccess { .allowed }
        var types: [String] { clipboard.types }
        func text() -> String? { clipboard.text() }
        func image() -> ClipboardImage? { clipboard.image() }
    }

    @Test func aCopyBeforeOurPasteIsRecordedAndKeptAndOurWriteIsNot() async throws {
        let folder = try ClipboardHistoryRecordingTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("com.allinoneime.inputmethod.tests.review-order.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        let store = ClipboardHistoryStore.loaded(url: folder.appendingPathComponent("clipboard-history.json"))
        let recorder = ClipboardRecorder(source: Allowed(pasteboard.name), store: store, secureInput: { false },
                                         frontmostApp: { "com.apple.TextEdit" })
        recorder.readLimit = 2
        recorder.forget()

        pasteboard.clearContents()
        pasteboard.setString("copied just before the paste", forType: .string)
        #expect(recorder.poll(limit: 20) == .reading)
        let snapshot = await ClipboardSnapshot.take(pasteboard, access: .allowed, within: 2)
        #expect(AuditCClipboardRecorderOffMainTests.texts(recorder) == ["copied just before the paste"],
                "not recorded by the time the snapshot was back: \(AuditCClipboardRecorderOffMainTests.texts(recorder))")
        let kept = try #require(snapshot, "no snapshot taken")
        let keptText = kept.items.first?.first { $0.type == .string }.map { String(decoding: $0.data, as: UTF8.self) }
        #expect(keptText == "copied just before the paste", "the snapshot has \(kept.items.map { $0.map(\.type.rawValue) })")

        pasteboard.clearContents()
        let item = NSPasteboardItem()
        item.setString("the paste's own", forType: .string)
        item.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
        pasteboard.writeObjects([item])
        let ours = pasteboard.changeCount
        let decided = await AuditCWait.eventually { recorder.poll(limit: 20) != .reading }
        #expect(decided, "our write never looked at")
        await AuditCWait.settle()
        recorder.poll(limit: 20)
        #expect(pasteboard.changeCount == ours)
        #expect(AuditCClipboardRecorderOffMainTests.texts(recorder) == ["copied just before the paste"],
                "our write recorded: \(AuditCClipboardRecorderOffMainTests.texts(recorder))")
    }
}
