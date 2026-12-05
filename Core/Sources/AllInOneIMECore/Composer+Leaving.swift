import Foundation

// MARK: - Leaving the field while typing

extension Composer {
    /// The user left the field while typing: a click elsewhere or in it, another field, another app, the window closed
    /// (the shell's blur and commit). What is being composed and not yet confirmed (pinyin) is dropped and nothing of it
    /// goes in, the same in every app (the owner, 2026-11-15; #116). The rest goes as `commitAll` has it. `reason`: how it
    /// was left, for the log of a recording it ends (`VoiceEnd`: a click, or the focus gone).
    public func leaveField(_ reason: VoiceEnd = .focusLost) -> [Effect] {
        let dropped = leftWhileListening(reason)
        modifierChangesMissed()  // a modifier held now is released elsewhere
        return dropped + commitAll(convertingComposition: false, because: reason)
    }

    /// The field left or clicked while dictation records (the voice key still held): a click between the key's press and
    /// its release makes the hold a shortcut's (decision D2, 2026-12-01), so the recording stops and nothing heard goes
    /// in; the release, unseen or seen later, then finds nothing to stop. Once the key is let go (`.finishing`) the
    /// transcript is the user's and leaves as `commitAll` has it. `reason`: why, for the log (`VoiceEnd`).
    func leftWhileListening(_ reason: VoiceEnd) -> [Effect] {
        guard case let .listening(id, _) = voice else { return [] }
        return cancelVoice(id, because: reason)
    }

    /// Whether what is being typed can wait for the field while the focus is elsewhere (`InputSession.blurred`): pinyin
    /// not yet confirmed, the "@" list's text, a command not run yet with its text. Not what is already on its way
    /// (a command that ran, dictation, a key parked for the selection's read, Translate as You Type's sentence), nor what
    /// another key was to finish (a dead key's accent, a Hangul syllable, Code's word), nor `@note`, whose text goes in
    /// as typed on every way out (the owner kept it so): those leave as before.
    var waitsForField: Bool {
        phase == .drafting && voice == .off && parkedForSelection == nil && !selectionPending && translateMode == nil
            && pendingAccent == nil && hangul.isEmpty && codeWord == nil && draftCommand?.kind != .note
    }

    /// The engine was set (`engine`): what it composes now, a new one nothing. Pinyin that went with the engine before
    /// (librime deployed again while a draft waited for its field, `InputSession.blurred`) leaves nothing drafted where
    /// only it was being typed: the composer is idle again, so the field's settings apply and no empty draft shows.
    func engineChanged() {
        let composed = engineState.isComposing
        engineState = engine?.snapshot() ?? .empty
        if composed, !engineState.isComposing, phase == .drafting { setLevelOnePhase() }
    }
}
