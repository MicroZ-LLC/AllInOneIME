import Foundation

/// The voice key (`ModifierRoles.voiceHold`: fn on the Mac, the right Ctrl on Windows) held on its own: armed on its
/// press, dictation starts once it has been held alone for `voiceArmDelay`, and stops on its release. Keys are pressed
/// with it too (fn-F, fn-←; Ctrl is the shortcuts' modifier on Windows), so anything joining it before dictation starts (a
/// key, also one the input method never sees, such as a fn shortcut the system takes; another modifier; a mouse button,
/// the wheel, or the pointer moved) makes it a shortcut's: nothing is recorded and nothing is said. A key or a click while
/// it records makes it one too: what was recorded is dropped at its release, nothing goes in. Its press and release
/// always reach the app as well.
extension Composer {
    /// How long the voice key must be held on its own before dictation starts (so shortcuts with it and taps never touch
    /// the microphone): long enough for a key held while reaching for another or aiming a click (0.2 s before 0.7.7
    /// started dictation then). The same for the right Ctrl on Windows (one behaviour).
    public static let voiceArmDelay: TimeInterval = 0.45

    /// The voice key: arms on press, dictation runs while it is held, stops on release. Nil for
    /// modifier changes that are for the Shift logic.
    func handleVoiceKey(key: Key, modifiers: KeyModifiers, timestamp: TimeInterval) -> [Effect]? {
        let voiceKey = modifierRoles.voiceHold, (held, either, sides) = voiceKeyBits
        let sided = !modifiers.isDisjoint(with: sides)
        if case let .listening(id, text) = voice {
            // Released, also when the release itself went unseen (another modifier changed meanwhile).
            let released = voiceKeySided ? !modifiers.contains(held) : !modifiers.contains(either)
            // A key or the pointer used since its press: a shortcut's after all (one the app took, unseen here).
            if released { return heldAlone(for: max(timestamp - voicePressedAt, 0)) ? releaseVoice(id: id, text: text) : cancelVoice(id) }
            return key == voiceKey ? [] : nil
        }
        guard key == voiceKey else {
            voiceArmed = false  // another modifier joined in: not a hold on its own
            return nil
        }
        shiftPressedAt = nil
        let down = sided ? modifiers.contains(held) : modifiers.contains(either)
        if down {
            let others = modifiers.subtracting([either, held, .capsLock])
            guard others.isEmpty, voice == .off, voiceEnabled, engine != nil else {
                voiceArmed = false
                return []
            }
            (voiceArmed, voiceKeySided, voicePressedAt) = (true, sided, timestamp)
            return [.armVoice(delay: Self.voiceArmDelay)]
        }
        guard voiceArmed else { return [] }
        voiceArmed = false
        // Released before dictation started: a tap, which says how to talk; not after a shortcut with it, nor with the
        // pointer moved meanwhile.
        let heldFor = max(timestamp - voicePressedAt, 0)
        return heldAlone(for: heldFor) && !pointerMovedWithin(heldFor) ? [.notice(messages.holdToTalk)] : []
    }

    /// The bits of a modifier change that tell the voice key down: its own key's (`held`: the right Ctrl's side bit; fn's
    /// own) and its kind's (`either`: Ctrl, for a change that tells no sides), and those that tell its kind's sides apart
    /// (none for fn, which is one key).
    private var voiceKeyBits: (held: Modifiers, either: Modifiers, sides: Modifiers) {
        guard case let .modifier(kind, side) = modifierRoles.voiceHold else { return (.function, .function, []) }
        return (Modifiers.side(side, of: kind), Modifiers.kind(kind), Modifiers.sides(of: kind))
    }

    /// The modifiers a key pressed while the voice key is held carries for it: Ctrl on Windows (Ctrl+Enter), none for fn,
    /// which no key down carries (`Modifiers.function`).
    var voiceKeyWithKeys: Modifiers { modifierRoles.voiceHold.modifierKind.map(Modifiers.kind) ?? [] }

    /// Whether no key went down and the pointer wasn't used in the last `seconds`, anywhere.
    private func heldAlone(for seconds: TimeInterval) -> Bool {
        !keyPressedWithin(seconds) && !pointerUsedWithin(seconds)
    }

    /// `voiceArmDelay` after `.armVoice`: starts dictation if the key is still held on its own
    /// (`stillHeld` false, e.g. its release went unseen or a mouse button is down, disarms), with no key pressed, the
    /// pointer unused and unmoved (`pointerMoved`: where the shell can tell) since its press; `now` on the modifier
    /// changes' clock (none: nothing to look back on).
    public func voiceHoldElapsed(stillHeld: Bool = true, now: TimeInterval? = nil,
                                 pointerMoved: (TimeInterval) -> Bool = { _ in false }) -> [Effect] {
        let heldFor = now.map { max($0 - voicePressedAt, 0) } ?? 0
        return forField(voiceHeld(stillHeld: stillHeld && heldAlone(for: heldFor) && !pointerMoved(heldFor)))
    }

    /// `voiceHoldElapsed`, before `forField`.
    private func voiceHeld(stillHeld: Bool) -> [Effect] {
        guard voiceArmed, voice == .off else { return [] }
        voiceArmed = false
        return stillHeld ? startVoice() : []
    }
}

extension Composer.Messages {
    /// What a tap of the voice key says (`holdToTalk`), with the key as `terms` name it: fn alone ("Hold fn to talk"), the
    /// right Ctrl with its side ("Hold right Ctrl to talk").
    static func holdToTalk(_ t: InterfaceWords, _ terms: PlatformTerms) -> String {
        let key = terms.voiceKey
        return terms.voiceKeyHasSide ? t.tr("按住右 \(key) 说话", "Hold right \(key) to talk") : t.tr("按住 \(key) 说话", "Hold \(key) to talk")
    }
}
