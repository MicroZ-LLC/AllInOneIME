import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import Testing

/// The review of 0.7.8's freeze audit, part C: clipboard history's look skips a copy made during secure input or while a
/// password manager is frontmost (when it changed, or at the look before: `ClipboardRecorder`'s rule). With a time limit
/// (`readLimit`) a copy is read off the main thread, and the looks made while that read runs skip a new change (it is
/// looked at once the read is done), though they still move the look-before flags on. A copy made in a password manager,
/// or during secure input, while an earlier copy was still being read, must stay unrecorded once the user has left the
/// password manager or the password field by the time the read is done.
@Suite(.serialized)
@MainActor
struct AuditCReviewRecorderTests {
    /// The frontmost app, as a test sets it.
    final class Frontmost {
        var app: String? = "com.apple.TextEdit"
    }

    /// A recorder over a pasteboard whose reads may be held up (`AuditCSlowPasteboard`), with a 2-second limit, secure
    /// input as `secure` says and the frontmost app as `front` does; images made ready at once.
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

    /// Looks as the timer makes them once the read in flight is done, until one decides the copy on the clipboard (no
    /// longer `.reading`), 3 seconds at most; then a while for what was read to be handed back.
    static func looksUntilDecided(_ recorder: ClipboardRecorder) async {
        _ = await AuditCWait.eventually { recorder.poll(limit: 20) != .reading }
        await AuditCWait.settle()
        recorder.poll(limit: 20)
    }

    /// A copy made in a password manager (Apple's Passwords, which marks nothing) while an earlier copy, slow to come, is
    /// still being read; a look sees the password manager frontmost, the next one (the user back in TextEdit) doesn't.
    /// Once the earlier read is done, the password must not be recorded: copied while the password manager was frontmost,
    /// as an at-once read skips it (`ClipboardHistoryRecordingTests.notCopiedInAPasswordManager`). A copy after it is.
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
        recorder.poll(limit: 20)  // the earlier copy still being read
        front.app = "com.apple.TextEdit"
        recorder.poll(limit: 20)  // the user back in TextEdit, the read not done yet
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

    /// The same with secure input: a password copied while a password field had the keys, during a slow read of an
    /// earlier copy; a look sees secure input on, the next one (the field left) off. Never recorded.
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
        recorder.poll(limit: 20)  // the earlier copy still being read
        secure.value = false
        recorder.poll(limit: 20)  // the password field left, the read not done yet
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
