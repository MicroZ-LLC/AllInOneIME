import Foundation

public struct ConversionUpdate: Equatable, Sendable {
    public var result: ConversionResult
    public var rawText: String
    public var isFinal: Bool
    /// Seconds since the conversion started.
    public var elapsed: TimeInterval
    /// Seconds until the first text delta arrived (nil until then, and for cache hits).
    public var firstTokenLatency: TimeInterval?
    public var fromCache: Bool
    /// How many values were hidden from the AI in the request (`Redaction`); 0 when none or hiding is off.
    public var hidden: Int = 0
    /// An `@question` conversation was too long for the model's context: earlier rounds were shortened or left out to
    /// fit (`QuestionChat.fit`; those told a CLI's session with the question, `QuestionChat.fitting(_:question:contextSize:)`).
    public var shortened = false
    /// Said in the panel with the answer: why the dedicated Claude session didn't answer and the provider did
    /// (`ClaudeSessionError.fallbackNote`).
    public var note: String?
    /// Who answered an `@question`: a question session (`QuestionBackend.claudeSession` …) or the AI provider; nil for
    /// any other request.
    public var answeredBy: QuestionBackend?
    /// The session's agent conversation is new with this answer (`SessionReply.newConversation`).
    public var newConversation = false
    /// The tokens the session's turn used, as its CLI reports them (`SessionReply.tokens`).
    public var tokens: Int?
}

/// Turns typed input into streamed `ConversionUpdate`s using the configured provider (`ChatClient`).
/// Config and credentials are re-read for every conversion, so edits apply without a restart.
public final class Converter: Sendable {
    public typealias ConfigLoader = @Sendable () throws -> Config
    public typealias CredentialLoader = ChatClient.CredentialLoader
    /// The user's jargon list for a config (only asked for when the jargon (黑话) style is on).
    public typealias JargonLoader = @Sendable (_ config: Config) -> [JargonEntry]
    /// The text of AllInOneIME's user guide, as the shell ships it (`UserGuide`; nil: none). Only `@question` reads it,
    /// and only for a question about AllInOneIME.
    public typealias UserGuideLoader = @Sendable () -> String?

    // Internal, not private: Translate as You Type's request (TranslateMode.swift) goes through them too.
    let client: ChatClient
    let loadConfig: ConfigLoader
    let loadCredentials: CredentialLoader
    let loadKey: ChatClient.KeyLoader
    let loadJargon: JargonLoader
    private let loadUserGuide: UserGuideLoader
    /// The user guide as a file (the shell's bundled copy; nil: none): what a coding agent an @question conversation goes
    /// on in is pointed to (`ChatHandoff.guideNote`), since it reads files itself.
    public let userGuideFile: URL?
    let cache = Locked(initialState: LRUCache(capacity: 64))
    /// The input method's own sessions (`ClaudeSessionManager`), one per agent (Claude Code, Codex, Antigravity, Kiro
    /// CLI): `@question` goes to the one `questionSession` says.
    public let questionSessions: [SessionAgent: ClaudeSessionManager]
    /// The Claude Code session, if any.
    public var claudeSession: ClaudeSessionManager? { questionSessions[.claude] }
    /// Whether this Mac has an AWS profile of that name with credentials a request can be signed with: Bedrock is set up,
    /// for the fast fallback (`isReady`).
    let hasAWSProfile: @Sendable (String) -> Bool

    /// The session `@question` goes to with `config`: the CLI chosen as the AI (`Config.questionSessionAgent`), tried
    /// whatever it can do now; nil: the provider.
    public func questionSession(_ config: Config) -> ClaudeSessionManager? {
        config.questionSessionAgent.flatMap { questionSessions[$0] }
    }

    /// Where questions went when last looked at (`questionSessionsFollow`): the CLI chosen as the AI, or the provider.
    private let questionChoice = Locked<String?>(initialState: nil)

    /// Notes where `config` sends questions; whether that changed since the last note (false the first time).
    private func note(_ config: Config) -> Bool {
        let choice = config.questionSessionAgent?.rawValue ?? "provider"
        return questionChoice.withLock { last -> Bool in
            defer { last = choice }
            return last != nil && last != choice
        }
    }

    /// The sessions follow `config` (read anew: Settings, its settings document, the file edited by hand): when where
    /// questions go changed since it was last looked at (here, or as a question or its prewarm picked a session), every
    /// session's process but the one questions go to now ends at once, with what it was answering, rather than staying
    /// up for `ClaudeSessionManager.idleTimeout`. The first look only notes it (no session was started before).
    public func questionSessionsFollow(_ config: Config) {
        guard note(config) else { return }
        let current = config.questionSessionAgent
        for (agent, session) in questionSessions where agent != current { session.stop() }
    }

    /// Ends every question session's process and what it started, and a sign-in check running: the input method
    /// quits (an update, logging out). Asked to end, then killed after `grace` seconds
    /// (`ClaudeSessionManager.stop(_:grace:)`); returns once they're gone, or then.
    public func stopQuestionSessions(grace: TimeInterval = CommandRunner.stopGrace) {
        ClaudeSessionManager.stop(Array(questionSessions.values), grace: grace)
    }

    public init(
        client: BedrockClient = BedrockClient(),
        loadConfig: @escaping ConfigLoader = { try Config.load() },
        loadCredentials: @escaping CredentialLoader = { try await AWSCredentialResolver.shared.resolve(profile: $0) },
        loadKey: @escaping ChatClient.KeyLoader = { try APIKeys.load($0, for: $1) },
        loadJargon: @escaping JargonLoader = { JargonLibrary.load(from: $0.jargonURL) },
        loadUserGuide: @escaping UserGuideLoader = { nil },
        userGuideFile: URL? = nil,
        appleModel: any AppleModelBackend = AppleModel.system,
        appleClock: any Clock<Duration> = ContinuousClock(),
        claudeSession: ClaudeSessionManager? = nil,
        questionSessions: [SessionAgent: ClaudeSessionManager] = [:],
        hasAWSProfile: @escaping @Sendable (String) -> Bool = { AWSCredentialResolver.shared.canAuthenticate(profile: $0) }
    ) {
        self.client = ChatClient(bedrock: client, apple: appleModel, appleClock: appleClock)
        var sessions = questionSessions
        if let claudeSession { sessions[.claude] = claudeSession }
        self.questionSessions = sessions
        self.loadConfig = loadConfig
        self.loadCredentials = loadCredentials
        self.loadKey = loadKey
        self.loadJargon = loadJargon
        self.loadUserGuide = loadUserGuide
        self.userGuideFile = userGuideFile
        self.hasAWSProfile = hasAWSProfile
    }

    /// `@improve`, `@translate` or both (`WritingMode`) on `input`, as the presets are now (`Config.presetCommands`): an AI
    /// command's round 1, or with `turns` a later one (`runCommand`); `.improve` does both with "@improve also translates"
    /// (`Config.improveTranslates`). `app`: the bundle id of the app it's typed in, which may have no AI (`AppProfile`).
    public func convert(_ input: String, mode: WritingMode = .both, app: String? = nil, turns: [Refinement.Turn] = [],
                        conversation: QuestionConversation? = nil) -> AsyncThrowingStream<ConversionUpdate, Error> {
        generate(mode == .translate ? .translate : .improve, input: input, app: app, turns: turns, conversation: conversation, mode: mode)
    }

    /// Runs a `.generate` command: the answer streams in as the single version of the result (`app` as for `convert`);
    /// `@reply`'s three replies as three versions (`runReply`, Reply.swift).
    /// `fresh`: asked again even if an answer is kept (a recent question asked again, `Composer.Effect.reask`); the new
    /// one is kept instead. With `turns`, a follow-up on the answer shown (`Refinement`): the whole answer again,
    /// revised as the last instruction asks. `conversation`: the `@question` conversation in the panel it is of, which a
    /// question session keeps in one conversation of its agent (`ClaudeSessionManager.request`); nil: the session's current
    /// one. `plugins`: the installed plugins' names, as the command list was made with them (`aiText`). `yourName`: who
    /// the user is in the window in front whose text `@translate` or `@improve` works on (`told`).
    public func generate(_ command: Command, input: String, app: String? = nil, fresh: Bool = false,
                         turns: [Refinement.Turn] = [], conversation: QuestionConversation? = nil,
                         mode: WritingMode? = nil, escapedLayers: [NSRange] = [],
                         plugins: [String] = [], yourName: String = "") -> AsyncThrowingStream<ConversionUpdate, Error> {
        // An answer of only control tags is none: asked again once, past any kept answer (`AnswerTags`).
        AnswerTags.askingAgainOnce(request: AnswerTags.request(command, input: input, turns: turns)) { again in
            self.attempt(command, input: input, app: app, fresh: fresh, again: again, turns: turns, conversation: conversation,
                         mode: mode, escapedLayers: escapedLayers, plugins: plugins, yourName: yourName)
        }
    }

    /// One asking of `generate`'s command; `again`: once more after an answer of only control tags (`AnswerTags`).
    private func attempt(_ command: Command, input: String, app: String?, fresh: Bool, again: Bool, turns: [Refinement.Turn],
                         conversation: QuestionConversation?, mode: WritingMode?, escapedLayers: [NSRange],
                         plugins: [String], yourName: String) -> AsyncThrowingStream<ConversionUpdate, Error> {
        taskStream { continuation in
            if command == .reply {
                try await self.runReply(input: input, escapedLayers: escapedLayers, app: app, fresh: fresh || again,
                                        turns: turns, continuation: continuation)
            } else {
                let prepared = Self.withScreenshotsAndLayers(turns, conversation)
                try await self.runCommand(command, input: input, app: app, fresh: fresh || again, turns: prepared.turns,
                                          again: again,
                                          conversation: conversation, mode: mode, escapedLayers: escapedLayers,
                                          turnEscapedLayers: prepared.escapedLayers, plugins: plugins, yourName: yourName,
                                          continuation: continuation)
            }
        }
    }

    private func runCommand(_ command: Command, input: String, app: String?, fresh: Bool = false, turns: [Refinement.Turn],
                            again: Bool = false,
                            conversation: QuestionConversation?, mode: WritingMode? = nil, escapedLayers: [NSRange] = [],
                            turnEscapedLayers: [[NSRange]] = [], plugins: [String] = [], yourName: String = "",
                            continuation: AsyncThrowingStream<ConversionUpdate, Error>.Continuation) async throws {
        let started = ContinuousClock.now
        func elapsed() -> TimeInterval { Self.seconds(since: started) }
        // The fast fallback with a CLI chosen as the AI (`FastRoute`): what answers a question the CLI's session can't,
        // and any other command.
        let route = try fastSettings(app: app)
        let config = route.config
        // An AI command (`AICommand`): a preset's text without the other preset written inside it (`aiText`).
        let (aiMode, rawInput) = (aiText(command, input, mode: mode, config: config, plugins: plugins), input)
        let (parsedMode, input) = aiMode
        let inputLayers = input == rawInput ? escapedLayers : []
        // A conversation (`QuestionChat`, an AI command's too): its turns are the answers and the questions after them,
        // sent as plain user and assistant turns, not as a refine.
        let ai = command.isAICommand, chat = (command == .question || ai) && !turns.isEmpty
        // The CLI chosen as the AI (`Config.questionSessionAgent`) answers a question, and an AI command's later rounds
        // (its round 1 goes the fast way), unless it can't (below); another one chosen since the last look, the old one's
        // process ends (`questionSessionsFollow`). No sign-in is looked at here.
        let session = command == .question || chat ? followedQuestionSession(config) : nil
        // Given up (Esc) before it is asked: nothing goes to the agent (or the fast fallback).
        try Task.checkCancellation()
        // The panel's conversation in one conversation of the agent, a new one for each, with the web tools it may have:
        // the request's own from now on (`ClaudeSessionManager.Request`), whatever another field asks before it is sent;
        // in the queue now, so that what goes by its conversation (below) is of the one it goes into.
        let sessionRequest = session?.request(conversation)
        // The rounds of the conversation the session didn't see (the fast fallback answered them, they are from the saved
        // history, or the agent's conversation is new), told it with the question.
        let earlier = Array(QuestionChat.rounds(first: input, turns: turns, latest: nil).dropLast())
        let missing = sessionRequest.flatMap { session?.missing(earlier, for: $0) } ?? []
        // Hidden from the model (`Redaction`): what the text holds, then what a custom command's own prompt does, then
        // a refine's turns (as for `convert`). For the session, numbered on from its earlier questions (one long
        // conversation: a placeholder never stands for two values), and the rounds it didn't see too.
        func hide(_ redaction: inout Redaction?) -> (sent: String, last: String, missing: [QuestionChat.Round]) {
            Self.hideCommandInputs(input, inputLayers: inputLayers, ownPrompts: Self.ownPrompts(command, mode: parsedMode, config: config) + [Prompt.yourName(yourName)].compactMap { $0 },
                                   turns: turns, turnEscapedLayers: turnEscapedLayers, missing: missing, chat: chat, redaction: &redaction)
        }
        var redaction: Redaction?
        let texts: (sent: String, last: String, missing: [QuestionChat.Round])
        if let session, let sessionRequest {
            (redaction, texts) = session.redacting(config.redaction, for: sessionRequest, hide)
        } else {
            (redaction, texts) = redacting(route, hide)
        }
        let (sent, lastMessage) = (texts.sent, texts.last)
        let (hidden, images) = Self.hiddenAndImages(redaction, command == .question || ai ? conversation : nil)
        let spec = ai ? aiSpec(command, input, mode: parsedMode, config: config, redaction: redaction, plugins: plugins) : nil
        // A custom command's instruction is part of the key: editing it asks again; an AI command's whole spec.
        let key = "@\(command.name)|\(spec?.key ?? command.custom?.prompt ?? "")|\(route.model)|\(Prompt.commandVersion).\(AICommand.version)|\(input)"
            + Self.turnsKey(turns, chat: chat) + Self.imagesKey(images) + Self.layersKey([inputLayers] + turnEscapedLayers) + (Prompt.yourName(yourName) ?? "")
        // A question about AllInOneIME: the parts of its user guide that answer it best go with it (`UserGuide`); the
        // request for any other question is as it always was.
        let questions = chat ? QuestionChat.rounds(first: input, turns: turns, latest: nil).map(\.question) : [input]
        let guide = command == .question ? guideExcerpts(questions) : nil
        // The dedicated session: only the question asked now goes in (its conversation has the rounds before), redacted
        // as it would be for the provider, the guide's excerpts after it as they would go to the provider; not cached (the
        // conversation's earlier rounds are part of the answer). Should it not answer at all (not installed, signed out, its
        // limit, open in Terminal), the fast fallback does, and the panel says why; with none, the question fails so.
        var note: String?
        if let session, let sessionRequest {
            // The question typed last (`lastMessage` is the first one when nothing is hidden), after the rounds the session
            // didn't see that fit beside it in what its agent's model holds (the first and the latest, as for a provider).
            let typed = turns.last.map { redaction == nil ? $0.instruction : lastMessage } ?? sent
            let told = QuestionChat.fitting(texts.missing, question: typed, contextSize: QuestionChat.contextSize(session.backend.agent))
            let question = ClaudeSession.message(typed, after: told.rounds)
            let noted = hidden > 0 ? question + "\n\n(" + Redaction.note + ")" : question
            // Asked again after only tags: its conversation holds them, so it is told why (`AnswerTags.noted`).
            let message = AnswerTags.noted(Self.sessionMessage(spec, question: noted, redaction: redaction) ?? ClaudeSession.message(noted, guide: guide), again: again)
            do {
                try await runInSession(session, sessionRequest, message: message, images: images[turns.count].map { [$0] } ?? [],
                                       redaction: redaction, hidden: hidden, shortened: told.shortened, started: started, ai: ai,
                                       told: missing, question: turns.last?.instruction ?? input, tagsRequest: AnswerTags.request(command, input: rawInput, turns: turns), continuation: continuation)
                return
            } catch let error as ClaudeSessionError {
                guard !route.slow else { throw ClaudeSessionError.failed(error.description(for: session.backend.agent)) }
                note = error.fallbackNote(for: session.backend.agent)
            }
        }
        let request = Self.told(yourName, Self.commandRequest(command, spec: spec, input: input, turns: turns, chat: chat, guide: guide, config: config))
        var protected = Self.attaching(images, to: redaction?.protect(request, sent: lastMessage) ?? request, config: config)
        // A conversation too long for the model's context is fitted into it (`fitted`), said for an answer from the cache too.
        var shortened = false
        if chat { (protected, shortened) = fitted(protected, config) }
        // An @question's answer says it's the provider's.
        let answeredBy: QuestionBackend? = command == .question ? .provider : nil
        if !fresh, let hit = cache.withLock({ $0.get(key) }) {
            continuation.yield(ConversionUpdate(
                result: hit, rawText: "", isFinal: true, elapsed: elapsed(), firstTokenLatency: nil, fromCache: true, hidden: hidden,
                shortened: shortened, note: note, answeredBy: answeredBy))
            return
        }
        let stream = self.stream(protected, route, drafts: ai)
        let drafts = command == .question || ai
        let (text, firstToken, stopReason) = try await Self.readStream(stream, since: started) { text, firstToken in
            continuation.yield(ConversionUpdate(
                result: Self.commandResult(text, drafts: drafts, unfenced: ai, complete: false, redaction: redaction), rawText: text,
                isFinal: false, elapsed: elapsed(), firstTokenLatency: firstToken, fromCache: false, hidden: hidden,
                shortened: shortened, note: note, answeredBy: answeredBy))
        }
        try Task.checkCancellation()
        // Cut off at the token limit, the text still reads as an answer: keep it (an AI command's without the version it
        // was writing then: `whole`), but don't cache it.
        let final = Self.whole(text, ai: ai, stopReason: stopReason)
            .map { Self.commandResult($0, drafts: drafts, unfenced: ai, complete: true, redaction: redaction) } ?? .empty
        // Only control tags: no answer to keep (`AnswerTags`).
        if !final.isEmpty, stopReason != "max_tokens", !AnswerTags.isTagsOnly(text, request: AnswerTags.request(command, input: rawInput, turns: turns)) { cache.withLock { $0.set(key, final) } }
        continuation.yield(ConversionUpdate(
            result: final, rawText: text, isFinal: true, elapsed: elapsed(), firstTokenLatency: firstToken, fromCache: false,
            hidden: hidden, shortened: shortened, note: note, answeredBy: answeredBy))
    }

    /// `@question` answered by the dedicated Claude session, as its `request` (`ClaudeSessionManager.Request.answer`):
    /// `message` is the question as sent (redacted); the answer streams in as the provider's does, its placeholders put
    /// back, with which session it is, whether its conversation is new and the tokens it used (the panel's footer).
    /// Throws what the session failed with: a `ClaudeSessionError` (the provider answers) only before any of the answer
    /// came; after some of it, a `DescribedError` saying it (no other answer then).
    /// Answered, the answer and `told` (the earlier rounds' answers sent with the question, or left out of it as too many:
    /// `shortened`, said in the footer) are in the session (`ClaudeSessionManager.remember`). An AI command's (`ai`) all in
    /// as a provider's is (`whole`), cut off where it went past `maxOutputBytes`.
    private func runInSession(_ session: ClaudeSessionManager, _ request: ClaudeSessionManager.Request, message: String,
                              images: [PromptImage], redaction: Redaction?, hidden: Int, shortened: Bool,
                              started: ContinuousClock.Instant, ai: Bool, told: [QuestionChat.Round], question: String,
                              tagsRequest: [String], continuation: AsyncThrowingStream<ConversionUpdate, Error>.Continuation) async throws {
        func elapsed() -> TimeInterval { Self.seconds(since: started) }
        var text = ""
        var firstToken: TimeInterval?
        var latest = SessionReply(text: ""), cut = false
        let answeredBy = QuestionBackend(session.backend.agent)
        try Task.checkCancellation()  // given up: not sent
        do {
            for try await reply in request.answer(message, images: images) {
                (text, latest) = (reply.text, reply)
                if firstToken == nil, !text.isEmpty { firstToken = elapsed() }
                if text.utf8.count > Self.maxOutputBytes { cut = true; break }
                continuation.yield(ConversionUpdate(
                    result: Self.commandResult(text, drafts: true, unfenced: ai, complete: false, redaction: redaction), rawText: text,
                    isFinal: false, elapsed: elapsed(), firstTokenLatency: firstToken, fromCache: false, hidden: hidden,
                    shortened: shortened, answeredBy: answeredBy,
                    newConversation: reply.newConversation, tokens: reply.tokens))
            }
        } catch let error as ClaudeSessionError where !text.isEmpty {
            throw DescribedError(message: error.description(for: session.backend.agent))
        }
        try Task.checkCancellation()
        let final = Self.whole(text, ai: ai, stopReason: cut ? "max_tokens" : nil)
            .map { Self.commandResult($0, drafts: true, unfenced: ai, complete: true, redaction: redaction) } ?? .empty
        // An answer of only control tags is no round of the conversation (`AnswerTags`: asked again); the earlier rounds
        // told with it were sent all the same.
        let current = QuestionChat.Round(question: question, answer: final.versions.first?.text ?? "")
        session.remember(rounds: told + (AnswerTags.isTagsOnly(text, request: tagsRequest) ? [] : [current]), for: request)
        continuation.yield(ConversionUpdate(
            result: final, rawText: text, isFinal: true, elapsed: elapsed(), firstTokenLatency: firstToken, fromCache: false,
            hidden: hidden, shortened: shortened, answeredBy: answeredBy, newConversation: latest.newConversation, tokens: latest.tokens))
    }

    /// An @question conversation's `request` fitted into the context of the model `config` picks, the first round and the
    /// latest kept: the on-device model's is small, its older answers shortened first; a provider's is its model family's
    /// (`QuestionChat.contextSize`), `QuestionChat.defaultContextSize` for another. `shortened`: something was left out.
    private func fitted(_ request: ConverseRequest, _ config: Config) -> (request: ConverseRequest, shortened: Bool) {
        let model = config.settings(for: config.provider)
        return QuestionChat.fit(request, provider: config.provider, model: model.model ?? config.modelId, baseURL: model.baseURL,
                                appleContextSize: client.apple.contextSize, maxTokens: request.inferenceConfig.maxTokens ?? config.maxTokens)
    }

    /// The excerpts of the user guide for an @question conversation's `questions` (`UserGuide.excerpts`): nil when none
    /// is about AllInOneIME, or there is no guide (it's read only for one that is).
    private func guideExcerpts(_ questions: [String]) -> String? {
        let asked = questions.map(UserGuide.question(in:)).joined(separator: "\n")
        guard UserGuide.isAbout(asked), let text = loadUserGuide() else { return nil }
        return UserGuide(text: text).excerpts(for: asked)
    }

    /// A refine's turns hidden (`Redaction.hide`) after the request's own texts, in the order sent: each answer's lines,
    /// then its instruction. A value already hidden keeps its placeholder; a new one (in an instruction) gets the next.
    /// The last message as it is sent (the last instruction, hidden, in `wrap`: a refine's tags, or as it is for an
    /// @question conversation's next question), or nil when there are no turns or hiding is off.
    static func hideTurns(_ turns: [Refinement.Turn], turnEscapedLayers: [[NSRange]] = [], with redaction: inout Redaction?,
                          wrap: (String) -> String = Prompt.refineMessage) -> String? {
        guard !turns.isEmpty, var active = redaction else { return nil }
        let texts: [PromptText] = turns.enumerated().flatMap { index, turn in
            let layers = index < turnEscapedLayers.count ? turnEscapedLayers[index] : []
            return Prompt.answerLines(turn.answer).map { PromptText($0) } + [PromptText(turn.instruction, escapedLayers: layers)]
        }
        let sent = active.hide(texts)
        redaction = active
        return sent.last.map(wrap)
    }

    /// The part of a command's cache key its turns are: a conversation's (`QuestionChat`) or a refine's (`Prompt`).
    static func turnsKey(_ turns: [Refinement.Turn], chat: Bool) -> String {
        turns.isEmpty ? "" : "|" + (chat ? QuestionChat.turnsKey(turns) : Prompt.turnsKey(turns))
    }

    /// The seconds from `start` until now (a conversion's `elapsed`, `firstTokenLatency`).
    static func seconds(since start: ContinuousClock.Instant) -> TimeInterval {
        let d = ContinuousClock.now - start
        return Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
    }

    /// A provider's answer read from `stream`: its text (each delta added, a replacement in its place), when its first
    /// text came (seconds since `started`) and why it stopped. `progress` is told the text and that time after each change
    /// of the text; past `maxOutputBytes` the reading stops there, as if cut off at the token limit ("max_tokens").
    static func readStream(_ stream: AsyncThrowingStream<BedrockStreamEvent, Error>, since started: ContinuousClock.Instant,
                           _ progress: (_ text: String, _ firstToken: TimeInterval?) -> Void = { _, _ in }) async throws
        -> (text: String, firstToken: TimeInterval?, stopReason: String?) {
        var text = ""
        var firstToken: TimeInterval?
        var stopReason: String?
        for try await event in stream {
            if case let .messageStop(reason) = event { stopReason = reason }
            guard event.apply(to: &text) else { continue }
            if firstToken == nil { firstToken = seconds(since: started) }
            if text.utf8.count > maxOutputBytes { stopReason = "max_tokens"; break }
            progress(text, firstToken)
        }
        return (text, firstToken, stopReason)
    }

    /// A command's answer `text` as the result's one version (`lines`), its hidden values put back (`redaction`).
    static func commandResult(_ text: String, drafts: Bool, unfenced: Bool, complete: Bool, redaction: Redaction?) -> ConversionResult {
        let lines = Self.lines(text, drafts: drafts, unfenced: unfenced, complete: complete)
        return ConversionResult(versions: [CandidateLine(redaction?.restore(lines, complete: complete) ?? lines, isComplete: complete)])
    }

    /// `config` as it applies in `app` (`Config.applying`); nothing is sent from an app with no AI.
    static func settings(_ config: Config, app: String?) throws -> Config {
        guard config.allowsAI(in: app) else { throw AppProfile.Refusal.noAI }
        return config.applying(app: app)
    }

    /// Model text as one line that is safe to insert anywhere, including a terminal: controls and
    /// line breaks become spaces (see `CandidateParser.stripControls`), runs of spaces collapse.
    static func oneLine(_ text: String) -> String {
        CandidateParser.stripControls(text).split(whereSeparator: { $0 == " " }).joined(separator: " ")
    }
}

/// A stream of what `produce` yields, run in a task of its own: it finishes when `produce` returns, with the error
/// `produce` throws, and stopping the stream (its consumer cancelled, or done with it) cancels the task.
func taskStream<Element: Sendable>(
    _ produce: @escaping @Sendable (AsyncThrowingStream<Element, Error>.Continuation) async throws -> Void
) -> AsyncThrowingStream<Element, Error> {
    AsyncThrowingStream { continuation in
        let task = Task {
            do {
                try await produce(continuation)
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in task.cancel() }
    }
}
