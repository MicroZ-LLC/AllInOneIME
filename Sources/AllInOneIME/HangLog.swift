import AllInOneIMEMac
import Foundation

enum HangLog {
    static func start() -> MainThreadWatchdog {
        ExceptionLog.install { tell($0) }
        let launch = Date()
        DispatchQueue.global(qos: .utility).async { recordLastCrash(since: launch) }
        return MainActor.assumeIsolated {
            MainThreadWatchdog(watch: .standard, every: 0.125, report: { line in log.error("\(line, privacy: .public)") },
                               stalled: { frames in RecentProblems.shared.withLock { $0.record(.hang, stack: frames, at: Date()) } })
        }
    }

    private static func recordLastCrash(since launch: Date, retryAfter delay: Int = 1, keptOlder: Bool = false) {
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
        let stack = crash.stack(readBy: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String)
        RecentProblems.shared.withLock { $0.record(.crash, name: crash.name, stack: stack, at: crash.time) }
        log.notice("the last crash: \(crash.name ?? "?", privacy: .public), \(crash.time, privacy: .public)")
    }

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
