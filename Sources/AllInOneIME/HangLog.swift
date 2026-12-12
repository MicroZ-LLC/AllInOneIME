import AllInOneIMEMac
import Foundation

/// What a hang leaves in the log (0.7.8: the main thread waited minutes for SwiftUI's lock, which a thread whose
/// Objective-C exception the system's frameworks swallowed had left taken, and nothing said which thread or why): a
/// stall of the main thread, with its stack as it waits (`MainThreadWatchdog`), and every Objective-C exception, with
/// the thread and the stack it was raised on (`ExceptionLog`). Names, threads and stacks are public; the start of an
/// exception's reason, which may quote a string, is private.
enum HangLog {
    /// Starts both, on the main thread; the watchdog is kept for as long as the input method runs.
    static func start() -> MainThreadWatchdog {
        ExceptionLog.install { tell($0) }
        return MainActor.assumeIsolated { MainThreadWatchdog { line in log.error("\(line, privacy: .public)") } }
    }

    private static func tell(_ raised: RaisedException) {
        let place = raised.onMain ? "the main thread" : "thread \(raised.thread)"
        log.error("""
            \(raised.uncaught ? "uncaught " : "", privacy: .public)exception \(raised.name, privacy: .public) \
            raised on \(place, privacy: .public): \(raised.reason, privacy: .private)
            """)
        for chunk in ExceptionLog.chunked(raised.stack) { log.error("\(chunk, privacy: .public)") }
    }
}
