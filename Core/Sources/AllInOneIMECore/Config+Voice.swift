import Foundation

/// How long hands-free dictation goes on in all (`Config.voiceLimitMinutes`): it stops by itself then
/// (`Composer.voiceLimitReached`, on the session's clock), new words heard or not. A hold of the voice key has no limit.
public extension Config {
    /// The limit unless set, in minutes, and what it may be (a value outside is read as the nearest of them).
    static let defaultVoiceLimitMinutes = 10
    static let voiceLimitMinutesRange = 1...60
    /// The limits Settings offers, in minutes.
    static let offeredVoiceLimits = [1, 5, 10, 30, 60]

    /// `minutes` within `voiceLimitMinutesRange`.
    static func clampedVoiceLimit(_ minutes: Int) -> Int {
        min(max(minutes, voiceLimitMinutesRange.lowerBound), voiceLimitMinutesRange.upperBound)
    }

    /// How long hands-free dictation goes on in all before it stops by itself: `voiceLimitMinutes`, within 1…60.
    var voiceLimit: TimeInterval { TimeInterval(Self.clampedVoiceLimit(voiceLimitMinutes) * 60) }

    /// The limits Settings lists: those it offers, and the one set if it is another (by hand in the file: 15), in order.
    var voiceLimitChoices: [Int] {
        let set = Self.clampedVoiceLimit(voiceLimitMinutes)
        return Self.offeredVoiceLimits.contains(set) ? Self.offeredVoiceLimits : (Self.offeredVoiceLimits + [set]).sorted()
    }
}

// How voice input's settings are read from a config file and written to it: out of `init(from:)` and `encode(to:)`,
// already long (as `decodeTyping`).
extension Config {
    /// `voiceInputOn` and `voiceLimitMinutes` in `c`. The limit within 1…60 (a value outside clamped); 10 without it (a
    /// file from before the setting) or with a value that isn't a whole number an Int holds, not an error.
    static func decodeVoice(_ c: KeyedDecodingContainer<CodingKeys>, default d: Config) throws -> (Bool, Int) {
        let on = try c.decodeIfPresent(Bool.self, forKey: .voiceInput) ?? d.voiceInput
        let minutes = (try? c.decodeIfPresent(Int.self, forKey: .voiceLimitMinutes)).flatMap { $0 }
        return (on, minutes.map(clampedVoiceLimit) ?? d.voiceLimitMinutes)
    }

    /// The switch always written (as `voiceInput` was); the limit as it counts, only once set otherwise than 10: a file
    /// from before the setting doesn't gain the key (as `questionRounds`).
    func encodeVoice(into c: inout KeyedEncodingContainer<CodingKeys>) throws {
        try c.encode(voiceInput, forKey: .voiceInput)
        let minutes = Self.clampedVoiceLimit(voiceLimitMinutes)
        if minutes != Self.defaultVoiceLimitMinutes { try c.encode(minutes, forKey: .voiceLimitMinutes) }
    }
}

extension Config {
    /// A whole number as an Int; one past what an Int holds (from another device's file) as the least Int, which no
    /// setting's range holds: refused there, never a crash.
    static func whole(_ number: Double) -> Int { Int(exactly: number) ?? .min }
}
