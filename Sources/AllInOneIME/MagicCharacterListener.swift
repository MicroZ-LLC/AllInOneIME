import AllInOneIMEMac
import AppKit

@MainActor
final class MagicCharacterListener {
    private var recorder = MagicCharacterRecorder()
    private var monitor: Any?
    private var report: ((MagicCharacterRecorder.State) -> Void)?

    var isListening: Bool { monitor != nil }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
    }

    func start(report: @escaping (MagicCharacterRecorder.State) -> Void) {
        stop()
        self.report = report
        recorder = MagicCharacterRecorder()
        recorder.start()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) ?? event }
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        report = nil
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        let taken = recorder.keyDown(keyCode: event.keyCode, characters: event.characters ?? "",
                                     modifiers: MacKeyEvents.modifiers(event.modifierFlags), isRepeat: event.isARepeat)
        let state = recorder.state
        if state != .recording, state != .idle {
            let report = report
            stop()
            report?(state)
        }
        return taken ? nil : event
    }
}
