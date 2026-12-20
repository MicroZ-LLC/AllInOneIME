import AllInOneIMECore
import AllInOneIMEMac
import AVFoundation
import Foundation
import Speech

enum VoiceInput {
    static var isSupported: Bool {
        if #available(macOS 26.0, *) { return SpeechTranscriber.isAvailable }
        return false
    }

    static func locale(for language: Language, chinese: ChineseCharacters) -> Locale {
        switch language {
        case .chinese:
            switch chinese {
            case .simplified: return Locale(identifier: "zh_CN")
            case .taiwan: return Locale(identifier: "zh_TW")
            case .hongkong: return Locale(identifier: "zh_HK")
            }
        case .english: return Locale(identifier: "en_US")
        case .french: return Locale(identifier: "fr_FR")
        case .korean: return Locale(identifier: "ko_KR")
        case .hindi: return Locale(identifier: "hi_IN")
        }
    }

    enum MicrophoneAccess { case granted, notDetermined, denied }

    static var microphoneAccess: MicrophoneAccess {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return .granted
        case .notDetermined: return .notDetermined
        default: return .denied
        }
    }

    static func requestMicrophoneAccess() async -> Bool {
        guard Features.voiceInput else { return false }
        return await AVCaptureDevice.requestAccess(for: .audio)
    }

    static var fnKeyAction: FnKeyAction {
        FnKeyAction(usageType: CFPreferencesCopyAppValue("AppleFnUsageType" as CFString, "com.apple.HIToolbox" as CFString) as? Int)
    }

    static let microphoneSettingsURL =
        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!

    static func isModelInstalled(_ language: Language, chinese: ChineseCharacters) async -> Bool {
        guard #available(macOS 26.0, *),
              let locale = await SpeechTranscriber.supportedLocale(equivalentTo: locale(for: language, chinese: chinese))
        else { return false }
        let wanted = locale.identifier(.bcp47)
        return await SpeechTranscriber.installedLocales.contains { $0.identifier(.bcp47) == wanted }
    }

    static func downloadModel(_ language: Language, chinese: ChineseCharacters,
                              progress: @escaping @MainActor (Double) -> Void) async throws {
        guard #available(macOS 26.0, *) else { throw VoiceError.unsupportedSystem }
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: locale(for: language, chinese: chinese)) else {
            throw VoiceError.unsupportedLanguage
        }
        let transcriber = SpeechTranscriber(locale: locale, preset: .transcription)
        guard let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) else {
            return
        }
        let report = request.progress
        let poll = Task { @MainActor in
            while !Task.isCancelled {
                progress(report.fractionCompleted)
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        defer { poll.cancel() }
        try await request.downloadAndInstall()
        await progress(1)
    }

    @MainActor static var downloads: [Language: Double] = [:]
    @MainActor private static var observers: [Language: [(progress: (@MainActor (Double) -> Void)?,
                                                          done: @MainActor (Error?) -> Void)]] = [:]

    @MainActor
    static func startDownload(_ language: Language, chinese: ChineseCharacters, progress: (@MainActor (Double) -> Void)? = nil,
                              done: @escaping @MainActor (Error?) -> Void) {
        observers[language, default: []].append((progress, done))
        if let running = downloads[language] {
            progress?(running)
            return
        }
        downloads[language] = 0
        log.notice("downloading the \(language.rawValue, privacy: .public) speech model")
        Task { @MainActor in
            var failure: Error?
            do {
                try await downloadModel(language, chinese: chinese) { fraction in
                    downloads[language] = fraction
                    for observer in observers[language] ?? [] { observer.progress?(fraction) }
                }
            } catch {
                failure = error
                log.error("speech model download failed: \(String(describing: error), privacy: .public)")
            }
            downloads[language] = nil
            for observer in observers.removeValue(forKey: language) ?? [] { observer.done(failure) }
        }
    }
}

enum VoiceError: Error, LocalizedError {
    case unsupportedSystem
    case unsupportedLanguage
    case modelMissing(Language)
    case noMicrophone
    case noAudioFormat

    var errorDescription: String? {
        switch self {
        case .unsupportedSystem: return "语音输入需要 macOS 26 或更新版本"
        case .unsupportedLanguage: return "这台 Mac 不支持这种语言的语音识别"
        case let .modelMissing(language): return "\(language.displayName)语音模型未安装"
        case .noMicrophone: return "没有可用的麦克风"
        case .noAudioFormat: return "语音识别无法处理这个音频格式"
        }
    }
}

extension VoiceError: InterfaceDescribedError {
    var interfaceDescription: String? {
        guard !UIText.chinese else { return nil }
        switch self {
        case .unsupportedSystem: return "Voice input needs macOS 26 or later"
        case .unsupportedLanguage: return "This Mac can't recognize speech in this language"
        case let .modelMissing(language): return "The \(UIText.name(language)) speech model isn't installed"
        case .noMicrophone: return "No microphone available"
        case .noAudioFormat: return "Speech recognition can't use this audio format"
        }
    }
}

@available(macOS 26.0, *)
final class DictationSession: @unchecked Sendable {
    enum Source {
        case microphone
        case file(URL, speed: Double)
    }

    let id: Int
    let language: Language
    let chinese: ChineseCharacters
    private let onText: @MainActor (String) -> Void
    private let onFinish: @MainActor (Result<String, Error>) -> Void

    private let lock = NSLock()
    private let engine = AVAudioEngine()
    private let audioQueue = DispatchQueue(label: "com.allinoneime.inputmethod.voice-audio", qos: .userInitiated)
    private var tapInstalled = false
    private var audioStopped = false
    private var continuation: AsyncStream<AnalyzerInput>.Continuation?
    private let audio = DictationAudio()
    private var inputEnded = false
    private var cancelled = false
    private var finished = false
    private var analyzer: SpeechAnalyzer?
    private var finalized = ""
    private var volatile = ""
    private var feeder: Task<Void, Never>?
    private var loudness = 0.0

    init(id: Int, language: Language, chinese: ChineseCharacters,
         onText: @escaping @MainActor (String) -> Void,
         onFinish: @escaping @MainActor (Result<String, Error>) -> Void) {
        self.id = id
        self.language = language
        self.chinese = chinese
        self.onText = onText
        self.onFinish = onFinish
    }

    func start(source: Source) {
        VoiceLevel.heard(nil)
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        self.continuation = continuation
        switch source {
        case .microphone:
            audioQueue.async { [self] in startMicrophone() }
        case let .file(url, speed):
            do {
                try startFile(url, speed: speed)
            } catch {
                finish(.failure(error))
                return
            }
        }
        Task { await run(stream) }
    }

    func stop() {
        stopAudio()
        endInput()
    }

    func cancel() {
        lock.withLock { cancelled = true }
        stopAudio()
        endInput()
        let analyzer = lock.withLock { self.analyzer }
        if let analyzer { Task { await analyzer.cancelAndFinishNow() } }
    }

    private func run(_ stream: AsyncStream<AnalyzerInput>) async {
        var results: Task<Void, Error>?
        defer { results?.cancel() }
        do {
            let wanted = VoiceInput.locale(for: language, chinese: chinese)
            guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: wanted) else {
                throw VoiceError.unsupportedLanguage
            }
            guard await VoiceInput.isModelInstalled(language, chinese: chinese) else { throw VoiceError.modelMissing(language) }
            if !(await AssetInventory.reservedLocales).contains(where: { $0.identifier(.bcp47) == locale.identifier(.bcp47) }) {
                do {
                    _ = try await AssetInventory.reserve(locale: locale)
                } catch {
                    log.error("could not reserve the speech locale: \(String(describing: error), privacy: .public)")
                }
            }
            let transcriber = SpeechTranscriber(
                locale: locale, transcriptionOptions: [],
                reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
            guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
                throw VoiceError.noAudioFormat
            }
            let analyzer = SpeechAnalyzer(modules: [transcriber])
            let stop = lock.withLock { () -> Bool in
                self.analyzer = analyzer
                return cancelled
            }
            if stop { return }
            results = Task {
                for try await result in transcriber.results {
                    self.received(String(result.text.characters), isFinal: result.isFinal)
                }
            }
            try await analyzer.prepareToAnalyze(in: format)
            setTargetFormat(format)
            try await analyzer.start(inputSequence: stream)
            try await analyzer.finalizeAndFinishThroughEndOfInput()
            try await results?.value
            let text = lock.withLock { Self.join(finalized, volatile) }
            finish(.success(text))
        } catch {
            finish(.failure(error))
        }
    }

    private func received(_ text: String, isFinal: Bool) {
        let current: String = lock.withLock {
            if isFinal {
                finalized = Self.join(finalized, text)
                volatile = ""
            } else {
                volatile = text
            }
            return Self.join(finalized, volatile)
        }
        guard !lock.withLock({ cancelled }) else { return }
        let onText = self.onText
        Task { @MainActor in onText(current) }
    }

    static func join(_ a: String, _ b: String) -> String {
        let b = a.isEmpty ? b.trimmingCharacters(in: .whitespaces) : b
        guard let last = a.last, let first = b.first, !last.isWhitespace, !first.isWhitespace else { return a + b }
        let latin: (Character) -> Bool = { ($0.isLetter || $0.isNumber) && !String($0).containsHan }
        return (latin(last) || ".,!?;:".contains(last)) && latin(first) ? a + " " + b : a + b
    }

    private func finish(_ result: Result<String, Error>) {
        let deliver: Bool = lock.withLock {
            defer { finished = true }
            return !finished && !cancelled
        }
        stopAudio()
        guard deliver else { return }
        let onFinish = self.onFinish
        let trimmed = result.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        Task { @MainActor in onFinish(trimmed) }
    }

    private func startMicrophone() {
        guard !lock.withLock({ audioStopped }) else { return }
        do {
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { throw VoiceError.noMicrophone }
            lock.withLock { audio.input(format) }
            input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
                self?.feed(buffer)
            }
            tapInstalled = true
            engine.prepare()
            try engine.start()
        } catch {
            finish(.failure(error))
            endInput()
        }
    }

    private func startFile(_ url: URL, speed: Double) throws {
        let file = try AVAudioFile(forReading: url)
        lock.withLock { audio.input(file.processingFormat) }
        let task = Task.detached { [weak self] in
            let chunk: AVAudioFrameCount = 4096
            while !Task.isCancelled, let self {
                guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: chunk),
                      (try? file.read(into: buffer, frameCount: chunk)) != nil, buffer.frameLength > 0
                else { break }
                self.feed(buffer)
                let seconds = Double(buffer.frameLength) / file.processingFormat.sampleRate / max(speed, 0.1)
                try? await Task.sleep(for: .seconds(seconds))
            }
        }
        lock.withLock { feeder = task }
    }

    private func stopAudio() {
        let feeder = lock.withLock { () -> Task<Void, Never>? in
            defer { (audioStopped, self.feeder) = (true, nil) }
            return self.feeder
        }
        feeder?.cancel()
        VoiceLevel.heard(nil)
        audioQueue.async { [self] in
            guard tapInstalled else { return }
            tapInstalled = false
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
        }
    }

    private func feed(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        defer { lock.unlock() }
        guard !inputEnded else { return }
        if let level = Self.level(of: buffer) {
            loudness += (level - loudness) * (level > loudness ? 0.6 : 0.25)
            VoiceLevel.heard(loudness)
        }
        if let converted = audio.add(buffer) { continuation?.yield(AnalyzerInput(buffer: converted)) }
    }

    static func level(of buffer: AVAudioPCMBuffer) -> Double? {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return nil }
        let count = Int(buffer.frameLength)
        var sum: Float = 0
        for index in 0..<count { sum += samples[index] * samples[index] }
        guard sum.isFinite else { return nil }
        let decibels = 10 * log10(max(Double(sum) / Double(count), 1e-10))
        return min(max((decibels + 50) / 40, 0), 1)
    }

    private func setTargetFormat(_ format: AVAudioFormat) {
        lock.lock()
        defer { lock.unlock() }
        for converted in audio.setTarget(format) { continuation?.yield(AnalyzerInput(buffer: converted)) }
        if inputEnded {
            drainConverter()
            continuation?.finish()
        }
    }

    private func endInput() {
        lock.lock()
        defer { lock.unlock() }
        guard !inputEnded else { return }
        inputEnded = true
        if cancelled {
            continuation?.finish()
        } else if audio.target != nil {
            drainConverter()
            continuation?.finish()
        }
    }

    private func drainConverter() {
        if let output = audio.drain() { continuation?.yield(AnalyzerInput(buffer: output)) }
    }
}
