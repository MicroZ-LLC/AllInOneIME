import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit

extension AllInOneIMEInputController {
    @MainActor
    func leaveField(_ event: SessionEvent, client target: IMKTextInput?, insertingRest: Bool) {
        commitRow()
        if case .blur = event { putLateText() }
        cancelPendingReplace("the field left, or the app asked for what is composed")
        if case .blur = event, stopsInsertingRest != nil, keysWhileStopping.isEmpty {
            stopsInsertingRest = false
        } else {
            stopTyping(insertingRest: insertingRest, waiting: keysWhileStopping.isEmpty)
        }
        apply(textForThisField(after: event, client: target), client: target)
    }

    override func cancelComposition() {
        IMKRecorder.shared.event("cancelComposition")
        MainActor.assumeIsolated {
            commitRow()
            if stopsInsertingRest != nil, keysWhileStopping.isEmpty { stopsInsertingRest = false }
            stopTyping(insertingRest: false, waiting: keysWhileStopping.isEmpty)
            apply(session.handle(.cancel).outputs, client: client())
        }
        super.cancelComposition()
    }

    @MainActor
    func watchPointerDowns() {
        watchAway()
        guard !KeyGuard.shared.disabled else { return }
        Self.pointerOwner = self
        guard Self.pointerMonitor == nil else { return }
        Self.pointerMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { event in
            let location = event.cgEvent?.location
            MainActor.assumeIsolated {
                AgentReturnKeeper.shared.clicked()
                Self.pointerOwner?.pointerDown(at: location)
            }
        }
    }

    @MainActor private static var pointerMonitor: Any?
    @MainActor static weak var pointerOwner: AllInOneIMEInputController?

    @MainActor
    func pointerDown(at location: CGPoint? = nil) {
        if draftOutlivesClick(at: location) {
            log.notice("a mouse down in another app while composing: what is being typed stays")
        } else {
            if composer.isComposing { log.notice("a mouse down while composing: what is being typed is dropped") }
            typingField?.clicked = true
            waitForClickToSettle()
            leaveField(.pointerDown, client: nil, insertingRest: true)
        }
        KeyGuard.shared.focusMayMove()
    }

    @MainActor
    func fieldChanged() {
        log.notice("another field has the focus while composing: what is being typed is dropped")
        late.rest = nil
        cancelPendingReplace("another field has the focus")
        if stopsInsertingRest != nil, keysWhileStopping.isEmpty { stopsInsertingRest = false }
        stopTyping(insertingRest: false, waiting: keysWhileStopping.isEmpty)
        apply(session.handle(.cancel).outputs, client: nil)
        apply(textForThisField(after: .pointerDown), client: nil)
        attachKeyGuard()
    }
}
