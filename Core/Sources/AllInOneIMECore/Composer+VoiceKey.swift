import Foundation

/// The voice key (`ModifierRoles.voiceHold`: fn on the Mac, the right Ctrl on Windows) held on its own: armed on its
/// press, dictation starts once it has been held alone for `voiceArmDelay`, and stops on its release. Keys are pressed
/// with it too (fn-F, fn-←; Ctrl is the shortcuts' modifier on Windows), so anything joining it before dictation starts (a
/// key, also one the input method never sees, such as a fn shortcut the system takes; another modifier; a mouse button,
/// the wheel, or the pointer moved) makes it a shortcut's: nothing is recorded and nothing is said. A key or a click while
/// it records makes it one too: what was recorded is dropped at its release, nothing goes in. Its press and release
/// always reach the app as well. Tapped with ⌃ on the Mac, it dictates hands-free instead (Composer+VoicePair.swift).
extension Composer {
    /// Dictation (hold fn, or tap it with ⌃).
    public enum Voice: Equatable, Sendable {
        case off
        /// Recording; `text` is what has been recognized so far.
        case listening(id: Int, text: String)
        /// The key was released (hands-free: tapped again); waiting for the final transcript.
        case finishing(id: Int, text: String)

        public var id: Int? {
            switch self {
            case .off: return nil
            case let .listening(id, _), let .finishing(id, _): return id
            }
        }

        public var text: String {
            switch self {
            case .off: return ""
            case let .listening(_, text), let .finishing(_, text): return text
            }
        }

        /// Recording now: not off, nor stopped and waiting for its final transcript.
        public var isListening: Bool {
            if case .listening = self { return true }
            return false
        }
    }

    /// What is kept of the voice key and its hands-free pair (`ModifierRoles.voiceToggle`) between changes of the
    /// modifiers.
    struct VoiceKeys {
        /// The voice key is down on its own and dictation hasn't started yet.
        var armed = false
        /// Whether the voice key's events tell its left and right keys apart (device bits).
        var sided = false
        /// When the voice key went down, armed (the modifier change's time).
        var pressedAt: TimeInterval = 0
        /// The pair: when the first of its keys went down on its own, and whether the other has joined it since (nil once
        /// anything else happens).
        var pair: (at: TimeInterval, both: Bool)?
        /// The dictation running was started by the pair: it goes on with no key held (`listensHandsFree`). False once
        /// it ends (`Composer.voice`).
        var handsFree = false
        /// Neither the hold nor the pair starts dictation now: clipboard history's panel shows (the session's, told with
        /// each change of the modifiers), whose keys are its own, and which would hide the recording's mark and footer.
        var heldOff = false

        /// A key went down: no hold or pair goes on across it.
        mutating func keyPressed() { (armed, pair) = (false, nil) }
    }

    /// `VoiceKeys.armed`.
    var voiceArmed: Bool {
        get { voiceKeys.armed }
        set { voiceKeys.armed = newValue }
    }

    /// How long the voice key must be held on its own before dictation starts (so shortcuts with it and taps never touch
    /// the microphone): long enough for a key held while reaching for another or aiming a click (0.2 s before 0.7.7
    /// started dictation then). The same for the right Ctrl on Windows (one behaviour).
    public static let voiceArmDelay: TimeInterval = 0.45

    /// How long hands-free dictation goes on hearing no new words before it stops by itself, as the pair's tap stops it
    /// (`voiceSilent`, on the session's clock: InputSession+Voice.swift): it was left on. A hold never stops on its own.
    public static let voiceSilenceLimit: TimeInterval = 30

    /// The voice key: arms on press, dictation runs while it is held, stops on release. Nil for
    /// modifier changes that are for the Shift logic.
    func handleVoiceKey(key: Key, modifiers: KeyModifiers, timestamp: TimeInterval) -> [Effect]? {
        if let toggled = voicePairChanged(key: key, modifiers: modifiers, timestamp: timestamp) { return toggled }
        let voiceKey = modifierRoles.voiceHold, (held, either, sides) = voiceKeyBits
        let sided = !modifiers.isDisjoint(with: sides)
        // A hold's dictation (a hands-free one goes on with no key held: fn alone does nothing then).
        if case let .listening(id, text) = voice, !voiceKeys.handsFree {
            // Released, also when the release itself went unseen (another modifier changed meanwhile).
            let released = voiceKeys.sided ? !modifiers.contains(held) : !modifiers.contains(either)
            // A key or the pointer used since its press: a shortcut's after all (one the app took, unseen here).
            if released { return shortcutCause(releasedAt: timestamp).map { cancelVoice(id, because: $0) } ?? releaseVoice(id: id, text: text) }
            return key == voiceKey ? [] : nil
        }
        guard key == voiceKey else {
            voiceArmed = false  // another modifier joined in: not a hold on its own
            return nil
        }
        shiftPressedAt = nil
        let down = sided ? modifiers.contains(held) : modifiers.contains(either)
        if down {
            // Also while the last dictation is being recognized: started, it puts that one's words in first (`voiceHeld`).
            let others = modifiers.subtracting([either, held, .capsLock])
            guard others.isEmpty, !voice.isListening, voiceEnabled, engine != nil, !voiceKeys.heldOff else {
                voiceArmed = false
                return []
            }
            (voiceKeys.armed, voiceKeys.sided, voiceKeys.pressedAt) = (true, sided, timestamp)
            return [.armVoice(delay: Self.voiceArmDelay)]
        }
        guard voiceArmed else { return [] }
        voiceArmed = false
        // Released before dictation started: a tap, which says how to talk where the system does nothing on it
        // (`tapSaysHowToTalk`); not after a shortcut with it, nor with the pointer moved meanwhile.
        let heldFor = max(timestamp - voiceKeys.pressedAt, 0)
        return heldAlone(for: heldFor) && !pointerMovedWithin(heldFor) && tapSaysHowToTalk ? [.notice(messages.holdToTalk)] : []
    }

    /// Whether a tap of the voice key may say how to talk: only where the system itself does nothing on it, as people tap
    /// fn (🌐) to switch the input source or open Emoji & Symbols. fn's action as the shell reads it (`fnKeyAction`):
    /// "Do Nothing" only, not where the shell can't tell (nil). A modifier's tap alone (Windows' right Ctrl) is no
    /// system's action: it says so as before.
    private var tapSaysHowToTalk: Bool {
        modifierRoles.voiceHold.modifierKind != nil || fnKeyAction() == .nothing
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

    /// The voice key let go at `timestamp` while its dictation records: what made the hold a shortcut's after all (a key
    /// or the pointer used since its press, anywhere), nil if nothing did.
    private func shortcutCause(releasedAt timestamp: TimeInterval) -> VoiceEnd? {
        let heldFor = max(timestamp - voiceKeys.pressedAt, 0)
        return keyPressedWithin(heldFor) ? .anotherKey : pointerUsedWithin(heldFor) ? .pointer : nil
    }

    /// `voiceArmDelay` after `.armVoice`: starts dictation if the key is still held on its own
    /// (`stillHeld` false, e.g. its release went unseen or a mouse button is down, disarms), with no key pressed, the
    /// pointer unused and unmoved (`pointerMoved`: where the shell can tell) since its press; `now` on the modifier
    /// changes' clock (none: nothing to look back on).
    public func voiceHoldElapsed(stillHeld: Bool = true, now: TimeInterval? = nil,
                                 pointerMoved: (TimeInterval) -> Bool = { _ in false }) -> [Effect] {
        let heldFor = now.map { max($0 - voiceKeys.pressedAt, 0) } ?? 0
        return forField(voiceHeld(stillHeld: stillHeld && heldAlone(for: heldFor) && !pointerMoved(heldFor)))
    }

    /// `voiceHoldElapsed`, before `forField`.
    private func voiceHeld(stillHeld: Bool) -> [Effect] {
        guard voiceArmed, !voice.isListening else { return [] }
        (voiceKeys.armed, voiceKeys.handsFree) = (false, false)
        return stillHeld ? endFinishing() + startVoice() : []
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
