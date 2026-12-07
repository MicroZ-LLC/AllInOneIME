import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// An OpenAI-compatible request asked without streaming (`StreamingSupport`): the streamed request with `"stream":
/// false`, to the same address with the same key, and its answer, an ordinary Chat Completions body
/// (`choices[0].message.content`, `finish_reason`, `usage`), as the events of a streamed one: the text, the usage, then
/// the stop reason ("max_tokens" when cut off).
enum WholeAnswer {
    /// The most of a body read: an answer is a few kilobytes.
    static let limit = 4 * 1024 * 1024
    /// The least time the request waits, in seconds: without streaming nothing arrives until the whole answer is
    /// written, so the configured wait (15 s by default, between a stream's chunks) would cut off a slow model.
    static let minimumTimeout: TimeInterval = 60

    /// `warmth` told of an answer (`ConnectionWarmth.answered`), as `SSEStream.events`.
    static func events(_ streamed: URLRequest, provider: Provider, session: URLSession,
                       warmth: ConnectionWarmth? = nil) -> AsyncThrowingStream<BedrockStreamEvent, Error> {
        let secret = HTTPProviders.secret(of: streamed)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let request = try unstreamed(streamed, provider: provider)
                    // Every redirect refused, as a stream's.
                    let (bytes, response) = try await HTTPStream.bytes(for: request, session: session, redirect: { _ in nil })
                    guard let http = response as? HTTPURLResponse else {
                        throw ProviderError.invalidResponse(provider, "not an HTTP response")
                    }
                    var body = [UInt8]()
                    for try await byte in bytes {
                        body.append(byte)
                        if body.count >= (http.statusCode == 200 ? limit : 64 * 1024) { break }
                    }
                    guard http.statusCode == 200 else {
                        throw HTTPProviders.httpError(provider: provider, status: http.statusCode,
                                                      body: HTTPProviders.hiding(secret, in: body))
                    }
                    warmth?.answered(request.url)
                    for event in try events(fromBody: body, provider: provider, hiding: secret) { continuation.yield(event) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// `request` with `"stream": false` in its body, JSON accepted, and at least `minimumTimeout` to answer: nothing
    /// else changed.
    static func unstreamed(_ request: URLRequest, provider: Provider) throws -> URLRequest {
        guard let data = request.httpBody, var json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw ProviderError.invalidResponse(provider, "no request body")
        }
        json["stream"] = false
        var request = request
        request.httpBody = try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys, .withoutEscapingSlashes])
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = max(request.timeoutInterval, minimumTimeout)
        return request
    }

    /// `events(fromBody:provider:)`, with `secret` kept out of any error it throws (`HTTPProviders.events(fromData:
    /// provider:hiding:)`).
    static func events(fromBody body: [UInt8], provider: Provider, hiding secret: String?) throws -> [BedrockStreamEvent] {
        do {
            return try events(fromBody: body, provider: provider)
        } catch {
            guard let secret, String(decoding: body, as: UTF8.self).contains(secret) else { throw error }
            return try events(fromBody: HTTPProviders.hiding(secret, in: body), provider: provider)
        }
    }

    /// The events of a whole Chat Completions body (the answer asked without streaming, or one a service sent so to a
    /// streamed request: `StreamCheck`). Throws for an error or a problem object (`HTTPProviders.problem`), a refusal,
    /// and what isn't such a body.
    static func events(fromBody body: [UInt8], provider: Provider) throws -> [BedrockStreamEvent] {
        guard let object = (try? JSONSerialization.jsonObject(with: Data(body))) as? [String: Any] else {
            throw ProviderError.invalidResponse(provider, BedrockClient.capped(String(decoding: body.prefix(1000), as: UTF8.self), 200))
        }
        if let problem = HTTPProviders.problem(in: object, provider: provider) { throw problem }
        guard let choice = (object["choices"] as? [[String: Any]])?.first else {
            throw ProviderError.invalidResponse(provider, "no choices")
        }
        var events: [BedrockStreamEvent] = []
        // Only the answer, as streamed: a reasoning model's `reasoning_content` is left out.
        if let text = content(of: choice["message"] as? [String: Any]), !text.isEmpty { events.append(.textDelta(text)) }
        if let usage = object["usage"] as? [String: Any] {
            events.append(.metadata(latencyMs: nil, inputTokens: usage["prompt_tokens"] as? Int,
                                    outputTokens: usage["completion_tokens"] as? Int))
        }
        let reason = choice["finish_reason"] as? String ?? "stop"
        if reason == "content_filter" { throw ProviderError.refused(provider) }
        events.append(.messageStop(reason: reason == "length" ? "max_tokens" : reason))
        return events
    }

    /// A message's text: its `content`, a string, or (some services') a list of parts with text.
    private static func content(of message: [String: Any]?) -> String? {
        if let text = message?["content"] as? String { return text }
        let parts = message?["content"] as? [[String: Any]]
        return parts.map { $0.compactMap { $0["text"] as? String }.joined() }
    }
}
