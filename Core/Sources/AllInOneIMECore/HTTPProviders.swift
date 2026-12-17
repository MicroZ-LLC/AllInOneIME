import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Requests to the API-key providers, and their streamed answers (server-sent events) as
/// `BedrockStreamEvent`s. Each API has its own shape:
/// - Claude API: `POST /v1/messages`, `x-api-key`, events `content_block_delta` / `message_delta`.
/// - Gemini API: `POST /v1beta/models/{model}:streamGenerateContent?alt=sse`, `x-goog-api-key`.
/// - OpenAI-compatible: `POST {base}/chat/completions`, `Authorization: Bearer`, ending with `[DONE]`.
public enum HTTPProviders {
    /// Room for thinking on top of the answer when an effort level is sent: the Claude and Gemini
    /// models count their thinking toward the output limit. Only generated tokens are billed.
    static let thinkingHeadroom = 4096

    /// Claude models that take the server-side refusal fallback (`fallbacks: "default"`): when a
    /// safety classifier declines, the API re-runs the request on a model that can answer.
    static let fallbackModels: Set<String> = ["claude-fable-5-1", "claude-opus-5-5", "claude-opus-5", "claude-sonnet-5-5"]
    static let fallbackBeta = "server-side-fallback-2026-07-01"

    /// The host requests go to (lowercased), for the key tied to it (`APIKeys.load(_:for:)`).
    public static func host(of settings: ProviderSettings) -> String? {
        let base = (settings.baseURL ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        return URL(string: base)?.host?.lowercased()
    }

    /// This computer itself (localhost, 127.x.x.x, ::1): a model served on it (Ollama, LM Studio), where a key set in the
    /// login shell may go too (`APIKeys.shellKeyGoes`); unlike `isLocal`, no other machine on the network.
    static func isLoopback(_ host: String) -> Bool {
        let host = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if host == "localhost" || host == "::1" { return true }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts[0] == "127" && parts.allSatisfy { UInt8($0) != nil }
    }

    /// This Mac or the local network: plain http is fine there (a model served by Ollama, LM Studio).
    static func isLocal(_ host: String) -> Bool {
        let host = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if host == "localhost" || host.hasSuffix(".local") || host == "::1" { return true }
        if host.hasPrefix("fc") || host.hasPrefix("fd") || host.hasPrefix("fe80:") { return host.contains(":") }
        let octets = host.split(separator: ".").compactMap { Int($0) }
        guard octets.count == 4, host.split(separator: ".").count == 4 else { return false }
        switch (octets[0], octets[1]) {
        case (127, _), (10, _), (192, 168), (169, 254): return true
        case (172, 16...31): return true
        default: return false
        }
    }

    public static func makeRequest(_ body: ConverseRequest, provider: Provider, settings: ProviderSettings,
                                   key: String, maxTokens: Int, timeout: TimeInterval) throws -> URLRequest {
        // The hosted service picks its own model.
        let model = settings.model ?? ""
        if model.isEmpty, provider != .hosted { throw ProviderError.missingModel(provider) }
        let base = (settings.baseURL ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        let system = body.system.map(\.text).joined(separator: "\n\n")
        let effort = settings.effortToSend
        // Thinking asked away (autocomplete's request, `ConverseRequest.additionalModelRequestFields`): no room for it.
        let thinking = provider == .anthropic ? body.additionalModelRequestFields?.thinking : nil
        var headers = ["Content-Type": "application/json", "Accept": "text/event-stream"]
        let path: String
        var json: [String: Any]
        switch provider {
        case .anthropic:
            path = "/v1/messages"
            headers["x-api-key"] = key
            headers["anthropic-version"] = "2023-06-01"
            json = [
                "model": model,
                "max_tokens": maxTokens + (effort == nil || thinking != nil ? 0 : thinkingHeadroom),
                "stream": true,
                "system": system,
                "messages": body.messages.map(anthropicMessage),
            ]
            if let effort { json["output_config"] = ["effort": effort] }
            if let thinking { json["thinking"] = ["type": thinking.type] }
            if fallbackModels.contains(model) {
                headers["anthropic-beta"] = fallbackBeta
                json["fallbacks"] = "default"
            }
        case .gemini:
            guard let encoded = model.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
                throw ProviderError.missingModel(provider)
            }
            path = "/v1beta/models/\(encoded):streamGenerateContent?alt=sse"
            headers["x-goog-api-key"] = key
            var generation: [String: Any] = ["maxOutputTokens": maxTokens + (effort == nil ? 0 : thinkingHeadroom)]
            if let effort { generation["thinkingConfig"] = ["thinkingLevel": effort] }
            if let t = settings.temperature { generation["temperature"] = t }
            json = [
                "systemInstruction": ["parts": [["text": system]]],
                "contents": body.messages.map {
                    ["role": $0.role == "assistant" ? "model" : "user", "parts": geminiParts($0)]
                },
                "generationConfig": generation,
            ]
        case .openai:
            path = "/chat/completions"
            headers["Authorization"] = "Bearer \(key)"
            json = [
                "model": model,
                "stream": true,
                "messages": [["role": "system", "content": system]]
                    + body.messages.map { openAIMessage($0, images: provider.seesImages(model: model, baseURL: settings.baseURL)) },
            ]
            // OpenAI's own API wants max_completion_tokens (its reasoning models reject max_tokens);
            // the compatible services (DeepSeek, Qwen, Ollama, …) take max_tokens.
            json[base.lowercased().contains("api.openai.com") ? "max_completion_tokens" : "max_tokens"] = maxTokens
            if let effort { json["reasoning_effort"] = effort }
        case .hosted:
            // The request as built (the service checks it, caps it and picks the model), with the session token.
            path = "/chat"
            headers["Authorization"] = "Bearer \(key)"
            json = [
                "system": body.system.map { ["text": $0.text] },
                "messages": body.messages.map { ["role": $0.role, "content": $0.content.map { ["text": $0.text] }] },
                "inferenceConfig": ["maxTokens": maxTokens],
            ]
            if let t = body.inferenceConfig.temperature { json["inferenceConfig"] = ["maxTokens": maxTokens, "temperature": t] }
        case .bedrock, .apple:
            throw ProviderError.invalidResponse(provider, "not an HTTP provider")
        }
        if provider != .gemini, provider != .hosted, let t = settings.temperature { json["temperature"] = t }
        guard let url = URL(string: base + path), let scheme = url.scheme?.lowercased(), ["https", "http"].contains(scheme),
              let host = url.host else {
            throw ProviderError.invalidBaseURL(settings.baseURL ?? "")
        }
        guard scheme == "https" || isLocal(host) else { throw ProviderError.insecureBaseURL(settings.baseURL ?? "") }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys, .withoutEscapingSlashes])
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        return request
    }

    /// The events in one `data:` payload. Throws for an error event and a refusal.
    static func events(fromData payload: String, provider: Provider) throws -> [BedrockStreamEvent] {
        let object = try streamObject(fromData: payload, provider: provider)
        switch provider {
        case .anthropic:
            switch object["type"] as? String {
            case "content_block_delta":
                let delta = object["delta"] as? [String: Any]
                guard delta?["type"] as? String == "text_delta", let text = delta?["text"] as? String else { return [] }
                return [.textDelta(text)]
            case "message_start":
                // The tokens read (autocomplete counts a cloud provider's, `Autocomplete.Metrics`).
                let usage = (object["message"] as? [String: Any])?["usage"] as? [String: Any]
                return (usage?["input_tokens"] as? Int).map { [.metadata(latencyMs: nil, inputTokens: $0, outputTokens: nil)] } ?? []
            case "message_delta":
                let written = ((object["usage"] as? [String: Any])?["output_tokens"] as? Int)
                    .map { BedrockStreamEvent.metadata(latencyMs: nil, inputTokens: nil, outputTokens: $0) }
                guard let reason = (object["delta"] as? [String: Any])?["stop_reason"] as? String else { return written.map { [$0] } ?? [] }
                if reason == "refusal" { throw ProviderError.refused(provider) }
                return (written.map { [$0] } ?? []) + [.messageStop(reason: reason)]
            default:
                return []  // content_block_start/stop (thinking blocks too), ping, message_stop
            }
        case .gemini:
            if (object["promptFeedback"] as? [String: Any])?["blockReason"] != nil { throw ProviderError.refused(provider) }
            guard let candidate = (object["candidates"] as? [[String: Any]])?.first else { return [] }
            let parts = (candidate["content"] as? [String: Any])?["parts"] as? [[String: Any]] ?? []
            var events = parts.compactMap { part -> BedrockStreamEvent? in
                guard part["thought"] as? Bool != true, let text = part["text"] as? String else { return nil }
                return .textDelta(text)
            }
            if let usage = object["usageMetadata"] as? [String: Any] {
                events.append(.metadata(latencyMs: nil, inputTokens: usage["promptTokenCount"] as? Int,
                                        outputTokens: usage["candidatesTokenCount"] as? Int))
            }
            if let reason = candidate["finishReason"] as? String {
                if ["SAFETY", "PROHIBITED_CONTENT", "BLOCKLIST", "SPII"].contains(reason) { throw ProviderError.refused(provider) }
                // Only STOP is a whole answer: MAX_TOKENS, RECITATION, LANGUAGE, OTHER, … stopped it partway (cut off).
                events.append(.messageStop(reason: reason == "STOP" ? "stop" : "max_tokens"))
            }
            return events
        case .openai:
            // A service that tells its usage (in a chunk of its own, with no choice).
            let usage = (object["usage"] as? [String: Any]).map {
                BedrockStreamEvent.metadata(latencyMs: nil, inputTokens: $0["prompt_tokens"] as? Int, outputTokens: $0["completion_tokens"] as? Int)
            }
            guard let choice = (object["choices"] as? [[String: Any]])?.first else { return usage.map { [$0] } ?? [] }
            var events: [BedrockStreamEvent] = []
            // Only the answer: reasoning models may stream `reasoning_content` alongside it.
            if let text = (choice["delta"] as? [String: Any])?["content"] as? String, !text.isEmpty {
                events.append(.textDelta(text))
            }
            if let reason = choice["finish_reason"] as? String {
                if reason == "content_filter" { throw ProviderError.refused(provider) }
                events.append(.messageStop(reason: reason == "length" ? "max_tokens" : reason))
            }
            return events
        case .hosted:
            // The service's own events: {"text": …}, then {"stop": …} (errors are handled above).
            if let text = object["text"] as? String { return [.textDelta(text)] }
            if let stop = object["stop"] as? String { return [.messageStop(reason: stop)] }
            return []
        case .bedrock, .apple:
            return []
        }
    }

    /// An error body: `{"error": {"type"|"status"|"code": …, "message": …}}` in all three APIs.
    static func httpError(provider: Provider, status: Int, body: [UInt8]) -> ProviderError {
        if provider == .hosted, status == 401 { return .signedOut }
        if provider == .hosted, status == 402 { return .quotaExhausted }
        let object = try? JSONSerialization.jsonObject(with: Data(body)) as? [String: Any]
        let error = object?["error"] as? [String: Any]
        if provider == .hosted, status == 502, let type = error.flatMap(errorType), hostedRefusals.contains(type) {
            return .refused(.hosted)
        }
        let message = error?["message"] as? String ?? object?["message"] as? String
            ?? String(decoding: body.prefix(500), as: UTF8.self)
        return .http(provider: provider, status: status, type: error.flatMap(errorType).map { BedrockClient.capped($0, 100) },
                     message: BedrockClient.capped(message))
    }

    /// The types the hosted service names its model's content filter by when it refuses a request (502, or an error
    /// event once streaming): the AI declined it, which no sign-in changes (`ProviderError.refused`).
    static let hostedRefusals: Set<String> = ["OpenAIcontent_filter", "OpenAIBlocked", "GeminiBlocked"]

    static func errorType(_ error: [String: Any]) -> String? {
        error["type"] as? String ?? error["status"] as? String ?? (error["code"]).map { "\($0)" }
    }
}

/// Reads a server-sent event stream: the `data:` lines, each turned into events by `HTTPProviders`. It ends with the
/// connection, at `[DONE]`, at the Claude API's `message_stop`, or `afterStop` after the answer's stop.
enum SSEStream {
    /// How long a stream is read on after its answer's stop (a `.messageStop`: Claude's stop reason, Gemini's and the
    /// OpenAI-compatible finish reason, the hosted service's stop) for what comes after it (the usage, `[DONE]`): a server,
    /// or a proxy on the way, may keep the connection open after its last event, and the answer is over by then.
    static let afterStop: TimeInterval = 1

    /// `warmth` told of an answer (`ConnectionWarmth.answered`). `throwingUnanswered`: an OpenAI-compatible stream in
    /// #248's pattern ends with `UnansweredStream` (asked again without streaming, `StreamingSupport`): one of Chat
    /// Completions chunks with no text in any, not with nothing; one with an error in an object outside the `data:` lines,
    /// with that error in it.
    static func events(_ request: URLRequest, provider: Provider, session: URLSession, warmth: ConnectionWarmth? = nil,
                       throwingUnanswered: Bool = false) -> AsyncThrowingStream<BedrockStreamEvent, Error> {
        // Never in an error, even where a service echoes it.
        let secret = HTTPProviders.secret(of: request)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    // Every redirect is refused: the key (in a header) and the text reach the base URL's host and no
                    // other. The redirect comes back as the answer, an HTTP error.
                    let (bytes, response) = try await HTTPStream.bytes(for: request, session: session, redirect: { _ in nil })
                    guard let http = response as? HTTPURLResponse else {
                        throw ProviderError.invalidResponse(provider, "not an HTTP response")
                    }
                    guard http.statusCode == 200 else {
                        var body = [UInt8]()
                        for try await byte in bytes {
                            body.append(byte)
                            if body.count >= 64 * 1024 { break }
                        }
                        throw HTTPProviders.httpError(provider: provider, status: http.statusCode,
                                                      body: HTTPProviders.hiding(secret, in: body))
                    }
                    warmth?.answered(request.url)
                    // An OpenAI-compatible service's object outside the `data:` lines, after them or in their place: a
                    // problem object, or (sent as `application/json`) the whole answer, not streamed.
                    var check = StreamCheck(provider: provider, secret: secret, json: http.mimeType == "application/json")
                    try await read(bytes, provider: provider, secret: secret, check: &check,
                                   throwingUnanswered: throwingUnanswered, into: continuation)
                    if throwingUnanswered, check.unanswered { throw UnansweredStream() }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func shouldIgnore(_ error: any Error, ended: Bool) -> Bool {
        ended && (error as? URLError)?.code == .cancelled
    }

    /// `bytes`' lines, their events yielded to `continuation`, until the stream's end: the connection's, `[DONE]`, the
    /// Claude API's `message_stop`, or `afterStop` after the answer's stop (`StreamEnd`).
    private static func read(_ bytes: HTTPStream.Body, provider: Provider, secret: String?, check: inout StreamCheck,
                             throwingUnanswered: Bool,
                             into continuation: AsyncThrowingStream<BedrockStreamEvent, Error>.Continuation) async throws {
        let stopped = StreamEnd(bytes)
        defer { stopped.disarm() }
        var lines = bytes.lines.makeAsyncIterator()
        do {
            while let line = try await lines.next() {
                let events: [BedrockStreamEvent]
                if line.hasPrefix("data:") {
                    let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                    if payload.isEmpty { continue }
                    if payload == "[DONE]" { break }
                    events = try HTTPProviders.events(fromData: payload, provider: provider, hiding: secret)
                    check.read(payload: payload, events: events)
                    if events.isEmpty, provider == .anthropic, HTTPProviders.isMessageStop(payload) { break }
                } else {
                    do {
                        events = try check.read(line: line)
                    } catch let problem as ProviderError where throwingUnanswered {
                        throw UnansweredStream(problem: problem)
                    }
                }
                for event in events { continuation.yield(event) }
                if events.contains(where: \.isStop) { stopped.arm() }
            }
        } catch let error where shouldIgnore(error, ended: stopped.ended) {
            // Its answer over, the connection left open: ended `afterStop` after its stop. An object sent last outside the
            // `data:` lines with no line break after it (a problem) is still read.
            guard let rest = lines.partial, !rest.hasPrefix("data:") else { return }
            do {
                for event in try check.read(line: rest) { continuation.yield(event) }
            } catch let problem as ProviderError where throwingUnanswered {
                throw UnansweredStream(problem: problem)
            }
        }
    }
}

/// Ends a stream's request `SSEStream.afterStop` after its answer's stop (`arm`), unless it ended first (`disarm`):
/// its reading then ends with `URLError(.cancelled)`, and `ended` says the stream is over.
private final class StreamEnd: Sendable {
    private let body: HTTPStream.Body
    private let state = Locked<(timer: DispatchWorkItem?, ended: Bool)>(initialState: (nil, false))

    init(_ body: HTTPStream.Body) {
        self.body = body
    }

    var ended: Bool { state.withLock { $0.ended } }

    func arm() {
        state.withLock { state in
            guard state.timer == nil else { return }
            let timer = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.state.withLock { $0.ended = true }
                self.body.cancel()
            }
            state.timer = timer
            DispatchQueue.global().asyncAfter(deadline: .now() + SSEStream.afterStop, execute: timer)
        }
    }

    func disarm() {
        state.withLock {
            $0.timer?.cancel()
            $0.timer = nil
        }
    }
}

extension BedrockStreamEvent {
    /// The answer's stop (`messageStop`).
    var isStop: Bool {
        if case .messageStop = self { return true }
        return false
    }
}

extension HTTPProviders {
    /// The Claude API's last event (`{"type": "message_stop"}`): nothing comes after it.
    static func isMessageStop(_ payload: String) -> Bool {
        let object = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any]
        return object?["type"] as? String == "message_stop"
    }
}
