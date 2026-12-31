import AVFAudio

public final class DictationAudio {
    private var inputFormat: AVAudioFormat?
    public private(set) var target: AVAudioFormat?
    private var converter: AVAudioConverter?
    private var pending: [AVAudioPCMBuffer] = []

    public init() {}

    public func input(_ format: AVAudioFormat) {
        inputFormat = format
        if let target { converter = Self.converter(from: format, to: target) }
    }

    public func add(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard let target else {
            if let copy = buffer.copy() as? AVAudioPCMBuffer { pending.append(copy) }
            return nil
        }
        return convert(buffer, to: target)
    }

    public func setTarget(_ format: AVAudioFormat) -> [AVAudioPCMBuffer] {
        target = format
        if let inputFormat { converter = Self.converter(from: inputFormat, to: format) }
        defer { pending.removeAll() }
        return pending.compactMap { convert($0, to: format) }
    }

    public func drain() -> AVAudioPCMBuffer? {
        guard let converter, let target, let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: 4096) else { return nil }
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, inputStatus in
            inputStatus.pointee = .endOfStream
            return nil
        }
        return status != .error && output.frameLength > 0 ? output : nil
    }

    public static func level(of buffer: AVAudioPCMBuffer) -> Double? {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return nil }
        let count = Int(buffer.frameLength)
        var sum: Float = 0
        for index in 0..<count { sum += samples[index] * samples[index] }
        guard sum.isFinite else { return nil }
        let decibels = 10 * log10(max(Double(sum) / Double(count), 1e-10))
        return min(max((decibels + 50) / 40, 0), 1)
    }

    private static func converter(from input: AVAudioFormat, to target: AVAudioFormat) -> AVAudioConverter? {
        input == target ? nil : AVAudioConverter(from: input, to: target)
    }

    private func convert(_ buffer: AVAudioPCMBuffer, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        if buffer.format == format { return buffer.copy() as? AVAudioPCMBuffer }
        if converter?.inputFormat != buffer.format { converter = Self.converter(from: buffer.format, to: format) }
        guard let converter else { return nil }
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

    private final class Supplied: @unchecked Sendable {
        private var buffer: AVAudioPCMBuffer?
        init(_ buffer: AVAudioPCMBuffer) { self.buffer = buffer }

        func take() -> AVAudioPCMBuffer? {
            defer { buffer = nil }
            return buffer
        }
    }
}
