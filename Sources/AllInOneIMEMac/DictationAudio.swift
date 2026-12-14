import AVFAudio

/// Voice input's audio on its way to the speech analyzer (the input method's `DictationSession`): each buffer of the
/// microphone, or of a file, converted to the format the analyzer takes (`target`: its sample rate, sample type and
/// channels); those that come before that format is known kept, and converted once it is (`setTarget`). Not thread-safe:
/// its owner calls it under a lock of its own.
public final class DictationAudio {
    /// The format the buffers come in (`input`).
    private var inputFormat: AVAudioFormat?
    /// The analyzer's format; nil: not known yet.
    public private(set) var target: AVAudioFormat?
    private var converter: AVAudioConverter?
    /// The buffers that came before `target` was known, copied (the tap reuses its own).
    private var pending: [AVAudioPCMBuffer] = []

    public init() {}

    /// The format the buffers come in: the microphone's input node's, or a file's.
    public func input(_ format: AVAudioFormat) { inputFormat = format }

    /// `buffer` as the analyzer takes it; nil while its format isn't known (`buffer` kept until it is: `setTarget`), or
    /// where it couldn't be converted.
    public func add(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard let target else {
            if let copy = buffer.copy() as? AVAudioPCMBuffer { pending.append(copy) }  // the tap reuses its buffers
            return nil
        }
        return convert(buffer, to: target)
    }

    /// The analyzer's format, now known: the buffers kept until now, as it takes them.
    public func setTarget(_ format: AVAudioFormat) -> [AVAudioPCMBuffer] {
        target = format
        if let inputFormat, inputFormat != format {
            converter = AVAudioConverter(from: inputFormat, to: format)
        }
        defer { pending.removeAll() }
        return pending.compactMap { convert($0, to: format) }
    }

    /// What the sample-rate converter holds back (a few milliseconds), handed over at the end; nil: nothing.
    public func drain() -> AVAudioPCMBuffer? {
        guard let converter, let target, let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: 4096) else { return nil }
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, inputStatus in
            inputStatus.pointee = .endOfStream
            return nil
        }
        return status != .error && output.frameLength > 0 ? output : nil
    }

    /// `buffer` converted to `format` (sample rate, sample type, channels).
    private func convert(_ buffer: AVAudioPCMBuffer, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let converter else {
            // Same format: still copied, the tap reuses its buffers.
            return buffer.format == format ? buffer.copy() as? AVAudioPCMBuffer : nil
        }
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        let supplied = Supplied(buffer)
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, inputStatus in
            guard let buffer = supplied.take() else {
                inputStatus.pointee = .noDataNow
                return nil
            }
            inputStatus.pointee = .haveData
            return buffer
        }
        guard status != .error, error == nil, output.frameLength > 0 else { return nil }
        return output
    }

    /// The one buffer a conversion is given, once (unchecked: the converter asks for it on the calling thread, within
    /// `convert`).
    private final class Supplied: @unchecked Sendable {
        private var buffer: AVAudioPCMBuffer?
        init(_ buffer: AVAudioPCMBuffer) { self.buffer = buffer }

        func take() -> AVAudioPCMBuffer? {
            defer { buffer = nil }
            return buffer
        }
    }
}
