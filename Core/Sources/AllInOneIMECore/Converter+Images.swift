import Foundation

// MARK: - Screenshots asked about (`QuestionConversation.attachments`)

/// A question's screenshots: each round's text goes with its question (`Prompt.withScreenshot`, the first question's put
/// there by the composer), and its image, made smaller (`PromptImage`), only to an AI that can see it: the provider's
/// model (`Provider.seesImages`), or a question session's CLI (`SessionDriver.message(_:images:)`). Never when the words to
/// hide took something out (`Redaction`): the image would show it.
extension Converter {
    /// `turns` with each follow-up's screenshot text (rounds 1 on; round 0's is in the first question already).
    static func withScreenshots(_ turns: [Refinement.Turn], _ conversation: QuestionConversation?) -> [Refinement.Turn] {
        withScreenshotsAndLayers(turns, conversation).turns
    }

    /// `withScreenshots` together with the exact UTF-16 escaped-layer ranges for each turn's instruction.
    static func withScreenshotsAndLayers(_ turns: [Refinement.Turn], _ conversation: QuestionConversation?)
        -> (turns: [Refinement.Turn], escapedLayers: [[NSRange]]) {
        guard let attachments = conversation?.attachments, !attachments.isEmpty else {
            return (turns, Array(repeating: [], count: turns.count))
        }
        var outTurns: [Refinement.Turn] = []
        var outLayers: [[NSRange]] = []
        for (index, turn) in turns.enumerated() {
            if let attachment = attachments[index + 1] {
                var updated = turn
                let built = Prompt.withScreenshotWithLayers(turn.instruction, attachment.text)
                updated.instruction = built.text
                outTurns.append(updated)
                outLayers.append(built.escapedLayers)
            } else {
                outTurns.append(turn)
                outLayers.append([])
            }
        }
        return (outTurns, outLayers)
    }

    /// Hides a command's input, its own prompts, its turns, and any rounds a CLI session hasn't seen yet, passing
    /// prompt-constructed XML-escaped layer boundaries for `input` and each turn's instruction.
    static func hideCommandInputs(
        _ input: String, inputLayers: [NSRange], ownPrompts: [String], turns: [Refinement.Turn],
        turnEscapedLayers: [[NSRange]], missing: [QuestionChat.Round], chat: Bool,
        redaction: inout Redaction?
    ) -> (sent: String, last: String, missing: [QuestionChat.Round]) {
        let promptInputs = [PromptText(input, escapedLayers: inputLayers)] + ownPrompts.map { PromptText($0) }
        let sent = redaction?.hide(promptInputs).first ?? input
        let last = hideTurns(turns, turnEscapedLayers: turnEscapedLayers, with: &redaction,
                             wrap: chat ? { $0 } : Prompt.refineMessage) ?? sent
        // Each round with its own question's layers, not by its text: a screenshot's question and the same text typed in
        // another round are hidden apart. `missing` keeps the rounds' order, and equal rounds are missing together.
        var layered = Array(zip(QuestionChat.rounds(first: input, turns: turns, latest: nil), [inputLayers] + turnEscapedLayers))
        let rounds = missing.map { round in
            var layers: [NSRange] = []
            if let index = layered.firstIndex(where: { $0.0 == round }) {
                layers = layered[index].1
                layered.removeSubrange(...index)
            }
            return QuestionChat.Round(question: redaction?.hide(round.question, escapedLayers: layers) ?? round.question,
                                      answer: redaction?.hide(round.answer) ?? round.answer)
        }
        return (sent, last, rounds)
    }

    /// How many values were hidden (`Redaction`), and the images to send of `conversation` (`images`).
    static func hiddenAndImages(_ redaction: Redaction?, _ conversation: QuestionConversation?) -> (Int, [Int: PromptImage]) {
        let hidden = redaction?.count ?? 0
        return (hidden, images(conversation, hidden: hidden))
    }

    /// The images to send, by round: none when anything was hidden from the model.
    static func images(_ conversation: QuestionConversation?, hidden: Int) -> [Int: PromptImage] {
        guard hidden == 0 else { return [:] }
        return conversation?.attachments.compactMapValues(\.image) ?? [:]
    }

    /// `request` with `images` on the user messages of their rounds (the n-th user message is round n), for a provider
    /// whose model can see them; as it is for one that can't.
    static func attaching(_ images: [Int: PromptImage], to request: ConverseRequest, config: Config) -> ConverseRequest {
        let provider = config.provider, settings = config.settings(for: provider)
        guard !images.isEmpty, provider.seesImages(model: settings.model ?? "", baseURL: settings.baseURL) else { return request }
        var request = request
        var round = 0
        for index in request.messages.indices where request.messages[index].role == "user" {
            if let image = images[round] { request.messages[index].images = [image] }
            round += 1
        }
        return request
    }

    /// The part of the cache key the images sent are: another screenshot is asked again.
    static func imagesKey(_ images: [Int: PromptImage]) -> String {
        images.isEmpty ? "" : "|images:" + images.keys.sorted().compactMap { images[$0]?.fingerprint }.joined(separator: ",")
    }

    /// The part of the cache key the XML-escaped layers are (`PromptText`), the input's then each turn's: a screenshot's
    /// `AT&amp;T` is put back as `AT&T`, the same text typed as it is.
    static func layersKey(_ layers: [[NSRange]]) -> String {
        guard layers.contains(where: { !$0.isEmpty }) else { return "" }
        return "|layers:" + layers.map { $0.map { "\($0.location)+\($0.length)" }.joined(separator: ",") }.joined(separator: ";")
    }
}

// MARK: - A screenshot in each provider's request (`HTTPProviders.makeRequest`)

extension HTTPProviders {
    /// The Claude API's message: its images (`PromptImage`) as image blocks before the text; none: the text alone.
    static func anthropicMessage(_ message: ConverseRequest.Message) -> [String: Any] {
        let text = message.content.map(\.text).joined()
        guard !message.images.isEmpty else { return ["role": message.role, "content": text] }
        let images: [[String: Any]] = message.images.map {
            ["type": "image", "source": ["type": "base64", "media_type": $0.mediaType, "data": $0.base64]]
        }
        return ["role": message.role, "content": images + [["type": "text", "text": text]]]
    }

    /// Gemini's parts: its images as `inline_data` before the text.
    static func geminiParts(_ message: ConverseRequest.Message) -> [[String: Any]] {
        message.images.map { ["inline_data": ["mime_type": $0.mediaType, "data": $0.base64]] } + message.content.map { ["text": $0.text] }
    }

    /// An OpenAI-compatible message: its images as `image_url` data URLs before the text, only where the service takes
    /// them (`images`: OpenAI's own API, `Provider.seesImages`); else the text alone.
    static func openAIMessage(_ message: ConverseRequest.Message, images sendsImages: Bool) -> [String: Any] {
        let text = message.content.map(\.text).joined()
        guard sendsImages, !message.images.isEmpty else { return ["role": message.role, "content": text] }
        let images: [[String: Any]] = message.images.map { ["type": "image_url", "image_url": ["url": $0.dataURL]] }
        return ["role": message.role, "content": images + [["type": "text", "text": text]]]
    }
}
