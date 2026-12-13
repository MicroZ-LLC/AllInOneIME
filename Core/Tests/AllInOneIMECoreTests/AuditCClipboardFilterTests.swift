import Foundation
import Testing
@testable import AllInOneIMECore

/// F7/H11: a key typed while ⏎'s rows of a long clipboard history are on their way waits for them on the session's
/// thread (`ClipboardFilter.Index.rowsNow`, from `InputSession.clipboardBeforeKey`): on the Mac the main thread, where a
/// wait freezes typing in every app. The rows are found by a task on Swift's cooperative threads; when all of those are
/// taken (blocked elsewhere), that task never runs, and the wait must still end, within a bound. When nothing holds
/// them, the rows are found as before.
@Suite(.serialized)
struct AuditCClipboardFilterTests {
    /// A history whose rows are found by their text and by their pinyin.
    static let rows: [ClipboardHistoryField.Row] = [
        .text("memo 1", copiedAt: nil), .text("你好世界", copiedAt: nil), .text("memo 2", copiedAt: nil),
        .text("git status", copiedAt: nil), .permission,
    ]

    /// Every cooperative thread taken: tasks at the priority the rows are found at (and below), each blocked until
    /// `release`. More of them than there are threads, so that none is left over; those that never got a thread run
    /// once released, and go at once.
    final class Hog: @unchecked Sendable {
        private let gate = DispatchSemaphore(value: 0)
        private let started = Locked(initialState: 0)
        let count: Int

        init() {
            count = 2 * ProcessInfo.processInfo.activeProcessorCount + 8
        }

        /// Starts them, then waits until no more of them get a thread (at most 3 s). How many are running.
        @discardableResult
        func occupy() -> Int {
            for index in 0..<count {
                let priority: TaskPriority = index < count - 4 ? .userInitiated : (index % 2 == 0 ? .medium : .utility)
                Task.detached(priority: priority) { [self] in
                    started.withLock { $0 += 1 }
                    Self.block(gate)
                }
            }
            var running = 0, steady = 0
            let deadline = Date().addingTimeInterval(3)
            while Date() < deadline, steady < 20 {
                Thread.sleep(forTimeInterval: 0.01)
                let now = started.withLock { $0 }
                steady = now == running && now > 0 ? steady + 1 : 0
                running = now
            }
            return running
        }

        /// Lets every one of them go, those still waiting for a thread too.
        func release() {
            for _ in 0..<count { gate.signal() }
        }

        /// A cooperative thread held on `gate`: what a blocking call elsewhere in the process does to it.
        private static func block(_ gate: DispatchSemaphore) {
            _ = gate.wait(timeout: .now() + 30)
        }
    }

    /// `body` on a thread of its own, as the main thread would call it: signalled once it returned.
    static func onThread(_ body: @escaping @Sendable () -> Void) -> DispatchSemaphore {
        let done = DispatchSemaphore(value: 0)
        Thread {
            body()
            done.signal()
        }.start()
        return done
    }

    /// `index.rowsNow(filter)` tried until it finds `expected`, for at most 5 s: a call once the threads are free again
    /// (the keys and the rows may take a moment to be found then).
    static func eventually(_ index: ClipboardFilter.Index, _ filter: String, finds expected: [Int]) -> Bool {
        let deadline = Date().addingTimeInterval(5)
        repeat {
            if index.rowsNow(filter) == expected { return true }
            Thread.sleep(forTimeInterval: 0.05)
        } while Date() < deadline
        return false
    }

    /// With the cooperative threads free, what `rowsNow` finds is what the filter keeps, by the rows' places, as today.
    @Test func rowsNowFindsTheRowsAFilterKeeps() async throws {
        let index = ClipboardFilter.Index(Self.rows, language: "en")
        // The keys worked out (as they are by the time a key comes after ⏎), however long the first pinyin takes.
        #expect(await index.rows("memo") == [0, 2])
        #expect(index.rowsNow("memo") == [0, 2])
        #expect(index.rowsNow("nihao") == [1])
        #expect(index.rowsNow("nhsj") == [1])
        #expect(index.rowsNow("STATUS") == [3])
        #expect(index.rowsNow("zz").isEmpty)
    }

    /// Every cooperative thread blocked elsewhere: the task that finds the rows can't run, and `rowsNow`, called on a
    /// thread of its own as the main thread calls it, still comes back within 2 s (the rows found so far, or none).
    /// Today it waits on a semaphore for that task with no limit.
    @Test func rowsNowComesBackWhenEveryCooperativeThreadIsTaken() throws {
        let index = ClipboardFilter.Index(Self.rows, language: "en")
        // The keys worked out first: what is left to wait for is only the task that finds the rows.
        #expect(Self.eventually(index, "memo", finds: [0, 2]))
        let hog = Hog()
        let running = hog.occupy()
        let found = Locked<[Int]?>(initialState: nil)
        let done = Self.onThread {
            let rows = index.rowsNow("memo")
            found.withLock { $0 = rows }
        }
        let cameBack = done.wait(timeout: .now() + 2) == .success
        hog.release()
        #expect(cameBack, "rowsNow waited more than 2 s with the cooperative threads taken (\(running) of \(hog.count) hogs running)")
        // Whatever it found then: rows the filter keeps, never one it doesn't.
        if cameBack, let rows = found.withLock({ $0 }) {
            #expect(Set(rows).isSubset(of: [0, 2]), "\(rows)")
        }
        // Released, a call still waiting comes back (so the process goes on), and later ones find the rows as before.
        #expect(cameBack || done.wait(timeout: .now() + 10) == .success)
        #expect(Self.eventually(index, "memo", finds: [0, 2]))
    }

    /// The same before the keys are worked out: the history read from scratch while every cooperative thread is
    /// taken, so neither the keys nor the rows can be found. `rowsNow` still comes back within 2 s, with none.
    @Test func rowsNowComesBackWhenTheKeysCantBeWorkedOut() throws {
        let hog = Hog()
        let running = hog.occupy()
        let index = ClipboardFilter.Index(Self.rows, language: "en")
        let found = Locked<[Int]?>(initialState: nil)
        let done = Self.onThread {
            let rows = index.rowsNow("memo")
            found.withLock { $0 = rows }
        }
        let cameBack = done.wait(timeout: .now() + 2) == .success
        hog.release()
        #expect(cameBack, "rowsNow waited more than 2 s for keys never worked out (\(running) of \(hog.count) hogs running)")
        if cameBack, let rows = found.withLock({ $0 }) {
            #expect(Set(rows).isSubset(of: [0, 2]), "\(rows)")
        }
        #expect(cameBack || done.wait(timeout: .now() + 10) == .success)
        #expect(Self.eventually(index, "memo", finds: [0, 2]))
    }
}
