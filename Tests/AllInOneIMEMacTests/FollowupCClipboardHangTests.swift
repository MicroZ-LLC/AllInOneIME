import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Foundation
import Testing

/// Follow-up C of 0.7.8's freeze audit (the review of #313): the clipboard is read off the main thread, one read at a
/// time on one queue (`ClipboardReader`), each given a time (`ClipboardRecorder.readLimit`, `read(within:)`'s limit). A
/// read that doesn't come back (an app owning the clipboard frozen: macOS itself gives up only after about a minute)
/// held everything behind it for as long: clipboard history recorded nothing more (`reading` stayed true), and every
/// later read through the reader (`ClipboardSnapshot.take`, the paste's snapshot; ⌃V's) waited behind it on the same
/// queue until its own limit, and answered nil. Once a read's time is up, it must hold nothing up any more: a later copy
/// is read and recorded while it still hangs, a later read answers with its value within its own limit; and the hung
/// read's late answer, when it comes, is dropped. (A second read through the Pasteboard Manager on another thread runs
/// fine while one hangs: checked on a real Mac.)
///
/// Every hang here is let go at the test's end (a `defer`), within about two seconds, and never lasts past three: the
/// reader's queue is the whole test process's.
@Suite(.serialized)
@MainActor
struct FollowupCClipboardHangTests {
    /// The time a read is given here: short, so that a read is clearly past it while it still hangs.
    nonisolated static let limit: TimeInterval = 0.3

    static func texts(_ recorder: ClipboardRecorder) -> [String] { recorder.store.items.map(\.text) }

    /// A read on the reader's queue that hangs until `hold` is opened, answered nil at `limit`: returned once it is
    /// clearly past its limit, still hanging.
    static func hangARead(_ hold: FollowupCHold) async throws {
        let first = Task.detached {
            await ClipboardReader.read(within: Self.limit) {
                hold.wait()
                return 1
            }
        }
        #expect(await AuditCWait.eventually { hold.isWaiting }, "the read never started")
        let answer = await first.value
        #expect(answer == nil, "a read that hangs answered \(String(describing: answer)) at its limit")
        await AuditCWait.settle(200)
        try #require(hold.isWaiting, "the read was let go before its time was up")
    }

    /// A copy whose read hangs (a frozen app's) is past its limit; the user copies something else meanwhile. That copy
    /// is read and recorded while the first read still hangs; once the first comes back at last, its answer isn't
    /// recorded: the history holds the later copy only.
    @Test func aCopyAfterAReadThatHangsPastItsLimitIsRecorded() async throws {
        let folder = try ClipboardHistoryRecordingTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let pasteboard = FollowupCHangingPasteboard()
        defer { pasteboard.letGo() }
        let store = ClipboardHistoryStore.loaded(url: folder.appendingPathComponent("clipboard-history.json"))
        let recorder = ClipboardRecorder(source: pasteboard, store: store, secureInput: { false },
                                         frontmostApp: { "com.apple.TextEdit" })
        recorder.readLimit = Self.limit
        recorder.imageWork = { prepare, done in done(prepare()) }

        pasteboard.copy("copied in a frozen app", hangs: true)
        #expect(recorder.poll(limit: 20) == .reading)
        try #require(await AuditCWait.eventually { pasteboard.isHanging }, "its text never read")
        await AuditCWait.settle(Int(Self.limit * 1_000) + 300)
        try #require(pasteboard.isHanging, "the read was let go before its time was up")

        pasteboard.copy("copied after it")
        let recorded = await AuditCWait.eventually(within: 1.2) {
            recorder.poll(limit: 20)
            return Self.texts(recorder).contains("copied after it")
        }
        let hungMeanwhile = pasteboard.isHanging
        #expect(recorded && hungMeanwhile, """
            the copy after a read past its limit (\(Self.limit) s) isn't recorded while that read still hangs: \
            \(Self.texts(recorder)), the read \(hungMeanwhile ? "still hanging" : "done")
            """)

        pasteboard.letGo()
        #expect(await AuditCWait.eventually { pasteboard.lateAnswers == 1 }, "the hung read never came back")
        await AuditCWait.settle()
        recorder.poll(limit: 20)
        await AuditCWait.settle()
        #expect(!Self.texts(recorder).contains("copied in a frozen app"), "the hung read's late answer was recorded: \(Self.texts(recorder))")
        #expect(Self.texts(recorder).first == "copied after it", "\(Self.texts(recorder))")
    }

    /// A read asked for after one that is past its limit and still running answers with its value within its own limit,
    /// not nil.
    @Test func aReadAfterOneThatHangsPastItsLimitIsAnswered() async throws {
        let hold = FollowupCHold()
        defer { hold.open() }
        try await Self.hangARead(hold)
        let asked = Date()
        let second = await ClipboardReader.read(within: 1) { 2 }
        let waited = Date().timeIntervalSince(asked)
        let hungMeanwhile = hold.isWaiting
        hold.open()
        #expect(second == 2 && hungMeanwhile, """
            a read asked for after one past its limit answered \(String(describing: second)) after \
            \(String(format: "%.2f", waited)) s (given 1 s), the read before it \(hungMeanwhile ? "still hanging" : "done")
            """)
    }

    /// The snapshot a paste of ours keeps to put back (`ClipboardSnapshot.take`), taken while an earlier read hangs past
    /// its limit, is taken: what is on the clipboard comes back.
    @Test func aSnapshotIsTakenWhileAnEarlierReadHangs() async throws {
        let pasteboard = AuditCClipboardReaderTests.pasteboard()
        defer { pasteboard.releaseGlobally() }
        pasteboard.setString("put back after the paste", forType: .string)
        let hold = FollowupCHold()
        defer { hold.open() }
        try await Self.hangARead(hold)
        let snapshot = await ClipboardSnapshot.take(pasteboard, access: .allowed, within: 1)
        let hungMeanwhile = hold.isWaiting
        hold.open()
        #expect(snapshot != nil && hungMeanwhile, """
            no snapshot taken while a read before it hangs past its limit (the read \
            \(hungMeanwhile ? "still hanging" : "done"))
            """)
        let text = snapshot?.items.first?.first { $0.type == .string }?.data
        #expect(snapshot == nil || text == Data("put back after the paste".utf8), "\(snapshot?.items.map { $0.map(\.type.rawValue) } ?? [])")
    }
}

/// Holds the threads that wait on it until it is opened, three seconds at most: a test that fails never leaves the
/// reader's queue held for long.
final class FollowupCHold: Sendable {
    private let opened = DispatchSemaphore(value: 0)
    private let state = Locked(initialState: (waiting: 0, open: false))

    /// Whether a thread waits on it now.
    var isWaiting: Bool { state.withLock { $0.waiting > 0 } }

    func wait() {
        let open = state.withLock { state -> Bool in
            if !state.open { state.waiting += 1 }
            return state.open
        }
        guard !open else { return }
        _ = opened.wait(timeout: .now() + 3)
        state.withLock { $0.waiting -= 1 }
    }

    /// Lets the waiting threads go, and any after them at once.
    func open() {
        let waiting = state.withLock { state -> Int in
            defer { state.open = true }
            return state.open ? 0 : state.waiting
        }
        for _ in 0..<waiting { opened.signal() }
    }
}

/// A pasteboard read from any thread whose text, for a copy made to hang (a frozen app's), doesn't come back until the
/// test lets it go (`FollowupCHold`: three seconds at most); any other copy's comes at once. Counted as the system counts
/// changes; the hung reads' answers once they came.
final class FollowupCHangingPasteboard: ClipboardSource, @unchecked Sendable {
    private struct State {
        var changeCount = 0
        var text: String?
        var hangs = false
        var lateAnswers = 0
    }

    private let locked = Locked(initialState: State())
    private let hold = FollowupCHold()

    var changeCount: Int { locked.withLock { $0.changeCount } }
    var access: ClipboardAccess { .allowed }
    var types: [String] { ["public.utf8-plain-text"] }
    func image() -> ClipboardImage? { nil }

    func text() -> String? {
        let (text, hangs) = locked.withLock { ($0.text, $0.hangs) }
        guard hangs else { return text }
        hold.wait()
        locked.withLock { $0.lateAnswers += 1 }
        return text
    }

    /// `text` copied; its reads hang where `hangs` says.
    func copy(_ text: String, hangs: Bool = false) {
        locked.withLock { state in
            (state.text, state.hangs) = (text, hangs)
            state.changeCount += 1
        }
    }

    /// The hung reads let go (and any later read of the copy that hangs comes at once).
    func letGo() { hold.open() }

    /// Whether a read of the copy that hangs is held now.
    var isHanging: Bool { hold.isWaiting }
    /// How many hung reads have come back.
    var lateAnswers: Int { locked.withLock { $0.lateAnswers } }
}
