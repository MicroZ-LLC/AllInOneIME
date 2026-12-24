import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Foundation
import Testing

@Suite(.serialized)
@MainActor
struct AuditCClipboardRecorderOffMainTests {
    static func recorder(in folder: URL, limit: TimeInterval? = 2, secure: AuditCFlag = AuditCFlag())
        -> (ClipboardRecorder, AuditCSlowPasteboard, AuditCKeptLater) {
        let pasteboard = AuditCSlowPasteboard()
        let store = ClipboardHistoryStore.loaded(url: folder.appendingPathComponent("clipboard-history.json"))
        let recorder = ClipboardRecorder(source: pasteboard, store: store, secureInput: { secure.value },
                                         frontmostApp: { "com.apple.TextEdit" })
        if let limit { recorder.readLimit = limit }
        recorder.imageWork = { prepare, done in done(prepare()) }
        let kept = AuditCKeptLater()
        recorder.keptLater = {
            kept.count += 1
            if !Thread.isMainThread { kept.offMain += 1 }
        }
        return (recorder, pasteboard, kept)
    }

    static func texts(_ recorder: ClipboardRecorder) -> [String] { recorder.store.items.map(\.text) }

    @Test func aSlowCopyNeverHoldsTheLook() async throws {
        let folder = try ClipboardHistoryRecordingTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (recorder, pasteboard, kept) = Self.recorder(in: folder)
        pasteboard.hold()
        defer { pasteboard.release() }
        pasteboard.copy("a cell copied in Excel")
        let asked = Date()
        #expect(recorder.poll(limit: 20) == .reading)
        let took = Date().timeIntervalSince(asked)
        #expect(took < 1, "the look waited \(took) s for the copy's data")
        #expect(await AuditCWait.eventually { pasteboard.textReads.count == 1 }, "its text never read")
        #expect(recorder.store.items.isEmpty, "recorded before its read was done")
        pasteboard.release()
        #expect(await AuditCWait.eventually { Self.texts(recorder) == ["a cell copied in Excel"] }, "\(Self.texts(recorder))")
        #expect(kept.count == 1 && kept.offMain == 0, "keptLater told \(kept.count) times, \(kept.offMain) off the main thread")
        #expect(pasteboard.readsOnMainThread == 0, "the clipboard read on the main thread")
        #expect(recorder.clipboardIsNewest, "the clipboard's copy isn't the newest kept")
    }

    @Test func aReadNotDoneWithinTheLimitIsNotRecorded() async throws {
        let folder = try ClipboardHistoryRecordingTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (recorder, pasteboard, kept) = Self.recorder(in: folder, limit: 0.05)
        pasteboard.hold()
        defer { pasteboard.release() }
        let started = await AuditCWait.untilStarted({ pasteboard.textReads.count == 1 }) {
            pasteboard.copy("a huge TIFF's caption")
            #expect(recorder.poll(limit: 20) == .reading)
        }
        #expect(started, "its text never read")
        await AuditCWait.settle(300)
        pasteboard.release()
        await AuditCWait.settle()
        #expect(recorder.store.items.isEmpty, "recorded after its time ran out: \(Self.texts(recorder))")
        #expect(kept.count == 0)

        recorder.readLimit = 30
        pasteboard.copy("copied after it")
        let recorded = await AuditCWait.eventually {
            recorder.poll(limit: 20)
            return Self.texts(recorder) == ["copied after it"]
        }
        #expect(recorded, "the copy after it isn't recorded: \(Self.texts(recorder))")
    }

    @Test func aCopyReplacedWhileItWasReadIsNotRecordedAsTheOldOne() async throws {
        let folder = try ClipboardHistoryRecordingTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (recorder, pasteboard, kept) = Self.recorder(in: folder)
        pasteboard.hold()
        defer { pasteboard.release() }
        pasteboard.copy("first")
        #expect(recorder.poll(limit: 20) == .reading)
        #expect(await AuditCWait.eventually { pasteboard.textReads.count == 1 }, "its text never read")
        pasteboard.copy("second")
        recorder.poll(limit: 20)
        pasteboard.copy("third")
        recorder.poll(limit: 20)
        pasteboard.release()
        await AuditCWait.settle(300)
        #expect(pasteboard.textReads == [1], "reads made at change counts \(pasteboard.textReads): a second started meanwhile")
        #expect(recorder.store.items.isEmpty, "recorded as the copy it was read as: \(Self.texts(recorder))")

        let recorded = await AuditCWait.eventually {
            recorder.poll(limit: 20)
            return Self.texts(recorder) == ["third"]
        }
        #expect(recorded, "the copy on the clipboard now isn't recorded: \(Self.texts(recorder))")
        #expect(pasteboard.textReads == [1, 3], "\(pasteboard.textReads)")
        #expect(kept.count == 1)
    }

    @Test func theRulesOfAnAtOnceReadHold() async throws {
        let folder = try ClipboardHistoryRecordingTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let secure = AuditCFlag()
        let (recorder, pasteboard, kept) = Self.recorder(in: folder, secure: secure)
        let skipped: [(text: String, types: [String], why: String)] = [
            ("hunter2", ["public.utf8-plain-text", "org.nspasteboard.ConcealedType"], "a password manager's"),
            ("Report.pdf", ["public.file-url", "public.utf8-plain-text"], "a file"),
            (" \n\t ", ["public.utf8-plain-text"], "blank"),
            (String(repeating: "a", count: ClipboardHistoryItem.maxLength + 1), ["public.utf8-plain-text"], "too long"),
        ]
        for copy in skipped {
            pasteboard.copy(copy.text, types: copy.types)
            let count = pasteboard.changeCount
            let read = await AuditCWait.eventually {
                recorder.poll(limit: 20)
                return pasteboard.wasRead(at: count)
            }
            #expect(read, "\(copy.why): never read")
            await AuditCWait.settle(100)
        }
        secure.value = true
        pasteboard.copy("hunter3")
        let outcome = recorder.poll(limit: 20)
        #expect(outcome == .secureInput || outcome == .reading, "\(outcome)")
        await AuditCWait.settle(100)
        secure.value = false
        recorder.poll(limit: 20)
        await AuditCWait.settle(100)
        #expect(recorder.store.items.isEmpty, "recorded: \(Self.texts(recorder).map { String($0.prefix(20)) })")

        pasteboard.copy("fine")
        let recorded = await AuditCWait.eventually {
            recorder.poll(limit: 20)
            return Self.texts(recorder) == ["fine"]
        }
        #expect(recorded, "\(Self.texts(recorder).map { String($0.prefix(20)) })")
        #expect(kept.count == 1)
        #expect(pasteboard.readsOnMainThread == 0, "the clipboard read on the main thread")
    }

    @Test func anImageIsReadOffTheMainThreadAndKept() async throws {
        let folder = try ClipboardHistoryRecordingTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (recorder, pasteboard, kept) = Self.recorder(in: folder)
        let shot = ClipboardHistoryRecordingTests.png(8, 8)
        pasteboard.copy(image: shot)
        #expect(recorder.poll(limit: 20) == .reading)
        #expect(await AuditCWait.eventually { recorder.store.items.first?.image != nil }, "the image isn't kept")
        let id = try #require(recorder.store.items.first?.image?.id)
        #expect(recorder.store.imageData(id) == shot.data)
        #expect(pasteboard.readsOnMainThread == 0, "the clipboard read on the main thread")
        #expect(kept.count == 1)
    }

    @Test func withoutALimitTheLookReadsAtOnce() throws {
        let folder = try ClipboardHistoryRecordingTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (recorder, pasteboard, kept) = Self.recorder(in: folder, limit: nil)
        #expect(recorder.readLimit == nil)
        pasteboard.copy("at once")
        #expect(recorder.poll(limit: 20) == .recorded)
        #expect(Self.texts(recorder) == ["at once"])
        #expect(pasteboard.readsOnMainThread > 0)
        #expect(kept.count == 0, "kept within the look: not told as kept later")
    }
}

final class AuditCSlowPasteboard: ClipboardSource, @unchecked Sendable {
    private struct State {
        var changeCount = 0
        var types: [String] = []
        var text: String?
        var image: ClipboardImage?
        var held = false
        var readsOnMain = 0
        var textReads: [Int] = []
        var readAt: Set<Int> = []

        mutating func note() {
            if Thread.isMainThread { readsOnMain += 1 }
            readAt.insert(changeCount)
        }
    }

    private let locked = Locked(initialState: State())

    var changeCount: Int { locked.withLock { $0.changeCount } }
    var access: ClipboardAccess { .allowed }

    var types: [String] {
        locked.withLock { state in
            state.note()
            return state.types
        }
    }

    func text() -> String? {
        let (text, held) = locked.withLock { state -> (String?, Bool) in
            state.note()
            state.textReads.append(state.changeCount)
            return (state.text, state.held)
        }
        if held {
            let deadline = Date().addingTimeInterval(2)
            while locked.withLock({ $0.held }), Date() < deadline { usleep(1_000) }
        }
        return text
    }

    func image() -> ClipboardImage? {
        locked.withLock { state in
            state.note()
            return state.image
        }
    }

    func copy(_ text: String?, types: [String] = ["public.utf8-plain-text"]) {
        locked.withLock { state in
            (state.text, state.types, state.image) = (text, types, nil)
            state.changeCount += 1
        }
    }

    func copy(image: ClipboardImage) {
        locked.withLock { state in
            (state.image, state.text, state.types) = (image, nil, ["public.png"])
            state.changeCount += 1
        }
    }

    func hold() { locked.withLock { $0.held = true } }
    func release() { locked.withLock { $0.held = false } }

    var readsOnMainThread: Int { locked.withLock { $0.readsOnMain } }
    var textReads: [Int] { locked.withLock { $0.textReads } }
    func wasRead(at count: Int) -> Bool { locked.withLock { $0.readAt.contains(count) } }
}

final class AuditCKeptLater {
    var count = 0
    var offMain = 0
}

final class AuditCFlag {
    var value = false
}
