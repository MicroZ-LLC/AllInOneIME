import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit
import os

extension AllInOneIMEInputController {
    static func modifiers(_ flags: NSEvent.ModifierFlags) -> KeyModifiers { MacKeyEvents.modifiers(flags) }

    @MainActor static var modifierEchoes = ModifierEchoes()
    @MainActor static var capsLockCopies = CapsLockCopies()

    @MainActor static var modifiersTaken = TakenModifierChanges()

    @MainActor
    func handleFlagsChanged(_ event: NSEvent, client: IMKTextInput?) -> Bool {
        commitRow()
        guard !Self.isModifierCopy(event) else { return Self.modifiersTaken.took(at: event.timestamp) }
        if !KeyGuard.shared.isAnswering, KeyGuard.shared.isAttached(self) { KeyGuard.shared.handedOver(event) }
        RecentInput.shared.handedOver(event, atTap: KeyGuard.shared.isAnswering)
        guard !KeyGuard.shared.recordingChord else {
            let locks = event.keyCode == CapsLockKey.keyCode && event.modifierFlags.contains(.capsLock)
            if locks, services.loadSettings().switchKey == .capsLock { setCapsLock(false) }
            return false
        }
        let target: IMKTextInput? = client ?? clientOverride ?? self.client()
        let change = MacKeyEvents.modifierChange(event, now: ProcessInfo.processInfo.systemUptime)
        let context = fieldReading.context(in: target) { session.fieldWants(forModifiers: change, given: $0) }
        let before = composer.input
        let response = withKeptDraftHeld { session.handle(.modifiers(change, context)) }
        if composer.input != before, !KeyGuard.shared.isAttached(self) {
            takeFieldIfUntold()
            KeyGuard.shared.handedOver(event)
        }
        apply(response.outputs, client: client)
        if response.handled { Self.modifiersTaken.take(at: event.timestamp) }
        return response.handled
    }

    @MainActor
    static func isModifierCopy(_ event: NSEvent) -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        switch MacKeyEvents.copy(event, now: now, echoes: &modifierEchoes, capsLock: &capsLockCopies, lockOn: { CapsLockKey.isOn() }) {
        case .echo?:
            logCopy(event, now: now, kind: "")
            return true
        case .capsLock?:
            logCopy(event, now: now, kind: " (Caps Lock, a time of its own)")
            return true
        case nil:
            return false
        }
    }

    private static func logCopy(_ event: NSEvent, now: TimeInterval, kind: String) {
        let late = (now - event.timestamp) * 1000
        log.debug("""
            modifier copy dropped\(kind, privacy: .public): key \(event.keyCode, privacy: .public), flags \
            \(event.modifierFlags.rawValue, format: .hex(includePrefix: true), privacy: .public), \
            \(late, format: .fixed(precision: 1), privacy: .public) ms after its time
            """)
    }
}
