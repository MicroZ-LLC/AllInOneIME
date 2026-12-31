import AllInOneIMECore
import AllInOneIMEMac
import AVFoundation
import Foundation

@available(macOS 26.0, *)
protocol Dictating: AnyObject {
    var id: Int { get }
    func start(source: DictationSession.Source)
    func stop()
    func cancel()
}

@available(macOS 26.0, *)
extension DictationSession: Dictating {}

@available(macOS 26.0, *)
enum Dictation {
    typealias Text = @MainActor (String) -> Void
    typealias Finish = @MainActor (Result<String, Error>) -> Void

    @MainActor
    static func session(id: Int, language: Language, settings: Config, jargon: (Config) -> [JargonEntry],
                        onText: @escaping Text, onFinish: @escaping Finish) -> any Dictating {
        guard usesModel(language, settings) else {
            return DictationSession(id: id, language: language, chinese: settings.typedChinese, onText: onText, onFinish: onFinish)
        }
        return ModelDictation(id: id, words: SpeechWords.list(from: jargon(settings)), onText: onText, onFinish: onFinish)
    }

    static func usesModel(_ language: Language, _ settings: Config) -> Bool {
        settings.tries(.voiceModel) && SpeechHelper.isBuiltIn
            && (language != .chinese || settings.typedChinese == .simplified) && SpeechModel().isInstalled
    }
}

@available(macOS 26.0, *)
final class ModelDictation: Dictating, @unchecked Sendable {
    let id: Int
    private let words: String
    private let onText: Dictation.Text
    private let onFinish: Dictation.Finish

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

    init(id: Int, words: String, onText: @escaping Dictation.Text, onFinish: @escaping Dictation.Finish) {
        (self.id, self.words, self.onText, self.onFinish) = (id, words, onText, onFinish)
        if let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32, sampleRate: Double(SpeechTimeline.sampleRate), channels: 1, interleaved: false) {
            _ = audio.setTarget(format)
        }
    }

    func start(source: DictationSession.Source) {
        VoiceLevel.heard(nil)
        SpeechHelper.shared.warmUp()
        switch source {
        case .microphone: audioQueue.async { [self] in startMicrophone() }
        case let .file(url, speed): startFile(url, speed: speed)
        }
        Task { await run() }
    }

    func stop() {
        end()
        VoiceLevel.heard(nil)
        audioQueue.async { [self] in stopMicrophone() }
    }

    func cancel() {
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
            log.error("the speech model failed: \(String(describing: error), privacy: .public)")
            let heard = lock.withLock { timeline.text }
            finish(heard.isEmpty ? .failure(error) : .success(heard))
        }
    }

    private func recognize(_ piece: SpeechTimeline.Piece) async throws {
        let answer = try await SpeechHelper.shared.recognize(piece.samples, words: words)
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
            if let level = DictationSession.level(of: buffer) {
                loudness += (level - loudness) * (level > loudness ? 0.6 : 0.25)
                VoiceLevel.heard(loudness)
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

@available(macOS 26.0, *)
extension ModelDictation {
    private func startMicrophone() {
        guard !lock.withLock({ ended }) else { return }
        do {
            let input = engine.inputNode, format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { throw VoiceError.noMicrophone }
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
            let task = Task.detached { [weak self] in
                while !Task.isCancelled, let self,
                      let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096),
                      (try? file.read(into: buffer, frameCount: 4096)) != nil, buffer.frameLength > 0 {
                    self.feed(buffer)
                    try? await Task.sleep(for: .seconds(Double(buffer.frameLength) / file.processingFormat.sampleRate / max(speed, 0.1)))
                }
            }
            lock.withLock { feeder = task }
        } catch {
            fail(error)
        }
    }
}
