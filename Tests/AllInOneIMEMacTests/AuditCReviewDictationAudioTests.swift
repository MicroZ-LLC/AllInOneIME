import AllInOneIMEMac
import AVFAudio
import Foundation
import Testing

struct AuditCReviewDictationAudioTests {
    static func target() throws -> AVAudioFormat {
        try #require(AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true))
    }

    static func microphone() throws -> AVAudioFormat {
        try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
    }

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

    static func added(_ audio: DictationAudio, _ count: Int, from format: AVAudioFormat) throws -> [AVAudioPCMBuffer?] {
        try (0..<count).map { index in audio.add(try tone(format, start: index * 4_800)) }
    }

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

    @Test func theAnalyzersFormatBeforeTheMicrophonesStillConverts() throws {
        let audio = DictationAudio(), target = try Self.target(), microphone = try Self.microphone()
        #expect(audio.setTarget(target).isEmpty, "nothing was added before")
        audio.input(microphone)
        Self.expectConverted(try Self.added(audio, 3, from: microphone), to: target, "after setTarget, then input")
    }

    @Test func withoutTheMicrophonesFormatEachBufferStillConverts() throws {
        let audio = DictationAudio(), target = try Self.target(), microphone = try Self.microphone()
        #expect(audio.setTarget(target).isEmpty, "nothing was added before")
        Self.expectConverted(try Self.added(audio, 3, from: microphone), to: target, "after setTarget, with no input")
    }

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
