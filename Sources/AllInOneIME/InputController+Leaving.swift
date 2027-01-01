import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit

extension AllInOneIMEInputController {
    @MainActor
    func leaveField(_ event: SessionEvent, client target: IMKTextInput?, insertingRest: Bool) {
        commitRow()
        cancelPendingReplace("the field left, or the app asked for what is composed")
        if case .blur = event, stopsInsertingRest != nil, keysWhileStopping.isEmpty {
            stopsInsertingRest = false
        } else {
            stopTyping(insertingRest: insertingRest, waiting: keysWhileStopping.isEmpty)
        }
        apply(textForThisField(after: event, client: target), client: target)
    }

    static let clickSettles = 0.3

    @MainActor
    func textForThisField(after event: SessionEvent, client: IMKTextInput? = nil) -> [SessionOutput] {
        let spoke = composer.voice != .off
        let outputs = session.handle(event).outputs
        let clicked = if case .pointerDown = event { true } else { false }
        guard clicked && spoke || services.secureInputActive() else { return outputs }
        var (kept, late) = ([SessionOutput](), [String]())
        for output in outputs {
            switch output {
            case let .commit(text), let .commitAfterKey(text), let .typeOut(text): late.append(text)
            case let .replace(text, _): late.append(text)
            default: kept.append(output)
            }
        }
        if !late.isEmpty { putInOnceClickSettles(late.joined(), into: client ?? clientOverride ?? self.client()) }
        return kept
    }

    @MainActor
    private func putInOnceClickSettles(_ text: String, into target: IMKTextInput?) {
        let sleep = typeOutSleep
        Task { @MainActor in
            await sleep(Self.clickSettles)
            guard !self.services.secureInputActive() else {
                return log.notice("text that came late is dropped: secure input is on (a password field)")
            }
            self.insert(text, into: target)
        }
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
            leaveField(.pointerDown, client: nil, insertingRest: true)
        }
        KeyGuard.shared.focusMayMove()
    }

    @MainActor
    func fieldChanged() {
        log.notice("another field has the focus while composing: what is being typed is dropped")
        cancelPendingReplace("another field has the focus")
        if stopsInsertingRest != nil, keysWhileStopping.isEmpty { stopsInsertingRest = false }
        stopTyping(insertingRest: false, waiting: keysWhileStopping.isEmpty)
        apply(session.handle(.cancel).outputs, client: nil)
        apply(textForThisField(after: .pointerDown), client: nil)
        attachKeyGuard()
    }
}
