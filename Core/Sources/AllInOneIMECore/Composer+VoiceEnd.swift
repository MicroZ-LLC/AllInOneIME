import Foundation

/// How a recording ends, said in the log. The shell says a recording's start and its final transcript ("voice 3 started
/// (zh)", "voice 3 finished (12 chars)"); every other end is the composer's, which knows why, and says it in the same
/// subsystem and category, one line: dropped, nothing of it in ("voice 3 cancelled (esc, 12 chars)"); what was heard so
/// far put in at once, the final transcript not waited for ("voice 3 finished (another key, 12 chars)"); stopped, the
/// final transcript to come ("voice 3 stopped (silence, 12 chars)", "voice 3 stopped (limit, 12 chars)", then the shell's
/// line). A fixed reason and how many characters were heard, never any of them (AGENTS.md rule 4). The user's own stop
/// (the voice key let go, the pair again, the action key) is the shell's line alone.
extension Composer {
    /// Why a recording ended, as the log says it.
    public enum VoiceEnd: String, Sendable {
        /// Esc.
        case esc
        /// Another key: one pressed with the voice key held (a shortcut's), or during hands-free dictation, or while the
        /// last one is being recognized (what was heard goes in first, then the key does what it does).
        case anotherKey = "another key"
        /// A click in the field, or anywhere while the voice key is held.
        case pointer
        /// The field left: another field or app, one of the app's own windows, the app's commit.
        case focusLost = "focus lost"
        /// The user away from the device (`InputSession.userAway`): the screen locked, the Mac asleep.
        case away
        /// Hands-free dictation heard nothing new for `voiceSilenceLimit`.
        case silence
        /// Hands-free dictation went on for its limit in all (`Config.voiceLimitMinutes`), new words heard or not.
        case limit
        /// Another recording started while this one was being recognized (`endFinishing`).
        case nextRecording = "next recording"
        /// The app dropped what was being typed (`appTookMarkedText`).
        case app
        /// A password field or secure input took the keys (`passwordFieldTakesOver`).
        case secureInput = "secure input"
        /// The draft finished otherwise while it ran (`finish`).
        case other
    }

    /// What became of what a recording heard as it ended, as the log says it.
    enum VoiceHeard: String {
        case dropped = "cancelled"
        case putIn = "finished"
        /// Its final transcript is still to come.
        case toCome = "stopped"
    }

    private static let voiceLog = CoreLog(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "ime")

    /// The recording on now ends, for `reason`: said in the log. Its id; nil, and nothing said, with none on.
    @discardableResult
    func voiceEnds(_ reason: VoiceEnd, heard: VoiceHeard = .dropped) -> Int? {
        guard let id = voice.id else { return nil }
        // Spaces alone are nothing heard: 0, as the end itself takes them (a cancel).
        let count = voice.text.trimmingCharacters(in: .whitespacesAndNewlines).count
        Self.voiceLog.notice("voice \(id) \(heard.rawValue) (\(reason.rawValue), \(count) chars)")
        return id
    }

    /// The recording `id`, the one on now, ends for `reason`: the shell drops it, and nothing it heard goes in unless the
    /// caller puts it in (`heard`, for the log).
    func cancelVoice(_ id: Int, refresh: Bool = true, because reason: VoiceEnd, heard: VoiceHeard = .dropped) -> [Effect] {
        voiceEnds(reason, heard: heard)
        voice = .off
        actsAfterVoice = false
        guard refresh else { return [.cancelVoice(id: id)] }
        setLevelOnePhase()
        return [.cancelVoice(id: id), .updateMarkedText, wantsPanel ? .showPanel : .hidePanel]
    }
}
