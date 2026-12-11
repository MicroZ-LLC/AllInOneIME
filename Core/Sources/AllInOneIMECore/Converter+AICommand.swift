import Foundation

extension Converter {
    /// What an AI command works on (`runCommand`): for a preset, its mode (`WritingMode`: `mode` when given, as `convert`
    /// is asked, else from the command and the text, the other preset written inside it by the name it answers to now,
    /// "@improve also translates" applied) and the text without the other preset's name; for any other command, its text.
    func aiText(_ command: Command, _ text: String, mode: WritingMode?, config: Config) -> (mode: WritingMode?, text: String) {
        guard let preset = command.preset else { return (nil, text) }
        let other = config.presetName(preset == .improve ? .translate : .improve)
        var (parsed, rest) = mode.map { ($0, text) }
            ?? WritingMode.parse(command, text, trigger: config.commandTrigger, other: other)
        if parsed == .improve, config.improveTranslates { parsed = .both }
        return (parsed, rest)
    }

    /// An AI command's spec (`AICommand.Spec`) on `text`: a preset's in `mode` (`aiText`), with the user's jargon list when
    /// `@improve`'s prompt asks for it (less the entries `redaction` hides), or a prompt command's.
    func aiSpec(_ command: Command, _ text: String, mode: WritingMode?, config: Config, redaction: Redaction?) -> AICommand.Spec {
        guard command.preset != nil, let mode else { return AICommand.spec(command, text: text, config: config) }
        return AICommand.spec(mode, text: text, config: config) { [loadJargon] config in
            loadJargon(config).filter { redaction?.allows($0) ?? true }
        }
    }
}
