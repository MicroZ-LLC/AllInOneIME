import AllInOneIMEMac
import Foundation

/// What a hang leaves in the log (0.7.8: the main thread waited minutes for SwiftUI's lock, which a thread whose
/// Objective-C exception the system's frameworks swallowed had left taken, and nothing said which thread or why): a
/// stall of the main thread, with its stack as it waits and the other threads' top frames (`MainThreadWatchdog`, the
/// input method's watch: `StallWatch.standard`), and the Objective-C exceptions, with the thread and the stack it was
/// raised on (`ExceptionLog`); and for `@reportissue`, the last crash (`CrashReports`). Names, threads and stacks are
/// public; the start of an exception's reason, which may quote a string, is private.
enum HangLog {
    /// Starts both, on the main thread; the watchdog is kept for as long as the input method runs. The last crash's
    /// report is read in the background.
    static func start() -> MainThreadWatchdog {
        ExceptionLog.install { tell($0) }
        let launch = Date()
        DispatchQueue.global(qos: .utility).async { recordLastCrash(since: launch) }
        return MainActor.assumeIsolated {
            // Even with timer leeway, ping during a quarter-second stall.
            MainThreadWatchdog(watch: .standard, every: 0.125, report: { line in log.error("\(line, privacy: .public)") },
                               stalled: { frames in RecentProblems.shared.withLock { $0.record(.hang, stack: frames, at: Date()) } })
        }
    }

    /// The newest crash report macOS wrote for the input method, kept for `@reportissue` (its time, what it was and its
    /// own frames: `RecentProblems`, which lists it only if it is of the last day). Off the main thread: it reads files.
    private static func recordLastCrash(since launch: Date, retryAfter delay: Int = 1, keptOlder: Bool = false) {
        // macOS can relaunch us before it even creates the file, or finishes it: one modified since launch is looked for
        // at once and again after 1, 2 and 4 seconds. The newest report, complete, from before launch is kept at once (an
        // `@reportissue` right after launch has it), or on the final scan, never twice.
        let finalScan = delay > 4
        if let crash = CrashReports.newest(skipIncomplete: finalScan, modifiedSince: launch) { return record(crash) }
        var kept = keptOlder
        if !kept, delay == 1 || finalScan, let older = CrashReports.newest(skipIncomplete: finalScan) {
            record(older)
            kept = true
        }
        guard !finalScan else { return }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + .seconds(delay)) {
            recordLastCrash(since: launch, retryAfter: delay * 2, keptOlder: kept)
        }
    }

    private static func record(_ crash: CrashReport) {
        RecentProblems.shared.withLock { $0.record(.crash, name: crash.name, stack: crash.stack, at: crash.time) }
        log.notice("the last crash: \(crash.name ?? "?", privacy: .public), \(crash.time, privacy: .public)")
    }

    /// An exception logged, and kept for `@reportissue` (`RecentProblems`: its name and own frames, never its reason).
    private static func tell(_ raised: RaisedException) {
        RecentProblems.shared.withLock { $0.record(.exception, name: raised.name, stack: raised.stack, at: Date()) }
        let place = raised.onMain ? "the main thread" : "thread \(raised.thread)"
        log.error("""
            \(raised.uncaught ? "uncaught " : "", privacy: .public)exception \(raised.name, privacy: .public) \
            raised on \(place, privacy: .public): \(raised.reason, privacy: .private)
            """)
        for chunk in ExceptionLog.chunked(raised.stack) { log.error("\(chunk, privacy: .public)") }
    }
}
