import Foundation

/// How the focused element is read without ever asking this process (0.7.9, issue #362): Accessibility asked of this
/// process runs in it, on the asking thread, inside SwiftUI's view graph, and an exception there left SwiftUI's lock
/// taken for good. A check made before the read (is one of our windows key?) can be outrun by a panel of ours becoming
/// key during it, so the refusal is made on the pid of the one asked, at the single place that asks.
public enum FocusedElementRead {
    /// Asks `ask` for the focused element of the application `focusedApplication()` tells, and returns its answer; asks
    /// nothing (nil) where no application is told or it is `ownPID`. `focusedApplication` is called as the read is made,
    /// never cached from an earlier check. Any thread.
    public static func read<Element>(ownPID: pid_t, focusedApplication: () -> pid_t?,
                                     ask: (pid_t) -> Element?) -> Element? {
        guard let pid = focusedApplication(), pid != ownPID else { return nil }
        return ask(pid)
    }
}
