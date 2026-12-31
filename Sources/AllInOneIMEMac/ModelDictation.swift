import AllInOneIMECore
@preconcurrency import AVFoundation
import Foundation
import os

public enum DictationSource: Sendable {
    case microphone
    case file(URL, speed: Double)
}

public final class ModelDictation: @unchecked Sendable {
    public typealias Text = @MainActor @Sendable (String) -> Void
    public typealias Finish = @MainActor @Sendable (Result<String, Error>) -> Void
    private static let log = Logger(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "speech")

    public let id: Int
    private let words: String
    private let helper: SpeechHelper
    private let onLevel: @Sendable (Double?) -> Void
    private let onText: Text
    private let onFinish: Finish

    private let lock = NSLock()
    private let engine = AVAudioEngine()
    private let audioQueue = DispatchQueue(label: "com.allinoneime.inputmethod.voice-model-audio", qos: .userInitiated)
    private let audio = DictationAudio()
    private var tapInstalled = false
    private var timeline = SpeechTimeline()
    private var ended = false
    private var cancelled = false
    private var failure: Error?
    private var loudness = 0.0
    private var feeder: Task<Void, Never>?

    public init(id: Int, words: String, helper: SpeechHelper = .shared, onLevel: @escaping @Sendable (Double?) -> Void,
                onText: @escaping Text, onFinish: @escaping Finish) {
        (self.id, self.words, self.helper, self.onLevel) = (id, words, helper, onLevel)
        (self.onText, self.onFinish) = (onText, onFinish)
        if let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32, sampleRate: Double(SpeechTimeline.sampleRate), channels: 1, interleaved: false) {
            _ = audio.setTarget(format)
        }
    }

    public static func isChosen(_ language: Language, _ settings: Config,
                                isReady: () -> Bool = { SpeechHelper.isBuiltIn && SpeechModel().isInstalled }) -> Bool {
        settings.tries(.voiceModel) && (language != .chinese || settings.typedChinese == .simplified) && isReady()
    }

    public func start(source: DictationSource) {
        onLevel(nil)
        helper.warmUp()
        switch source {
        case .microphone: audioQueue.async { [self] in startMicrophone() }
        case let .file(url, speed): startFile(url, speed: speed)
        }
        Task { await run() }
    }

    public func stop() {
        end()
        onLevel(nil)
        audioQueue.async { [self] in stopMicrophone() }
    }

    public func cancel() {
        lock.withLock { cancelled = true }
        stop()
    }

    private func run() async {
        do {
            while !lock.withLock({ ended }) {
                if let piece = lock.withLock({ timeline.nextPiece() }) {
                    try await recognize(piece)
                } else {
                    try await Task.sleep(for: .milliseconds(50))
                }
            }
            while let piece = lock.withLock({ cancelled ? nil : timeline.nextPiece() }), piece.settles { try await recognize(piece) }
            if let piece = lock.withLock({ cancelled ? nil : timeline.lastPiece() }) { try await recognize(piece) }
            if let failure = lock.withLock({ failure }) { throw failure }
            finish(.success(lock.withLock { timeline.text }))
        } catch {
            stop()
            Self.log.error("the speech model failed: \(String(describing: error), privacy: .public)")
            let heard = lock.withLock { timeline.text }
            finish(heard.isEmpty ? .failure(error) : .success(heard))
        }
    }

    private func recognize(_ piece: SpeechTimeline.Piece) async throws {
        let answer = try await helper.recognize(piece.samples, words: words)
        let text: String? = lock.withLock {
            timeline.heard(SpeechText.heard(in: answer, words: words), in: piece)
            return cancelled ? nil : timeline.text
        }
        guard let text else { return }
        let onText = self.onText
        Task { @MainActor in onText(text) }
    }

    private func finish(_ result: Result<String, Error>) {
        guard !lock.withLock({ cancelled }) else { return }
        let onFinish = self.onFinish
        Task { @MainActor in onFinish(result) }
    }

    private func end() {
        let feeder: Task<Void, Never>? = lock.withLock {
            guard !ended else { return nil }
            ended = true
            if let rest = audio.drain() { timeline.add(Self.samples(of: rest)) }
            return self.feeder
        }
        feeder?.cancel()
    }

    private func feed(_ buffer: AVAudioPCMBuffer) {
        lock.withLock {
            guard !ended else { return }
            if let level = DictationAudio.level(of: buffer) {
                loudness += (level - loudness) * (level > loudness ? 0.6 : 0.25)
                onLevel(loudness)
            }
            if let converted = audio.add(buffer) { timeline.add(Self.samples(of: converted)) }
        }
    }

    private static func samples(of buffer: AVAudioPCMBuffer) -> [Float] {
        guard let channel = buffer.floatChannelData?[0] else { return [] }
        return Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
    }

    private func fail(_ error: Error) {
        lock.withLock { failure = error }
        end()
    }
}

extension ModelDictation {
    private func startMicrophone() {
        guard !lock.withLock({ ended }) else { return }
        do {
            let input = engine.inputNode, format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { throw SpeechFailure.noMicrophone }
            lock.withLock { audio.input(format) }
            input.installTap(onBus: 0, bufferSize: 2048, format: nil) { [weak self] buffer, _ in self?.feed(buffer) }
            tapInstalled = true
            engine.prepare()
            try engine.start()
        } catch {
            fail(error)
        }
    }

    private func stopMicrophone() {
        guard tapInstalled else { return }
        tapInstalled = false
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
    }

    private func startFile(_ url: URL, speed: Double) {
        do {
            let file = try AVAudioFile(forReading: url)
            lock.withLock { audio.input(file.processingFormat) }
            let started = ContinuousClock.now, rate = file.processingFormat.sampleRate * max(speed, 0.1)
            let task = Task.detached { [weak self] in
                while !Task.isCancelled, let self,
                      let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096),
                      (try? file.read(into: buffer, frameCount: 4096)) != nil, buffer.frameLength > 0 {
                    self.feed(buffer)
                    try? await Task.sleep(until: started + .seconds(Double(file.framePosition) / rate))
                }
            }
            lock.withLock { feeder = task }
        } catch {
            fail(error)
        }
    }
}
