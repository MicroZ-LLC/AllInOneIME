import AppKit

/// The key tap's side of the input controller (`KeyGuard`): which keys it hands over, and the answer to each.
extension AllInOneIMEInputController {
    /// A key down at the key tap (`KeyGuard`), before any app has it: nil when it's no key for us there (the app hands it
    /// over as usual); else answered here as when the app hands it over (`handleKeyDown`): true, the tap keeps it from the
    /// app; false, it goes on to the app, which hands it over again and has the same answer (`KeyEchoes`). Ours while this
    /// is the field being typed in, nothing of ours is marked in it (marked text keeps keys from any app already), and a
    /// panel shows (suggestion rows, clipboard history's), this field's autocomplete suggestion shows after the caret
    /// (`GhostOverlay`: its Esc and Tab, which a Chromium page acted on too), or the key is ⌃V (which opens clipboard
    /// history's); and ⌘V into a command not run yet, with its text marked. The tap's event is made an NSEvent only then:
    /// the tap has every key of every app.
    @MainActor
    func keyAtTap(_ event: CGEvent) -> Bool? {
        // ⌃ (or ⌘) alone of the four (a key posted by another program carries other bits besides).
        let flags = event.flags.intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift]), isV = event.getIntegerValueField(.keyboardEventKeycode) == 0x09
        // ⌘V in a command not run yet pastes into it in every app (`Composer.pastesIntoCommand`): taken here, marked text
        // or not, before a terminal or Notes, which paste on ⌘V whatever the input method says, have it.
        let commandV = isV && flags == .maskCommand && composer.pastesIntoCommand
        guard !hasMarkedText || commandV, let client = client() else { return nil }
        let controlV = isV && flags == .maskControl, ghost = GhostOverlay.shared.isVisible && GhostOverlay.shared.owner === self
        guard CandidatePanel.shared.isShowing || ghost || controlV || commandV, let key = NSEvent(cgEvent: event) else { return nil }
        atTap = true
        defer { atTap = false }
        return handleKeyDown(key, client: client)
    }

    /// Whether a key down may be `keyAtTap`'s now, whatever the key (⌃V always may: `KeyTapState`): the key tap's thread
    /// hands the main thread a key only then (0.7.8). Asked each time the main run loop has done a round of work, so
    /// cheap: any command not run yet stands for one that takes ⌘V (`pastesIntoCommand` ranks the commands), its other
    /// keys handed over for nothing, as every key was before.
    @MainActor
    var wantsKeysAtTap: Bool {
        let ghost = GhostOverlay.shared.isVisible && GhostOverlay.shared.owner === self
        return !hasMarkedText && (CandidatePanel.shared.isShowing || ghost) || composer.isCommandDraft
    }

    /// This controller's `keyAtTap` the one the key tap asks: from its field's activation, and from a key it is handed
    /// without one (the input method started again while its field had the focus: no activation comes then).
    @MainActor
    func attachKeyGuard() {
        KeyGuard.shared.attach(self, wantsKeys: { [weak self] in self?.wantsKeysAtTap ?? false }) { [weak self] event in
            self?.keyAtTap(event) ?? nil
        }
        watchPointerDowns()  // the clicks that leave what is being typed
    }
}
