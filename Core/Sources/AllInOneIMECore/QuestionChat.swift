import Foundation

/// An `@question` conversation in the panel: once an answer is in, what is typed is the next question (not a refine),
/// up to `Config.questionRounds` rounds (5 by default), after which the panel offers to go on in Claude or another AI
/// (`ChatHandoff`). Each follow-up is an ordinary multi-turn request: @question's system prompt, the questions and
/// answers so far as user and assistant turns, then the new question (`request`). The composer keeps the rounds in the
/// refine plumbing (`Refinement`): its request is the first question, each turn an answer and the question after it.
public enum QuestionChat {
    /// One round: a question and the answer to it, either as the model wrote it (`rounds(first:turns:latest:)`) or as
    /// shown (`shown`): then without the block of versions it offered to insert, those in `versions` (`Drafts`; none for
    /// a question answered, and in a file from before 0.7.8).
    public struct Round: Codable, Equatable, Sendable {
        public var question: String
        public var answer: String
        public var versions: [String]

        public init(question: String, answer: String, versions: [String] = []) {
            self.question = question
            self.answer = answer
            self.versions = versions
        }

        /// A round whose answer is `text` as the model wrote it, its block of versions read out (`Drafts.parse`);
        /// `complete`: all of it is in (else a block not yet closed is hidden).
        public init(question: String, written text: String, complete: Bool = true) {
            let (answer, versions) = Drafts.parse(text, complete: complete)
            self.init(question: question, answer: answer, versions: versions)
        }

        /// The answer as the model wrote it, its versions in their block (`Drafts.text`).
        public var written: String { Drafts.text(answer, versions: versions) }

        private enum CodingKeys: String, CodingKey { case question, answer, versions }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.init(question: try c.decode(String.self, forKey: .question), answer: try c.decode(String.self, forKey: .answer),
                      versions: try c.decodeIfPresent([String].self, forKey: .versions) ?? [])
        }

        /// Without `versions` when there are none: a round as it always was written.
        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(question, forKey: .question)
            try c.encode(answer, forKey: .answer)
            if !versions.isEmpty { try c.encode(versions, forKey: .versions) }
        }
    }

    /// Rounds in the panel before it suggests going on elsewhere (`Config.questionRounds`), and what that may be set to.
    public static let defaultRounds = 5
    public static let roundRange = 2...10

    /// `configured` kept within `roundRange`.
    public static func rounds(_ configured: Int) -> Int { min(max(configured, roundRange.lowerBound), roundRange.upperBound) }

    /// The longest follow-up question kept, in Characters (a refine instruction has `Refinement.maxInstructionLength`).
    public static let maxFollowUpLength = 2000

    /// The rounds of a conversation kept as a refinement: `first` the first question (as sent), each turn the answer
    /// and the question typed after it, `latest` the answer to the last question (nil: not in yet). Each answer as the
    /// model wrote it, versions and all (what goes back to the model, and to the Claude session); `shown` reads them out.
    public static func rounds(first: String, turns: [Refinement.Turn], latest: String?) -> [Round] {
        let questions = [first] + turns.map(\.instruction)
        let answers = turns.map { $0.answer.versions.first?.text ?? "" } + [latest ?? ""]
        return zip(questions, answers).map { Round(question: $0, answer: $1) }
    }

    /// `rounds` (as `rounds(first:turns:latest:)` gives them) as the panel shows them and the recent questions keep them:
    /// each answer's versions read out of it (`Drafts`). `complete`: the latest answer is all in (the earlier ones are).
    public static func shown(_ rounds: [Round], complete: Bool = true) -> [Round] {
        rounds.enumerated().map { index, round in
            guard round.versions.isEmpty else { return round }
            return Round(question: round.question, written: round.answer, complete: complete || index < rounds.count - 1)
        }
    }

    /// What digits, ↑↓ and a click pick in a conversation (`Composer.chatChoices`; a row each in the panel): oldest first,
    /// each round's versions (`Drafts`), or its answer where it offered none, so that ↑ past the latest round's first
    /// reaches the earlier rounds'. Numbered (`label`): the latest round's versions 1…n where it offered some, the rest
    /// then not; else each round's first by its number (round 1's answer is 1, as before 0.7.8), its other versions not.
    public struct Pick: Equatable, Sendable {
        /// The round it is of, from 0.
        public var round: Int
        /// Its place among the round's versions; nil: the round's answer.
        public var version: Int?
        public var text: String
        /// The digit that picks it ("" none).
        public var label: String
    }

    /// The picks of `rounds` (as `shown` gives them), in order (`Pick`).
    public static func picks(_ rounds: [Round]) -> [Pick] {
        let drafted = !(rounds.last?.versions.isEmpty ?? true)
        return rounds.enumerated().flatMap { index, round -> [Pick] in
            let latest = index == rounds.count - 1
            guard !round.versions.isEmpty else {
                return [Pick(round: index, version: nil, text: round.answer, label: drafted ? "" : String(index + 1))]
            }
            return round.versions.enumerated().map { place, text in
                let label = latest ? String(place + 1) : !drafted && place == 0 ? String(index + 1) : ""
                return Pick(round: index, version: place, text: text, label: label)
            }
        }
    }

    /// `rounds` as the refine plumbing keeps them (`rounds(first:turns:latest:)` the other way round): the first
    /// question, the turns, and the last answer.
    public static func turns(_ rounds: [Round]) -> (first: String, turns: [Refinement.Turn], latest: String) {
        guard let first = rounds.first else { return ("", [], "") }
        let turns = zip(rounds, rounds.dropFirst()).map {
            Refinement.Turn(answer: ConversionResult(versions: [CandidateLine($0.written)]), instruction: $1.question)
        }
        return (first.question, turns, rounds.last?.written ?? "")
    }

    // MARK: - The request

    /// The request for the next answer: @question's own (`Prompt.commandRequest`), with the rounds so far as user and
    /// assistant turns before `question`. With no rounds it is exactly the normal @question request. `guide`: excerpts of
    /// the user guide, for a conversation about AllInOneIME (`UserGuide`).
    public static func request(_ rounds: [Round], question: String, config: Config, guide: String? = nil) -> ConverseRequest {
        var request = Prompt.commandRequest(.question, input: question, config: config, guide: guide)
        let earlier = rounds.flatMap {
            [ConverseRequest.Message(role: "user", text: $0.question), ConverseRequest.Message(role: "assistant", text: $0.written)]
        }
        request.messages.insert(contentsOf: earlier, at: 0)
        return request
    }

    /// `turns` (a refinement of `.command(.question, first)`) as the request for the answer to the last turn's question.
    public static func request(first: String, turns: [Refinement.Turn], config: Config, guide: String? = nil) -> ConverseRequest {
        let all = rounds(first: first, turns: turns, latest: nil)
        return request(Array(all.dropLast()), question: all.last?.question ?? first, config: config, guide: guide)
    }

    /// Bump when the request's shape changes (part of the cache key).
    public static let version = 1

    /// The part of a follow-up's cache key that is the conversation after the first question.
    static func turnsKey(_ turns: [Refinement.Turn]) -> String {
        "chat\(version)|" + turns.map { ($0.answer.versions.first?.text ?? "") + "\u{1F}" + $0.instruction }.joined(separator: "\u{1E}")
    }

    // MARK: - Fitting the on-device model's context

    /// How much of an older answer is kept when it is shortened (`fit`): its start and its end, in Characters.
    static let keptHead = 120
    static let keptTail = 60
    /// What stands for the part of an answer left out.
    static let cut = " … "

    /// `request` made to fit a small context (Apple's on-device model: 4K tokens, 8K on macOS 27) by the same estimate
    /// and with the same room for the answer as `AppleModel.request`: the oldest answers lose their middles first, then
    /// the oldest rounds go, until it fits. The last question is always sent, whole. `shortened`: something was left out.
    public static func fit(_ request: ConverseRequest, contextSize: Int, maxTokens: Int) -> (request: ConverseRequest, shortened: Bool) {
        var out = request
        let room = min(maxTokens, AppleModel.answerRoom, contextSize / 3)
        func size() -> Int {
            AppleModel.estimatedTokens(out.system.map(\.text).joined(separator: "\n\n"))
                + out.messages.reduce(0) { $0 + AppleModel.estimatedTokens($1.content.map(\.text).joined()) }
        }
        func fits() -> Bool { size() + room <= contextSize }
        var shortened = false
        // The answers before the last question, oldest first.
        for index in out.messages.indices.dropLast() where !fits() && out.messages[index].role == "assistant" {
            let text = out.messages[index].content.map(\.text).joined()
            guard text.count > keptHead + keptTail + cut.count else { continue }
            out.messages[index].content = [.init(String(text.prefix(keptHead)) + cut + String(text.suffix(keptTail)))]
            shortened = true
        }
        // Then whole rounds, oldest first (a question and its answer).
        while !fits(), out.messages.count >= 3 {
            out.messages.removeFirst(2)
            shortened = true
        }
        return (out, shortened)
    }
}
