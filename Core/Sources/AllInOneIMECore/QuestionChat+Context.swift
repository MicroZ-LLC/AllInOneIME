import Foundation

// MARK: - Fitting the model's context

extension QuestionChat {
    /// The context assumed for a model whose size the code doesn't know (`contextSize`; the on-device model's is
    /// `AppleModelBackend.contextSize`), in tokens: within what any model a provider serves today takes (a server of
    /// one's own behind the OpenAI-compatible API may take less), and far more than a conversation typed in the panel
    /// usually needs.
    public static let defaultContextSize = 32_000

    /// The context of `model` at `provider` (`baseURL`: an OpenAI-compatible provider's address), in tokens, where the
    /// code knows its family by its ID (review of 0.7.8): a Claude model's 200,000 (from Anthropic, Bedrock or any
    /// provider that serves one), Gemini's 1,000,000 at Google, OpenAI's own GPT models' 128,000 at OpenAI's address
    /// (their smallest today); any other `defaultContextSize`.
    public static func contextSize(_ provider: Provider, model: String, baseURL: String?) -> Int {
        let model = model.lowercased()
        if model.contains("claude") { return 200_000 }
        switch provider {
        case .gemini where model.hasPrefix("gemini"):
            return 1_000_000
        case .openai where model.hasPrefix("gpt-"):
            let host = baseURL.flatMap { URL(string: $0.trimmingCharacters(in: .whitespaces))?.host?.lowercased() }
            return host == "api.openai.com" ? 128_000 : defaultContextSize
        default:
            return defaultContextSize
        }
    }

    /// The context of the model a CLI's session answers with (`ClaudeSession`), by the family its agent uses: Claude's
    /// for Claude Code and Kiro CLI, OpenAI's GPT models' for Codex, Gemini's for Antigravity (`contextSize`).
    public static func contextSize(_ agent: SessionAgent) -> Int {
        switch agent {
        case .claude, .kiro: return contextSize(.anthropic, model: "claude", baseURL: nil)
        case .codex: return contextSize(.openai, model: "gpt-", baseURL: "https://api.openai.com/v1")
        case .antigravity: return contextSize(.gemini, model: "gemini", baseURL: nil)
        }
    }

    /// How much of an older answer is kept when it is shortened (`fit`, `fitting`): its start and its end, in Characters.
    static let keptHead = 120
    static let keptTail = 60
    /// What stands for the part of an answer left out.
    static let cut = " … "

    /// The tokens `request` takes as `AppleModel.estimatedTokens` counts them (on the high side): its system prompt and
    /// the text of its messages.
    static func estimatedTokens(_ request: ConverseRequest) -> Int {
        AppleModel.estimatedTokens(request.system.map(\.text).joined(separator: "\n\n"))
            + request.messages.reduce(0) { $0 + AppleModel.estimatedTokens($1.content.map(\.text).joined()) }
    }

    /// `message` (an answer) cut to its start and its end, `cut` between them; as it is when that is no shorter.
    static func shortened(_ message: ConverseRequest.Message) -> ConverseRequest.Message {
        let text = message.content.map(\.text).joined()
        guard text.count > keptHead + keptTail + cut.count else { return message }
        var out = message
        out.content = [.init(String(text.prefix(keptHead)) + cut + String(text.suffix(keptTail)))]
        return out
    }

    /// `request` (`request(_:question:config:guide:)`'s: the rounds so far as user and assistant turns, the question
    /// asked now last) made to fit `contextSize` tokens with `answerRoom` of them left for the answer, rather than
    /// failing (owner, 0.7.8: a conversation has no round limit): the first round stays, its question being what the
    /// conversation is about (its answer cut to its start and end when the round alone doesn't fit), then as many of the
    /// latest rounds as fit, whole; the rounds between them go. The question asked now is always sent, whole; when not even
    /// the first round fits beside it, it goes alone. A request that fits is returned as it is. Pure: the sizes are
    /// `estimatedTokens`'. `shortened`: something was left out.
    public static func fitting(_ request: ConverseRequest, contextSize: Int, answerRoom: Int) -> (request: ConverseRequest, shortened: Bool) {
        let budget = contextSize - answerRoom
        guard estimatedTokens(request) > budget, let question = request.messages.last, request.messages.count >= 3 else {
            return (request, false)
        }
        func fits(_ messages: [ConverseRequest.Message]) -> Bool {
            var candidate = request
            candidate.messages = messages + [question]
            return estimatedTokens(candidate) <= budget
        }
        let earlier = Array(request.messages.dropLast())
        var first = Array(earlier.prefix(2)), later = Array(earlier.dropFirst(2))
        if !fits(first), first.count == 2 { first[1] = shortened(first[1]) }
        var out = request
        guard fits(first) else {
            out.messages = [question]
            return (out, true)
        }
        // The latest rounds, a question and its answer each, newest first, while they fit.
        var kept: [ConverseRequest.Message] = []
        while later.count >= 2, fits(first + later.suffix(2) + kept) {
            kept = later.suffix(2) + kept
            later.removeLast(2)
        }
        out.messages = first + kept + [question]
        return (out, true)
    }

    /// The tokens a provider's model holds (`contextSize`: `defaultContextSize` where the code doesn't know its family),
    /// and the room left in them for the answer: the answer's limit (`maxTokens`), a quarter of the context at most.
    public static func providerFit(_ request: ConverseRequest, contextSize: Int = defaultContextSize,
                                   maxTokens: Int) -> (request: ConverseRequest, shortened: Bool) {
        fitting(request, contextSize: contextSize, answerRoom: min(maxTokens, contextSize / 4))
    }

    /// `request` made to fit the context of `provider`'s model: the on-device model's (`appleContextSize`, read only for
    /// it: `fit(_:contextSize:maxTokens:)`), or a provider's, `model` at `baseURL` (`providerFit`, `contextSize`).
    public static func fit(_ request: ConverseRequest, provider: Provider, model: String = "", baseURL: String? = nil,
                           appleContextSize: @autoclosure () -> Int, maxTokens: Int) -> (request: ConverseRequest, shortened: Bool) {
        guard provider != .apple else { return fit(request, contextSize: appleContextSize(), maxTokens: maxTokens) }
        return providerFit(request, contextSize: contextSize(provider, model: model, baseURL: baseURL), maxTokens: maxTokens)
    }

    /// `missing`, the rounds a CLI's session didn't see, told it with `question` (`ClaudeSession.message(_:after:)`), as
    /// many as fit in `contextSize` tokens (its agent's: `contextSize(_:)`) as a provider's request is fitted (`fitting`:
    /// the first round and the latest), half of them left for the agent's own instructions, tools and conversation and
    /// for the answer (review of 0.7.8: a long conversation answered elsewhere no longer overflows it). `shortened`: some
    /// of them were left out.
    public static func fitting(_ missing: [Round], question: String, contextSize: Int) -> (rounds: [Round], shortened: Bool) {
        let messages = missing.flatMap { [ConverseRequest.Message(role: "user", text: $0.question), .init(role: "assistant", text: $0.answer)] }
        let request = ConverseRequest(system: [], messages: messages + [.init(role: "user", text: question)],
                                      inferenceConfig: .init(maxTokens: nil, temperature: nil), additionalModelRequestFields: nil)
        let (fitted, shortened) = fitting(request, contextSize: contextSize, answerRoom: contextSize / 2)
        let kept = fitted.messages.dropLast().map { $0.content.map(\.text).joined() }
        let rounds = stride(from: 0, to: kept.count - 1, by: 2).map { Round(question: kept[$0], answer: kept[$0 + 1]) }
        return (rounds, shortened)
    }

    /// `request` made to fit a small context (Apple's on-device model: 4K tokens, 8K on macOS 27) by the same estimate
    /// and with the same room for the answer as `AppleModel.request`: the oldest answers lose their middles first, then
    /// rounds go as for any model (`fitting`: the first and the latest stay). The last question is always sent, whole.
    /// `shortened`: something was left out.
    public static func fit(_ request: ConverseRequest, contextSize: Int, maxTokens: Int) -> (request: ConverseRequest, shortened: Bool) {
        var out = request
        let room = min(maxTokens, AppleModel.answerRoom, contextSize / 3)
        func fits() -> Bool { estimatedTokens(out) + room <= contextSize }
        var shortened = false
        // The answers before the last question, oldest first.
        for index in out.messages.indices.dropLast() where !fits() && out.messages[index].role == "assistant" {
            let cut = Self.shortened(out.messages[index])
            guard cut != out.messages[index] else { continue }
            out.messages[index] = cut
            shortened = true
        }
        let fitted = fitting(out, contextSize: contextSize, answerRoom: room)
        return (fitted.request, shortened || fitted.shortened)
    }
}
