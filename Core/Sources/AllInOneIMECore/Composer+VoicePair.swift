import Foundation

/// Hands-free dictation (the owner, 2026-12-01): the voice key and `ModifierRoles.voiceToggle` (fn and either ⌃ on the
/// Mac, the gesture WeChat's Mac voice input uses) both down with nothing else, in either order, then let go, with no
/// key, other modifier, mouse button or pointer movement between the first of them going down and the first of them
/// coming up (the hold's looking back: `keyPressedWithin`, `pointerUsedWithin`, `pointerMovedWithin`). That tap starts
/// dictation at once, which goes on with no key held, and the same tap again stops it: the words go in, as at the hold's
/// release. With a third key (fn-⌃-←, fn-⌃-F2; the other ⌃ too) the chord is the system's or the app's: nothing. ⌃ joining
/// fn held alone before dictation starts makes it the pair's, no hold; once a hold records, ⌃ joining changes nothing.
/// Tapped while the last dictation is being recognized, it puts in what was heard of that one first, as a key does then,
/// and starts a new one (the hold too: `voiceHeld`). Not while clipboard history's panel shows (`VoiceKeys.heldOff`).
///
/// While it records: Esc cancels; the action key that runs a command draft stops and runs it once recognized, as during
/// a hold; fn held alone does nothing; left on with no new words heard for `voiceSilenceLimit`, or for its limit in all
/// (`Config.voiceLimitMinutes`) with words heard all along (others talking, a TV), it stops by itself as the tap again
/// stops it (`voiceSilent`, `voiceLimitReached`); a click or the focus leaving drops it, as a hold's
/// (`leftWhileListening`). Any other key stops it and puts in first what was recognized so far, then does what it does
/// (`handleOtherKeyDown`): the final transcript would only arrive after the key, which must be answered now, so the
/// words the recognizer hadn't told yet are not in them. The session's own keys (clipboard history's ⌃V, suggestions'
/// rows) come after that end (`voiceEnded(before:)`): ⌃V opens clipboard history then, as with nothing recording.
extension Composer {
    /// The pair as the modifiers change, before the hold's own logic (`handleVoiceKey`): the effects of its tap, nil for a
    /// change that isn't one (the hold's logic then sees it as before).
    func voicePairChanged(key: Key, modifiers: Modifiers, timestamp: TimeInterval) -> [Effect]? {
        guard let kind = modifierRoles.voiceToggle, key == modifierRoles.voiceHold || key.modifierKind == kind else {
            voiceKeys.pair = nil  // another modifier changed: no pair
            return nil
        }
        let toggle: Modifiers = Modifiers.kind(kind).union(Modifiers.sides(of: kind))
        let voiceBits = voicePairBits
        let voiceDown = !modifiers.isDisjoint(with: voiceBits), toggleDown = modifiers.contains(Modifiers.kind(kind))
        guard modifiers.subtracting(toggle).subtracting(voiceBits).subtracting(.capsLock).isEmpty,
              !modifiers.isSuperset(of: Modifiers.sides(of: kind)) else {
            voiceKeys.pair = nil  // held with another modifier, or with both ⌃ keys: a shortcut's
            return nil
        }
        switch (voiceDown, toggleDown, voiceKeys.pair) {
        case (true, true, let pair?):
            // The other joined. Not while a hold records: that goes on as before.
            if case .listening = voice, !voiceKeys.handsFree { voiceKeys.pair = nil } else { voiceKeys.pair = (pair.at, true) }
            return nil
        case (true, true, nil):
            return nil  // both down without the first of them seen going down on its own: no pair
        case (_, _, let pair?) where pair.both:
            // The first of them let go: the tap, if nothing else came between.
            voiceKeys.pair = nil
            let heldFor = max(timestamp - pair.at, 0)
            guard !keyPressedWithin(heldFor), !pointerUsedWithin(heldFor), !pointerMovedWithin(heldFor) else { return nil }
            return voicePairTapped()
        case (false, false, _):
            voiceKeys.pair = nil
            return nil
        default:
            // One of them down on its own: the first, if it just went down (told again: the same press); else (one let go
            // before the other joined) nothing.
            voiceKeys.pair = pairKeyDown(key, modifiers, kind: kind, voiceDown: voiceDown) ? voiceKeys.pair ?? (timestamp, false) : nil
            return nil
        }
    }

    /// Whether `key`, the voice key or one of `kind`'s, is down after its change: by its side where the change tells the
    /// sides (the right ⌃ let go with the left one still down is no ⌃ going down).
    private func pairKeyDown(_ key: Key, _ modifiers: Modifiers, kind: Key.ModifierKind, voiceDown: Bool) -> Bool {
        guard key != modifierRoles.voiceHold, case let .modifier(_, side) = key else { return voiceDown }
        let sided = !modifiers.isDisjoint(with: Modifiers.sides(of: kind))
        return sided ? modifiers.contains(Modifiers.side(side, of: kind)) : modifiers.contains(Modifiers.kind(kind))
    }

    /// The voice key's own bits (fn's; a modifier's kind and sides).
    private var voicePairBits: Modifiers {
        guard let kind = modifierRoles.voiceHold.modifierKind else { return .function }
        return Modifiers.kind(kind).union(Modifiers.sides(of: kind))
    }

    /// The pair's tap: hands-free dictation starts (voice input on and ready, none recording; the last one still being
    /// recognized puts its words in first: `endFinishing`), or the one running stops and its words go in. Nothing while a
    /// hold's dictation runs, or clipboard history's panel shows.
    private func voicePairTapped() -> [Effect] {
        switch voice {
        case .off, .finishing:
            guard voiceEnabled, engine != nil, !voiceKeys.heldOff else { return [] }
            voiceArmed = false
            let effects = endFinishing() + startVoice()
            voiceKeys.handsFree = true
            return effects
        case let .listening(id, text) where voiceKeys.handsFree:
            return releaseVoice(id: id, text: text)
        case .listening:
            return []
        }
    }

    /// Dictation stopped and waiting for its final transcript when another starts (the pair's tap, a hold): what was
    /// heard of it goes in now, as when another key comes then (`handleOtherKeyDown`), so the new one's words follow it.
    /// The shell keeps one recognizer: the words it hadn't told yet are not in them.
    func endFinishing() -> [Effect] {
        guard case let .finishing(id, text) = voice else { return [] }
        return heardSoFar(id: id, text: text, because: .nextRecording)
    }

    /// Before the session's own keys see `event` (clipboard history's ⌃V, suggestions' rows, autocomplete's Tab): a key
    /// that ends dictation running hands-free, or stopped and waiting for its final transcript (`handleOtherKeyDown`), ends
    /// it first, so what was heard is in and the key then does what it does with nothing recording (⌃V opens clipboard
    /// history). Esc (it cancels) and the action key (it stops, and runs the command once recognized) are left to the
    /// composer, as before.
    public func voiceEnded(before event: KeyEvent) -> [Effect] {
        guard event.key != .escape, !isActionKey(event) else { return [] }
        switch voice {
        case let .listening(id, text) where voiceKeys.handsFree, let .finishing(id, text):
            return heardSoFar(id: id, text: text, because: .anotherKey)
        case .listening, .off:
            return []
        }
    }

    /// The recording `id` dropped and what was heard of it (`text`) in, as its final transcript would go; not sending after
    /// the action key after all. `reason`: why, for the log (`VoiceEnd`).
    func heardSoFar(id: Int, text: String, because reason: VoiceEnd) -> [Effect] {
        voiceEnds(reason, heard: .putIn)
        actsAfterVoice = false
        return [.cancelVoice(id: id)] + voiceFinished(text, id: id)
    }

    /// Hands-free dictation `id` heard no new words for `voiceSilenceLimit` (the session's clock): it was left on, and
    /// stops by itself as the pair's tap again stops it, what was heard going in once recognized (`releaseVoice`), nothing
    /// run or sent; having heard nothing at all, it is dropped as Esc drops it, with nothing to say. A hold's, or one
    /// ended meanwhile: nothing.
    public func voiceSilent(id: Int) -> [Effect] { leftOn(id, because: .silence) }

    /// Hands-free dictation `id` went on for its limit in all (`Config.voiceLimitMinutes`, the session's clock), new words
    /// heard or not: others talking or a TV keep it hearing, and the microphone would stay open without end. It stops as
    /// at `voiceSilent`. A hold's, or one ended meanwhile: nothing.
    public func voiceLimitReached(id: Int) -> [Effect] { leftOn(id, because: .limit) }

    /// Hands-free dictation `id` left on, ending by itself for `reason` (`voiceSilent`, `voiceLimitReached`).
    private func leftOn(_ id: Int, because reason: VoiceEnd) -> [Effect] {
        guard case let .listening(listening, text) = voice, listening == id, voiceKeys.handsFree else { return [] }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return forField(cancelVoice(id, because: reason)) }
        voiceEnds(reason, heard: .toCome)
        return forField(releaseVoice(id: id, text: text))
    }

    /// Whether the dictation running was started by the pair's tap (`voiceKeys.handsFree`) and still records: the panel's
    /// footer says how to stop it.
    public var listensHandsFree: Bool {
        guard case .listening = voice else { return false }
        return voiceKeys.handsFree
    }
}
