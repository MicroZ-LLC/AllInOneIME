import Foundation

extension SessionTasks {
    /// The longest a session's task waits at once: a day. A script extension's `queryDelay` and a list's `rerun` are
    /// whatever it says (1e30 ms, 1e300 s), and a wait past UInt64's nanoseconds would end the input method there.
    static let longestWait: Double = 86_400

    /// Waits `seconds` without blocking (none below 0 or for a number that isn't one, `longestWait` at most); ends early
    /// when the task is cancelled.
    static func wait(_ seconds: Double) async {
        let seconds = seconds > 0 ? min(seconds, longestWait) : 0
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}
