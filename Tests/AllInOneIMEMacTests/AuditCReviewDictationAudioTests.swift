import AllInOneIMEMac
import AVFAudio
import Foundation
import Testing

/// The review of 0.7.8's freeze audit, part C (F4): voice input's audio on its way to the speech analyzer
/// (`DictationAudio`, the input method's `DictationSession`). Since the microphone starts on an audio queue of its own
/// (a Bluetooth headset can take seconds) and the analyzer reaches its format in a task of its own, the analyzer's format
/// (`setTarget`) may be known before the microphone's (`input`), or with no microphone's at all. Whatever the order,
/// every buffer added once the analyzer's format is known comes back in it, as those added before it do; else what was
/// said is lost. Buffers made here: 48 kHz stereo Float32 (a microphone's), a 440 Hz tone; the analyzer's format 16 kHz
/// mono Int16 (what SpeechAnalyzer's best format typically is).
struct AuditCReviewDictationAudioTests {
    /// 16 kHz mono Int16, interleaved.
    static func target() throws -> AVAudioFormat {
        try #require(AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true))
    }

    /// 48 kHz stereo Float32, deinterleaved (an input node's).
    static func microphone() throws -> AVAudioFormat {
        try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
    }

    /// A tenth of a second of a 440 Hz tone in `format` (`microphone`), starting at frame `start`.
    static func tone(_ format: AVAudioFormat, start: Int = 0, frames: AVAudioFrameCount = 4_800) throws -> AVAudioPCMBuffer {
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
        buffer.frameLength = frames
        let channels = try #require(buffer.floatChannelData)
        for channel in 0..<Int(format.channelCount) {
            for frame in 0..<Int(frames) {
                channels[channel][frame] = Float(0.5 * sin(2 * Double.pi * 440 * Double(start + frame) / format.sampleRate))
            }
        }
        return buffer
    }

    /// `count` tenths of a second of the tone in `format` added in turn: what `add` gave back for each.
    static func added(_ audio: DictationAudio, _ count: Int, from format: AVAudioFormat) throws -> [AVAudioPCMBuffer?] {
        try (0..<count).map { index in audio.add(try tone(format, start: index * 4_800)) }
    }

    /// Whether each of `converted` came back, with frames, in `target`; what it saw if not.
    static func expectConverted(_ converted: [AVAudioPCMBuffer?], to target: AVAudioFormat, _ when: String,
                                sourceLocation: SourceLocation = #_sourceLocation) {
        for (index, buffer) in converted.enumerated() {
            guard let buffer else {
                Issue.record("buffer \(index + 1) of \(converted.count) added \(when) came back nil: dropped", sourceLocation: sourceLocation)
                continue
            }
            #expect(buffer.frameLength > 0 && buffer.format == target,
                    "buffer \(index + 1) added \(when): \(buffer.frameLength) frames in \(buffer.format)", sourceLocation: sourceLocation)
        }
    }

    /// The analyzer's format known first, then the microphone's (it took long to start): each buffer after them comes
    /// back converted.
    @Test func theAnalyzersFormatBeforeTheMicrophonesStillConverts() throws {
        let audio = DictationAudio(), target = try Self.target(), microphone = try Self.microphone()
        #expect(audio.setTarget(target).isEmpty, "nothing was added before")
        audio.input(microphone)
        Self.expectConverted(try Self.added(audio, 3, from: microphone), to: target, "after setTarget, then input")
    }

    /// The analyzer's format known, the microphone's never told (`input` not called): each buffer added comes back
    /// converted, from its own format.
    @Test func withoutTheMicrophonesFormatEachBufferStillConverts() throws {
        let audio = DictationAudio(), target = try Self.target(), microphone = try Self.microphone()
        #expect(audio.setTarget(target).isEmpty, "nothing was added before")
        Self.expectConverted(try Self.added(audio, 3, from: microphone), to: target, "after setTarget, with no input")
    }

    /// The order that works today: the microphone's format first, buffers kept until the analyzer's is known, then
    /// converted, as is each added after it.
    @Test func theMicrophonesFormatFirstConvertsAsBefore() throws {
        let audio = DictationAudio(), target = try Self.target(), microphone = try Self.microphone()
        audio.input(microphone)
        let before = try Self.added(audio, 2, from: microphone)
        #expect(before.allSatisfy { $0 == nil }, "given before the analyzer's format was known")
        let kept = audio.setTarget(target)
        #expect(kept.count == 2, "\(kept.count) of the 2 buffers kept came back")
        Self.expectConverted(kept, to: target, "before setTarget")
        Self.expectConverted(try Self.added(audio, 3, from: microphone), to: target, "after input, then setTarget")
    }
}
