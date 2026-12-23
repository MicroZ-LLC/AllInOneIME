import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Foundation
import Testing

@Suite(.serialized)
@MainActor
struct FollowupCClipboardHangTests {
    nonisolated static let limit: TimeInterval = 0.3

    static func texts(_ recorder: ClipboardRecorder) -> [String] { recorder.store.items.map(\.text) }

    static func hangARead(_ hold: FollowupCHold) async throws {
        var first: Task<Int?, Never>?
        let started = await AuditCWait.untilStarted({ hold.isWaiting }) {
            first = Task.detached {
                await ClipboardReader.read(within: Self.limit) {
                    hold.wait()
                    return 1
                }
            }
        }
        #expect(started, "the read never started")
        let answer = await first?.value
        #expect(answer == nil, "a read that hangs answered \(String(describing: answer)) at its limit")
        await AuditCWait.settle(200)
        try #require(hold.isWaiting, "the read was let go before its time was up")
    }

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

        let started = await AuditCWait.untilStarted({ pasteboard.isHanging }) {
            pasteboard.copy("copied in a frozen app", hangs: true)
            #expect(recorder.poll(limit: 20) == .reading)
        }
        try #require(started, "its text never read")
        await AuditCWait.settle(Int(Self.limit * 1_000) + 300)
        try #require(pasteboard.isHanging, "the read was let go before its time was up")

        recorder.readLimit = 30
        pasteboard.copy("copied after it")
        let recorded = await AuditCWait.eventually(within: 30) {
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

    @Test func aReadAfterOneThatHangsPastItsLimitIsAnswered() async throws {
        let hold = FollowupCHold()
        defer { hold.open() }
        try await Self.hangARead(hold)
        let asked = Date()
        let second = await ClipboardReader.read(within: 30) { 2 }
        let waited = Date().timeIntervalSince(asked)
        let hungMeanwhile = hold.isWaiting
        hold.open()
        #expect(second == 2 && hungMeanwhile, """
            a read asked for after one past its limit answered \(String(describing: second)) after \
            \(String(format: "%.2f", waited)) s (given 30 s), the read before it \(hungMeanwhile ? "still hanging" : "done")
            """)
    }

    @Test func aSnapshotIsTakenWhileAnEarlierReadHangs() async throws {
        let pasteboard = AuditCClipboardReaderTests.pasteboard()
        defer { pasteboard.releaseGlobally() }
        pasteboard.setString("put back after the paste", forType: .string)
        let hold = FollowupCHold()
        defer { hold.open() }
        try await Self.hangARead(hold)
        let snapshot = await ClipboardSnapshot.take(pasteboard, access: .allowed, within: 30)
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

final class FollowupCHold: Sendable {
    private let opened = DispatchSemaphore(value: 0)
    private let state = Locked(initialState: (waiting: 0, open: false))

    var isWaiting: Bool { state.withLock { $0.waiting > 0 } }

    func wait() {
        let open = state.withLock { state -> Bool in
            if !state.open { state.waiting += 1 }
            return state.open
        }
        guard !open else { return }
        _ = opened.wait(timeout: .now() + 120)
        state.withLock { $0.waiting -= 1 }
    }

    func open() {
        let waiting = state.withLock { state -> Int in
            defer { state.open = true }
            return state.open ? 0 : state.waiting
        }
        for _ in 0..<waiting { opened.signal() }
    }
}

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

    func copy(_ text: String, hangs: Bool = false) {
        locked.withLock { state in
            (state.text, state.hangs) = (text, hangs)
            state.changeCount += 1
        }
    }

    func letGo() { hold.open() }

    var isHanging: Bool { hold.isWaiting }
    var lateAnswers: Int { locked.withLock { $0.lateAnswers } }
}
