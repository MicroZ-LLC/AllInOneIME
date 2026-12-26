import AllInOneIMEMac
import AppKit
import InputMethodKit

extension AllInOneIMEInputController {
    override func recognizedEvents(_ sender: Any!) -> Int {
        Int(NSEvent.EventTypeMask.keyDown.rawValue | NSEvent.EventTypeMask.flagsChanged.rawValue)
    }

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event else { return false }
        let recorder = IMKRecorder.shared
        guard recorder.isOn else { return handleEvent(event, client: sender as? IMKTextInput) }
        recorder.event(event)
        let handled = MainActor.assumeIsolated { handleEvent(event, client: recorder.recording(sender: sender)) }
        recorder.event(event, handled: handled)
        return handled
    }

    private func handleEvent(_ event: NSEvent, client: IMKTextInput?) -> Bool {
        MainActor.assumeIsolated { UpdateController.shared.lastKey = ProcessInfo.processInfo.systemUptime }
        switch event.type {
        case .keyDown:
            return MainActor.assumeIsolated {
                AgentReturnKeeper.shared.typed(event.keyCode)
                return handleKeyDown(event, client: client)
            }
        case .flagsChanged:
            return MainActor.assumeIsolated { handleFlagsChanged(event, client: client) }
        default:
            return false
        }
    }

    override func client() -> (any IMKTextInput & NSObjectProtocol)! {
        let client = super.client()
        guard IMKRecorder.shared.isOn else { return client }
        return MainActor.assumeIsolated { IMKRecorder.shared.recording(client) }
    }
}
