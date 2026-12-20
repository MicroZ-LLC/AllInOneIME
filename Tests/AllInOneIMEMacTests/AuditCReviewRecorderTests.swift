import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import Testing

@Suite(.serialized)
@MainActor
struct AuditCReviewRecorderTests {
    final class Frontmost {
        var app: String? = "com.apple.TextEdit"
    }

    static func recorder(in folder: URL, secure: AuditCFlag, front: Frontmost) -> (ClipboardRecorder, AuditCSlowPasteboard) {
        let pasteboard = AuditCSlowPasteboard()
        let store = ClipboardHistoryStore.loaded(url: folder.appendingPathComponent("clipboard-history.json"))
        let recorder = ClipboardRecorder(source: pasteboard, store: store, secureInput: { secure.value },
                                         frontmostApp: { front.app })
        recorder.readLimit = 2
        recorder.imageWork = { prepare, done in done(prepare()) }
        return (recorder, pasteboard)
    }

    static func texts(_ recorder: ClipboardRecorder) -> [String] { recorder.store.items.map(\.text) }

    static func looksUntilDecided(_ recorder: ClipboardRecorder) async {
        _ = await AuditCWait.eventually { recorder.poll(limit: 20) != .reading }
        await AuditCWait.settle()
        recorder.poll(limit: 20)
    }

    @Test func aCopyInAPasswordManagerDuringASlowReadIsNeverRecorded() async throws {
        let folder = try ClipboardHistoryRecordingTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let front = Frontmost()
        let (recorder, pasteboard) = Self.recorder(in: folder, secure: AuditCFlag(), front: front)
        pasteboard.hold()
        defer { pasteboard.release() }
        pasteboard.copy("a cell copied in Excel")
        #expect(recorder.poll(limit: 20) == .reading)
        #expect(await AuditCWait.eventually { pasteboard.textReads.count == 1 }, "its text never read")

        front.app = "com.apple.Passwords"
        try #require(PasswordManagers.contains(front.app), "\(front.app ?? "-") isn't taken for a password manager")
        pasteboard.copy("hunter2")
        recorder.poll(limit: 20)
        front.app = "com.apple.TextEdit"
        recorder.poll(limit: 20)
        pasteboard.release()
        await Self.looksUntilDecided(recorder)
        #expect(!Self.texts(recorder).contains("hunter2"),
                "the password copied in the password manager was recorded once the earlier read was done: \(Self.texts(recorder))")

        pasteboard.copy("fine")
        let recorded = await AuditCWait.eventually {
            recorder.poll(limit: 20)
            return Self.texts(recorder).first == "fine"
        }
        #expect(recorded, "the copy after it isn't recorded: \(Self.texts(recorder))")
    }

    @Test func aCopyDuringSecureInputDuringASlowReadIsNeverRecorded() async throws {
        let folder = try ClipboardHistoryRecordingTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let secure = AuditCFlag()
        let (recorder, pasteboard) = Self.recorder(in: folder, secure: secure, front: Frontmost())
        pasteboard.hold()
        defer { pasteboard.release() }
        pasteboard.copy("a cell copied in Excel")
        #expect(recorder.poll(limit: 20) == .reading)
        #expect(await AuditCWait.eventually { pasteboard.textReads.count == 1 }, "its text never read")

        secure.value = true
        pasteboard.copy("hunter2")
        recorder.poll(limit: 20)
        secure.value = false
        recorder.poll(limit: 20)
        pasteboard.release()
        await Self.looksUntilDecided(recorder)
        #expect(!Self.texts(recorder).contains("hunter2"),
                "the password copied during secure input was recorded once the earlier read was done: \(Self.texts(recorder))")

        pasteboard.copy("fine")
        let recorded = await AuditCWait.eventually {
            recorder.poll(limit: 20)
            return Self.texts(recorder).first == "fine"
        }
        #expect(recorded, "the copy after it isn't recorded: \(Self.texts(recorder))")
    }
}
