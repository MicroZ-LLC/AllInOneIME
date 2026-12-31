import AllInOneIMECore
import AllInOneIMEMac

@available(macOS 26.0, *)
protocol Dictating: AnyObject {
    var id: Int { get }
    func start(source: DictationSource)
    func stop()
    func cancel()
}

@available(macOS 26.0, *)
extension DictationSession: Dictating {}

@available(macOS 26.0, *)
extension ModelDictation: Dictating {}

@available(macOS 26.0, *)
enum Dictation {
    @MainActor
    static func session(id: Int, language: Language, settings: Config, jargon: (Config) -> [JargonEntry],
                        onText: @escaping ModelDictation.Text, onFinish: @escaping ModelDictation.Finish) -> any Dictating {
        guard usesModel(language, settings) else {
            return DictationSession(id: id, language: language, chinese: settings.typedChinese, onText: onText, onFinish: onFinish)
        }
        return ModelDictation(
            id: id, words: SpeechWords.list(from: jargon(settings)), onLevel: { VoiceLevel.heard($0) }, onText: onText, onFinish: onFinish)
    }

    static func usesModel(_ language: Language, _ settings: Config) -> Bool {
        settings.tries(.voiceModel) && SpeechHelper.isBuiltIn
            && (language != .chinese || settings.typedChinese == .simplified) && SpeechModel().isInstalled
    }
}
