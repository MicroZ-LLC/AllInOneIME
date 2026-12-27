import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit

extension AllInOneIMEInputController {
    @MainActor
    func keyAtTap(_ event: CGEvent) -> Bool? {
        if event.type == .flagsChanged {
            guard let client = client(), let change = NSEvent(cgEvent: event) else { return nil }
            return handleFlagsChanged(change, client: client)
        }
        let flags = event.flags.intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift]), isV = event.getIntegerValueField(.keyboardEventKeycode) == 0x09
        let commandV = isV && flags == .maskCommand && composer.pastesIntoCommand
        let controlV = isV && flags == .maskControl, chord = isChord(event, flags: flags)
        guard !hasMarkedText || commandV || chord, let client = client() else { return nil }
        let ghost = GhostOverlay.shared.isVisible && GhostOverlay.shared.owner === self
        guard CandidatePanel.shared.isShowing || ghost || controlV || commandV || chord, let key = NSEvent(cgEvent: event) else { return nil }
        UpdateController.shared.lastKey = ProcessInfo.processInfo.systemUptime
        AgentReturnKeeper.shared.typed(nil)
        atTap = true
        defer { atTap = false }
        return handleKeyDown(key, client: client)
    }

    @MainActor
    func typeLate(_ event: CGEvent) {
        guard let client = client(), let key = NSEvent(cgEvent: event) else { return }
        guard !handleKeyDown(key, client: client), let text = key.characters, !text.isEmpty else { return }
        client.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
    }

    @MainActor
    private func isChord(_ event: CGEvent, flags: CGEventFlags) -> Bool {
        chordAtTap.map { event.getIntegerValueField(.keyboardEventKeycode) == $0.keyCode && flags.rawValue == $0.flags } ?? false
    }

    @MainActor
    var chordAtTap: (keyCode: Int64, flags: UInt64)? {
        guard let chord = composer.magicChord, let flags = Self.tapFlags(chord.modifiers) else { return nil }
        return (Self.tapKeyCode(chord), flags)
    }

    @MainActor
    var appTellingFocus: String? {
        guard let app = activeApp, !app.isEmpty, !chromiumApp(app), !Self.chromiumApps.isWebViewHost(app),
              !Self.chromiumApps.isUnsettled(app), !Self.isTerminal(app: app), !FieldInfo(app: app).tellsNoField,
              !services.secureInputActive() else { return nil }
        return app
    }

    nonisolated static func tapKeyCode(_ chord: KeyShortcut) -> Int64 {
        Int64(MacKeyboard.keyCode(usage: chord.usage) ?? chord.keyCode)
    }

    nonisolated static func tapFlags(_ modifiers: Modifiers) -> UInt64? {
        let pairs: [(Modifiers, CGEventFlags)] = [(.shift, .maskShift), (.control, .maskControl), (.option, .maskAlternate), (.command, .maskCommand)]
        let flags = pairs.filter { modifiers.contains($0.0) }.map(\.1)
        return flags.count == 1 ? flags[0].rawValue : nil
    }

    @MainActor
    var wantsKeysAtTap: Bool {
        let ghost = GhostOverlay.shared.isVisible && GhostOverlay.shared.owner === self
        return CandidatePanel.shared.isShowing || ghost || composer.isCommandDraft
    }

    @MainActor
    var clipboardAtTap: Bool { session.clipboardShown }

    @MainActor
    func passPasteKeyOnceDone(_ target: IMKTextInput?) {
        let pass = Self.pastesOnControlV(target) ? passPasteKey : passCommandV, field = KeyGuard.shared.field
        Task { @MainActor in
            if await TerminalPaste.modifiersUp() { try? await Task.sleep(nanoseconds: UInt64(TerminalPaste.switchSettle * 1e9)) }
            if KeyGuard.shared.isField(field) { pass() }
        }
    }

    @MainActor
    func handedOver(_ event: NSEvent) {
        RecentInput.shared.handedOver(event)
        if KeyGuard.shared.isAttached(self) { KeyGuard.shared.handedOver(event) } else { takeUntoldField() }
    }

    @MainActor
    private func takeUntoldField() {
        Self.activeController = self
        attachKeyGuard()
    }

    @MainActor
    func attachKeyGuard() {
        composer.magicChord = services.loadSettings().magicChord
        KeyGuard.shared.attach(self, wantsKeys: { [weak self] in self?.wantsKeysAtTap ?? false }) { [weak self] event in
            self?.keyAtTap(event) ?? nil
        }
        watchPointerDowns()
    }
}
