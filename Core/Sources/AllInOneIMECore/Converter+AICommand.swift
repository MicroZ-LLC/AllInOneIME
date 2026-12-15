import Foundation

extension Converter {
    /// What an AI command works on (`runCommand`): for a preset, its mode (`WritingMode`: `mode` when given, as `convert`
    /// is asked, else from the command and the text, the other preset written inside it by the name it answers to now,
    /// none when it is deleted, "@improve also translates" applied) and the text without the other preset's name; for any
    /// other command, its text. `plugins`: the installed plugins' names, as the command list has them (a preset renamed to
    /// one answers to its default name: `PresetCommand.name(in:custom:plugins:)`).
    func aiText(_ command: Command, _ text: String, mode: WritingMode?, config: Config, plugins: [String] = []) -> (mode: WritingMode?, text: String) {
        guard let preset = command.preset else { return (nil, text) }
        var (parsed, rest) = mode.map { ($0, text) }
            ?? WritingMode.parse(command, text, trigger: config.commandTrigger, offered: config.offeredPresetName(preset.other, plugins: plugins))
        if parsed == .improve, config.improveTranslates { parsed = .both }
        return (parsed, rest)
    }

    /// An AI command's spec (`AICommand.Spec`) on `text`: a preset's in `mode` (`aiText`), with the user's jargon list when
    /// `@improve`'s prompt asks for it (less the entries `redaction` hides), or a prompt command's. A preset is named as
    /// the command list names it, the plugins `plugins` installed (`aiText`).
    func aiSpec(_ command: Command, _ text: String, mode: WritingMode?, config: Config, redaction: Redaction?,
                plugins: [String] = []) -> AICommand.Spec {
        guard command.preset != nil, let mode else { return AICommand.spec(command, text: text, config: config) }
        return AICommand.spec(mode, text: text, config: config, plugins: plugins) { [loadJargon] config in
            loadJargon(config).filter { redaction?.allows($0) ?? true }
        }
    }

    /// The CLI chosen as the AI's session for a question or a conversation's later round (`runCommand`), another one chosen
    /// since the last look ending the old one's process first (`questionSessionsFollow`).
    func followedQuestionSession(_ config: Config) -> ClaudeSessionManager? {
        questionSessionsFollow(config)
        return questionSession(config)
    }

    /// The request `runCommand` sends to a provider: an AI command's (`spec`: round 1, or a later round with the rounds
    /// before it), a conversation's next question (`chat`), a command's, or a command's refine (`turns`).
    static func commandRequest(_ command: Command, spec: AICommand.Spec?, input: String, turns: [Refinement.Turn], chat: Bool,
                               guide: String?, config: Config) -> ConverseRequest {
        if let spec {
            guard chat else { return AICommand.request(spec, input: input, config: config) }
            let rounds = Array(QuestionChat.rounds(first: input, turns: turns, latest: nil).dropLast())
            return AICommand.request(spec, rounds: rounds, instruction: turns.last?.instruction ?? "", config: config)
        }
        if chat { return QuestionChat.request(first: input, turns: turns, config: config, guide: guide) }
        return turns.isEmpty ? Prompt.commandRequest(command, input: input, config: config, guide: guide)
            : Prompt.commandRefineRequest(command, input: input, config: config, turns: turns)
    }

    /// `request` with who the user is in the window in front (`Prompt.yourName`) as the last of its instructions: for
    /// `@translate` and `@improve` on the window's text ("@translate 这个"), which is what they rewrite, so the line can't
    /// go in it. Hidden as a command's own prompt is (`runCommand`'s `hide`); no name, `request` as it is.
    static func told(_ yourName: String, _ request: ConverseRequest) -> ConverseRequest {
        guard let line = Prompt.yourName(yourName) else { return request }
        var told = request
        told.system.append(.init(line))
        return told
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

    /// An answer's text once it is all in: nil when there is none; an AI command's (`ai`) with its block closed where the
    /// answer ended in it, and cut off at the token limit (`stopReason`) without the version it was writing then where
    /// one before it is finished (`AICommand.whole`), read on its lines as cleaned (`cleaned`).
    static func whole(_ text: String, ai: Bool, stopReason: String?) -> String? {
        let kept = ai ? AICommand.whole(cleaned(text).joined(separator: "\n"), cutOff: stopReason == "max_tokens") : text
        return kept.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : kept
    }
}
