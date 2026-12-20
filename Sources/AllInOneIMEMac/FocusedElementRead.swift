import Foundation

public enum FocusedElementRead {
    public static func read<Element>(ownPID: pid_t, focusedApplication: () -> pid_t?,
                                     ask: (pid_t) -> Element?) -> Element? {
        guard let pid = focusedApplication(), pid != ownPID else { return nil }
        return ask(pid)
    }
}
