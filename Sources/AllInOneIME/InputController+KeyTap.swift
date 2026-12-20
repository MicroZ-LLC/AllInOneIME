import AppKit
import InputMethodKit

extension AllInOneIMEInputController {
    @MainActor
    func keyAtTap(_ event: CGEvent) -> Bool? {
        let flags = event.flags.intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift]), isV = event.getIntegerValueField(.keyboardEventKeycode) == 0x09
        let commandV = isV && flags == .maskCommand && composer.pastesIntoCommand
        guard !hasMarkedText || commandV, let client = client() else { return nil }
        let controlV = isV && flags == .maskControl, ghost = GhostOverlay.shared.isVisible && GhostOverlay.shared.owner === self
        guard CandidatePanel.shared.isShowing || ghost || controlV || commandV, let key = NSEvent(cgEvent: event) else { return nil }
        atTap = true
        defer { atTap = false }
        return handleKeyDown(key, client: client)
    }

    @MainActor
    var wantsKeysAtTap: Bool {
        let ghost = GhostOverlay.shared.isVisible && GhostOverlay.shared.owner === self
        return CandidatePanel.shared.isShowing || ghost || composer.isCommandDraft
    }

    @MainActor
    func passPasteKeyOnceDone(_ target: IMKTextInput?) {
        let pass = Self.pastesOnControlV(target) ? passPasteKey : passCommandV, field = KeyGuard.shared.field
        Task { @MainActor in
            if await TerminalPaste.modifiersUp() { try? await Task.sleep(nanoseconds: UInt64(TerminalPaste.switchSettle * 1e9)) }
            if KeyGuard.shared.isField(field) { pass() }
        }
    }

    @MainActor
    func attachKeyGuard() {
        KeyGuard.shared.attach(self, wantsKeys: { [weak self] in self?.wantsKeysAtTap ?? false }) { [weak self] event in
            self?.keyAtTap(event) ?? nil
        }
        watchPointerDowns()
    }
}
