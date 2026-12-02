import Foundation

extension InputSession {
    /// Changes of the modifiers may have gone unseen (secure input took the keys, another app became active): no long
    /// press of Shift (`suggestionsModifiersMissed`), and no press of Option remembered for a tap
    /// (`Composer.modifierChangesMissed`), so the next press of either starts anew.
    func modifiersMissed(shiftDown: Bool) {
        composer.modifierChangesMissed()
        suggestionsModifiersMissed(shiftDown: shiftDown)
    }

    /// A change of the modifiers told while a password field or secure input has the keys: any recording stops (its
    /// release may never arrive here), and what follows of this press isn't told. Caps Lock is the system's here: no
    /// switch, its lock left alone.
    func modifiersInSecureInput(_ change: ModifierChange) {
        if composer.voice != .off { perform(composer.passwordFieldTakesOver()) }
        modifiersMissed(shiftDown: change.modifiers.contains(.shift))
    }

    /// Caps Lock pressed on its own: its lock turned on, with no Shift, Control, Option or Command held (fn doesn't count,
    /// as with Shift's tap). macOS tells an input method only Caps Lock's lock changing (on at one press, off at the next),
    /// never the key's release; with Caps Lock the switch key the session turns the lock off again after each press, so
    /// each press turns it on. The lock turning off is never a press (that one, or one with the lock on before Caps Lock
    /// was chosen). In a field where nothing may leave the device (a password field, secure input) Caps Lock is the
    /// system's.
    func capsLockPressed(_ change: ModifierChange) -> Bool {
        guard change.key == .capsLock, change.modifiers.contains(.capsLock) else { return false }
        return change.modifiers.subtracting([.capsLock, .function]).subtracting(.sides).isEmpty && !nothingLeavesDevice()
    }
}
