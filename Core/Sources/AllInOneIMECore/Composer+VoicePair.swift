import Foundation

/// Hands-free dictation (the owner, 2026-12-01): the voice key and `ModifierRoles.voiceToggle` (fn and either ⌃ on the
/// Mac, the gesture WeChat's Mac voice input uses) both down with nothing else, in either order, then let go, with no
/// key, other modifier, mouse button or pointer movement between the first of them going down and the first of them
/// coming up (the hold's looking back: `keyPressedWithin`, `pointerUsedWithin`, `pointerMovedWithin`). That tap starts
/// dictation at once, which goes on with no key held, and the same tap again stops it: the words go in, as at the hold's
/// release. With a third key (fn-⌃-←, fn-⌃-F2) the chord is the system's or the app's: nothing. ⌃ joining fn held alone
/// before dictation starts makes it the pair's, no hold; once a hold records, ⌃ joining changes nothing.
///
/// While it records: Esc cancels; the action key that runs a command draft stops and runs it once recognized, as during
/// a hold; fn held alone does nothing; a click or the focus leaving drops it, as a hold's (`leftWhileListening`). Any
/// other key stops it and puts in first what was recognized so far, then does what it does (`handleOtherKeyDown`): the
/// final transcript would only arrive after the key, which must be answered now, so the words the recognizer hadn't
/// told yet are not in them.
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
        guard modifiers.subtracting(toggle).subtracting(voiceBits).subtracting(.capsLock).isEmpty else {
            voiceKeys.pair = nil  // held with another modifier: a shortcut's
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

    /// The pair's tap: hands-free dictation starts (voice input on and ready, none running), or the one running stops and
    /// its words go in. Nothing while a hold's dictation runs or the last one is being recognized.
    private func voicePairTapped() -> [Effect] {
        switch voice {
        case .off:
            guard voiceEnabled, engine != nil else { return [] }
            voiceArmed = false
            let effects = startVoice()
            voiceKeys.handsFree = true
            return effects
        case let .listening(id, text) where voiceKeys.handsFree:
            return releaseVoice(id: id, text: text)
        case .listening, .finishing:
            return []
        }
    }

    /// Whether the dictation running was started by the pair's tap (`voiceKeys.handsFree`) and still records: the panel's
    /// footer says how to stop it.
    public var listensHandsFree: Bool {
        guard case .listening = voice else { return false }
        return voiceKeys.handsFree
    }
}
