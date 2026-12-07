import Foundation

/// The OpenAI-compatible backends that can't stream (#248). A streamed request that fails before any answer text, for an
/// error the service sent in it or for having none, goes again once without streaming (`adapting`). The backend (its base
/// URL's host and path, and the model) is remembered only for #248's own pattern (`UnansweredStream`): Chat Completions
/// chunks with no text in any, or an error after the stream started outside the `data:` lines (HTTP 200, then a problem
/// object). An error event (`data: {"error": …}`) is more likely a passing one: its answer asked again is the answer, and
/// the next request streams. When the answer asked again has text, the backend is remembered for the process, in memory
/// only (not in config.json, not among the caches: the app streams to it again after a restart), and its requests go
/// without streaming from the start. An HTTP error status (401, 429, 5xx) is the service's answer as before, and an
/// answer that had begun isn't asked again (its text would be doubled). Only the OpenAI-compatible API: the others stream
/// as before.
public final class StreamingSupport: Sendable {
    /// The app's own (`BedrockClient()`'s): every converter's in the process, Test Connection's too.
    public static let shared = StreamingSupport()

    /// Where requests go: the base URL's host (with its port, if any) and path, and the model.
    struct Backend: Hashable, Sendable {
        var host: String
        var path: String
        var model: String

        init?(_ settings: ProviderSettings) {
            let base = (settings.baseURL ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
            guard let url = URL(string: base), let host = url.host?.lowercased() else { return nil }
            self.host = host + (url.port.map { ":\($0)" } ?? "")
            path = url.path
            model = settings.model ?? ""
        }
    }

    private static let log = CoreLog(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "ime")
    /// The backends asked without streaming.
    private let unstreamed = Locked<Set<Backend>>(initialState: [])

    /// Nothing remembered (a client on a session of its own: a test's, a self-test's).
    public init() {}

    /// Whether requests to `settings`' backend go without streaming.
    func skips(_ settings: ProviderSettings) -> Bool {
        guard let backend = Backend(settings) else { return false }
        return unstreamed.withLock { $0.contains(backend) }
    }

    private func remember(_ backend: Backend) {
        guard unstreamed.withLock({ $0.insert(backend).inserted }) else { return }
        // Once per backend, its host and model: never the key or any text.
        Self.log.notice("OpenAI-compatible API at \(backend.host), model \(backend.model): no answer to a streamed request; "
            + "asked without streaming until the app restarts")
    }

    /// The answer to a request to `settings`' backend: `send(true)` streams it (`SSEStream`'s `throwingUnanswered`),
    /// `send(false)` doesn't. A backend remembered is asked without streaming at once. Else the stream's text passes as
    /// it comes, and what comes before any (the usage, a stop with nothing) waits for it: an answer asked again doesn't
    /// follow a stop. A stream that fails before any text, for what it sent or for having none (`fallsBack`), is asked
    /// again once without streaming (`again`), the backend remembered only for #248's pattern (`UnansweredStream`, never
    /// shown: its problem is); one that ends without text and without saying so comes as it was.
    func adapting(_ settings: ProviderSettings,
                  _ send: @escaping @Sendable (_ streamed: Bool) -> AsyncThrowingStream<BedrockStreamEvent, Error>)
        -> AsyncThrowingStream<BedrockStreamEvent, Error> {
        guard let backend = Backend(settings) else { return send(true) }
        if unstreamed.withLock({ $0.contains(backend) }) { return send(false) }
        return AsyncThrowingStream { continuation in
            let task = Task {
                var answered = false, held: [BedrockStreamEvent] = []
                do {
                    for try await event in send(true) {
                        if !answered, event.hasText {
                            answered = true
                            for earlier in held { continuation.yield(earlier) }
                        }
                        if answered { continuation.yield(event) } else { held.append(event) }
                    }
                    if !answered { for event in held { continuation.yield(event) } }
                    continuation.finish()
                } catch {
                    let unanswered = error as? UnansweredStream
                    let problem: Error? = unanswered == nil ? error : unanswered?.problem
                    guard !answered, !Task.isCancelled, Self.fallsBack(error) else {
                        continuation.finish(throwing: problem ?? error)
                        return
                    }
                    await self.again(send(false), after: problem, remembering: unanswered == nil ? nil : backend, to: continuation)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// The answer asked again without streaming: its events when it has text, and `backend` (#248's pattern's) remembered.
    /// With none, the streamed attempt's error (`problem`) if it had one, else what it answered (a stop with nothing).
    /// Failed: the streamed attempt's error, which says what the service had (its problem object's detail), else its own;
    /// but its own when it refused the temperature (`TemperatureSupport.adapting`, around this, asks again without it).
    private func again(_ answer: AsyncThrowingStream<BedrockStreamEvent, Error>, after problem: Error?, remembering backend: Backend?,
                       to continuation: AsyncThrowingStream<BedrockStreamEvent, Error>.Continuation) async {
        do {
            var events: [BedrockStreamEvent] = []
            for try await event in answer { events.append(event) }
            let answered = events.contains { $0.hasText }
            if !answered, let problem {
                continuation.finish(throwing: problem)
                return
            }
            if answered, let backend { remember(backend) }
            for event in events { continuation.yield(event) }
            continuation.finish()
        } catch {
            continuation.finish(throwing: TemperatureSupport.refuses(error) ? error : problem ?? error)
        }
    }

    /// Whether a stream that failed before any text is asked again without streaming: for an error the service sent in it
    /// (an error event, a problem object: `ProviderError.stream`), or for chunks with no text (`UnansweredStream` with no
    /// problem); not for its HTTP status (the service's answer to the request, as before), nor for a temperature refused
    /// (asked again without it first).
    static func fallsBack(_ error: Error) -> Bool {
        if let unanswered = error as? UnansweredStream { return unanswered.problem.map(fallsBack) ?? true }
        guard case .stream? = error as? ProviderError else { return false }
        return !TemperatureSupport.refuses(error)
    }
}

/// #248's pattern in an OpenAI-compatible stream (`SSEStream.events`' `throwingUnanswered`): Chat Completions chunks with
/// no text in any, or the error an object outside the `data:` lines said (`problem`). `StreamingSupport` asks it again
/// without streaming, remembers the backend when that answers, and never shows it: only its problem.
struct UnansweredStream: Error {
    var problem: ProviderError?
}

extension BedrockStreamEvent {
    /// Whether it brings answer text.
    var hasText: Bool {
        switch self {
        case let .textDelta(text), let .textReplaced(text): return !text.isEmpty
        case .messageStop, .metadata: return false
        }
    }
}
