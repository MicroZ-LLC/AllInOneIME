import AppKit

@MainActor
final class ClickWatch {
    private(set) var hasClicked = false
    private var monitor: Any?

    func start() {
        stop()
        hasClicked = false
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in self?.clicked() }
    }

    func stop() {
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
    }

    func clicked() { hasClicked = true }
}
