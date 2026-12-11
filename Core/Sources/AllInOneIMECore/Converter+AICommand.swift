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

    /// A command's own prompt, hidden as the text is (`runCommand`'s `hide`): a prompt command's, or the presets' a preset
    /// in `mode` runs, as the user wrote them (`AICommand.prompts`); none for any other command.
    static func ownPrompts(_ command: Command, mode: WritingMode?, config: Config) -> [String] {
        command.custom?.prompt.map { [$0] } ?? mode.map { AICommand.prompts($0, config: config) } ?? []
    }

    /// An AI command's later round as one message to a CLI's session (`AICommand.sessionMessage`), its instructions (its
    /// prompt) hidden as a provider's request has them (`Redaction.protect`); nil for any other command.
    static func sessionMessage(_ spec: AICommand.Spec?, question: String, redaction: Redaction?) -> String? {
        spec.map { spec in
            let message = AICommand.sessionMessage(spec, question: question)
            return redaction?.scrub(message) ?? message
        }
    }

    /// An answer's text once it is all in: nil when there is none; an AI command's (`ai`) cut off at the token limit
    /// (`stopReason`) without the version it was writing then (`AICommand.droppingCutOff`).
    static func whole(_ text: String, ai: Bool, stopReason: String?) -> String? {
        let kept = ai && stopReason == "max_tokens" ? AICommand.droppingCutOff(text) : text
        return kept.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : kept
    }
}
