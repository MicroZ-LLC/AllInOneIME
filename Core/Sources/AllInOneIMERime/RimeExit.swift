import AllInOneIMECore
import Foundation

/// librime ended before the process exits. `exit()` (`NSApp.terminate`, the self-test's, a helper's) runs librime's
/// static destructors, which take its `Service` apart while its deployment thread may still be compiling: that thread
/// then crashed (SIGSEGV in `WorkspaceUpdate::Run`). So an exit waits for the deployment (and a sync of the learned
/// words, run on a queue of ours) and then finalizes librime, before those destructors run. `_exit` (the SIGTERM path)
/// runs neither.
extension RimeService {
    /// Registered once, after librime's `Service` exists (`start`), so it runs before that singleton is destroyed:
    /// handlers run in the reverse order of their registration.
    static let endsAtExit: Void = { _ = atexit { RimeService.endAtExit() } }()

    /// How long an exit waits for librime, all told (a start under way, the learned words' sync, the deployment and the
    /// finalizing), before it ends the process at once (`_exit(0)`: its static destructors not run, as SIGTERM's), so a
    /// librime that stays busy can't keep the process, and every app's typing with it, waiting; nil: as long as they take.
    public static var exitWaitLimit: TimeInterval? {
        get { exitWaitLock.withLock { exitWait } }
        set { exitWaitLock.withLock { exitWait = newValue } }
    }
    private static let exitWaitLock = NSLock()
    private nonisolated(unsafe) static var exitWait: TimeInterval?

    private enum ExitState { case running, ending, ended, timedOut }
    private static let exitState = Locked(initialState: ExitState.running)

    /// The mark of librime's deployment thread (`markDeploymentThread`): an exit from it can't wait for itself.
    private static let deploymentThreadKey = "AllInOneIME.rimeDeploymentThread"

    /// Called on librime's deployment thread, as each deployment starts (its "deploy" "start" notification).
    static func markDeploymentThread() {
        Thread.current.threadDictionary[deploymentThreadKey] = true
    }

    /// Ends librime on a quit worker before AppKit calls `exit()` on the main thread, so `endAtExit()` has no work
    /// left to wait for there. On timeout, leaves `_exit(0)` to `endAtExit()` (or SIGTERM's completion) so other quit
    /// jobs can still finish within the quit watchdog.
    public static func shutDownBeforeExit() {
        shutDown(exitOnTimeout: false)
    }

    /// `atexit` fallback for direct `exit()` callers (helpers, tests). When `shutDownBeforeExit()` already ran on
    /// the quit worker, returns immediately (or ends via `_exit(0)` if librime timed out) without waiting on main.
    private static func endAtExit() {
        switch exitState.withLock({ $0 }) {
        case .ended: return
        case .timedOut, .ending: _exit(0)
        case .running: shutDown(exitOnTimeout: true)
        }
    }

    /// A start under way on another thread is waited for (`startLock`): librime is set up by then, and its deployment
    /// thread may run already, before `isStarted` says so; left to the static destructors then, it crashed too (SIGABRT:
    /// a mutex of librime's destroyed under the start).
    /// Takes none of `RimeService`'s other locks but the sync flag's (held only to read or write it), so an exit called
    /// while one is held can't wait on itself (`startLock` is recursive: an exit on the starting thread goes on); the
    /// deployment thread's own notifications take the deployment lock only while setting the status.
    private static func shutDown(exitOnTimeout: Bool) {
        let claimed = exitState.withLock { state -> Bool in
            guard state == .running else { return false }
            state = .ending
            return true
        }
        guard claimed else { return }
        let service = shared
        guard Thread.current.threadDictionary[deploymentThreadKey] == nil else {
            exitState.withLock { $0 = .ended }
            return log.error("exit called on librime's deployment thread: librime not ended first")
        }
        service.beginShutdown()
        let began = Date()
        let deadline = exitWaitLimit.map { began.addingTimeInterval($0) }
        if let deadline {
            guard service.startLock.lock(before: deadline) else {
                return finishTimedOut("a start under way", since: began, exitOnTimeout: exitOnTimeout)
            }
        } else {
            service.startLock.lock()
        }
        defer { service.startLock.unlock() }
        guard service.isStarted else {
            exitState.withLock { $0 = .ended }
            return
        }
        while service.isSyncing {
            if let deadline, Date() >= deadline {
                return finishTimedOut("the learned words' sync", since: began, exitOnTimeout: exitOnTimeout)
            }
            Thread.sleep(forTimeInterval: 0.01)  // swiftlint:disable:this blocking_call (quit worker or non-app exit)
        }
        // A key still in librime (the main thread, on SIGTERM's quit): none starts now (`beginShutdown`).
        while service.sessionCalls > 0 {
            if let deadline, Date() >= deadline {
                return finishTimedOut("a session's call", since: began, exitOnTimeout: exitOnTimeout)
            }
            Thread.sleep(forTimeInterval: 0.001)  // swiftlint:disable:this blocking_call (quit worker or non-app exit)
        }
        if let deadline {
            // On a thread of its own, waited for until the deadline: librime's join can't be given one.
            let ended = DispatchSemaphore(value: 0)
            Thread.detachNewThread {
                finalize(since: began)
                ended.signal()
            }
            // swiftlint:disable:next blocking_call (quit worker or non-app exit; until the deadline)
            guard ended.wait(timeout: .now() + max(0, deadline.timeIntervalSinceNow)) == .success else {
                return finishTimedOut("librime shutdown", since: began, exitOnTimeout: exitOnTimeout)
            }
        } else {
            finalize(since: began)
        }
        exitState.withLock { $0 = .ended }
    }

    /// Both steps can wait for the disk off the main thread. Keep them and the flush inside the same deadline as librime.
    private static func finalize(since began: Date) {
        shared.waitForSessionCreation()
        trail.step("exit: join deployment, finalize")
        let api = shared.api
        api.pointee.join_maintenance_thread()
        api.pointee.finalize()
        log.notice(String(format: "librime ended at exit after waiting %.2f s for its deployment", Date().timeIntervalSince(began)))
        trail.step("ended at exit")
        trail.flush()  // the process ends next: lines written down on the main thread may still be queued
    }

    /// The exit's wait for librime over (`exitWaitLimit`): librime's destructors must not run (they crash under a
    /// deployment still running). The exit's own status is lost to its handlers: 0, as a quit's.
    private static func finishTimedOut(_ waitedFor: String, since began: Date, exitOnTimeout: Bool) {
        exitState.withLock { $0 = .timedOut }
        log.error(String(format: "exit: %@ still running after %.2f s: ended without librime ended first", waitedFor,
                         Date().timeIntervalSince(began)))
        if exitOnTimeout { _exit(0) }
    }
}
