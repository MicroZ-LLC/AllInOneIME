import AllInOneIMEMac
import Foundation
import Testing

/// A Settings save that cannot finish must neither keep the delegate on the main thread nor hold up
/// stopping script extensions and question sessions. Only the eventual completion needs to wait for all three.
struct QuitCleanupAcceptanceTests {
    @MainActor @Test func snapshotSavesOffMainBeforeQuitCompletes() {
        let running = DispatchGroup()
        running.enter()  // the child stopped
        running.enter()  // the save started
        let release = DispatchSemaphore(value: 0)
        let saved = DispatchSemaphore(value: 0)
        let finished = DispatchGroup()
        finished.enter()
        QuitCleanup.run([{ running.leave() }], snapshot: {
            #expect(Thread.isMainThread)
            return [{
                #expect(!Thread.isMainThread)
                running.leave()
                #expect(release.wait(timeout: .now() + 4) == .success)
                saved.signal()
            }]
        }) {
            #expect(saved.wait(timeout: .now()) == .success, "quit completed before the snapshot was saved")
            finished.leave()
        }
        // Let the main run loop deliver the snapshot, as AppKit does while waiting for the reply.
        func completed(_ group: DispatchGroup) -> Bool {
            let deadline = Date().addingTimeInterval(2)
            while group.wait(timeout: .now()) == .timedOut, Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            }
            return group.wait(timeout: .now()) == .success
        }
        #expect(completed(running), "the save held up stopping the child")
        #expect(finished.wait(timeout: .now()) == .timedOut)
        release.signal()
        #expect(completed(finished))
    }

    @MainActor @Test func stoppingChildrenDoesNotWaitForAStalledSave() async {
        let save = DispatchSemaphore(value: 0)
        let saved = DispatchSemaphore(value: 0)
        let stopped = DispatchGroup()
        stopped.enter()
        stopped.enter()
        let finished = DispatchSemaphore(value: 0)
        let started = ContinuousClock.now
        QuitCleanup.run([
            {
                #expect(!Thread.isMainThread)
                _ = save.wait(timeout: .now() + 3)
                saved.signal()
            },
            {
                #expect(!Thread.isMainThread)
                stopped.leave()
            },
            {
                #expect(!Thread.isMainThread)
                stopped.leave()
            }
        ]) {
            #expect(saved.wait(timeout: .now()) == .success, "quit completed before the save")
            #expect(stopped.wait(timeout: .now()) == .success, "quit completed before children were stopped")
            finished.signal()
        }
        #expect(started.duration(to: .now) < .seconds(1), "the delegate waited for the save")
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            DispatchQueue.global().async {
                #expect(stopped.wait(timeout: .now() + 1) == .success, "the save held up stopping children")
                #expect(finished.wait(timeout: .now()) == .timedOut, "cleanup finished before the save was released")
                save.signal()
                #expect(finished.wait(timeout: .now() + 2) == .success)
                done.resume()
            }
        }
    }

    @Test func theDelegateDefersTerminationAndRepliesWhenCleanupIsDone() throws {
        let main = try InputMenuWritesTests.source("main.swift")
        let delegate = try #require(InputMenuWritesTests.body(of: "applicationShouldTerminate", in: main))
        #expect(delegate.contains(".terminateLater"))
        #expect(delegate.contains("reply(toApplicationShouldTerminate:"))
        let last = InputMenuWritesTests.body(of: "applicationWillTerminate", in: main) ?? ""
        for blocking in ["SettingsWindow.shared.save()", "concurrentPerform(", ".flushNow()", ".wait("] {
            #expect(!delegate.contains(blocking))
            #expect(!last.contains(blocking))
        }
        let finish = try #require(InputMenuWritesTests.body(of: "finishQuit", in: main))
        #expect(finish.contains("QuitCleanup.run("))
        #expect(finish.contains("CommandRunner.stopAll()"))
        #expect(finish.contains("stopQuestionSessions()"))
        #expect(finish.contains("flushNow()"))
    }
}
