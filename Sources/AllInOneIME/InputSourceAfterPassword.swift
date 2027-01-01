import AllInOneIMEMac
import AppKit
import Carbon

@MainActor
enum InputSourceAfterPassword {
    private static var watch: Task<Void, Never>?

    static func keepOurs() {
        guard !AXIsProcessTrusted(), watch != nil || InputSourceRegistrar.currentSourceID() == InputSourceRegistrar.sourceID else { return }
        watch?.cancel()
        watch = Task {
            for _ in 0..<600 where !Task.isCancelled && !AXIsProcessTrusted() {
                try? await Task.sleep(for: .seconds(StartPermissions.pollInterval))
            }
            if AXIsProcessTrusted() { await takeBack() }
            if !Task.isCancelled { watch = nil }
        }
    }

    nonisolated static func isTaken(passwordAsked: Bool, current: String?, ours: String) -> Bool {
        !passwordAsked && current != ours
    }

    private static func takeBack() async {
        for _ in 0..<12 where !Task.isCancelled {
            if isTaken(passwordAsked: IsSecureEventInputEnabled(), current: InputSourceRegistrar.currentSourceID(), ours: InputSourceRegistrar.sourceID) {
                let selected = InputSourceRegistrar.select()
                log.notice("allowed: switching back to our input source (\(selected ? "asked" : "refused", privacy: .public))")
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
    }
}
