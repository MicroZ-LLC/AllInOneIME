import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// What a service says went wrong once it has answered HTTP 200 (#248), and the key kept out of every error.
extension HTTPProviders {
    /// The JSON object of one `data:` payload. Throws for what isn't one, and for an error or a problem it says.
    static func streamObject(fromData payload: String, provider: Provider) throws -> [String: Any] {
        guard let object = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any] else {
            throw ProviderError.invalidResponse(provider, BedrockClient.capped(payload, 200))
        }
        if let problem = problem(in: object, provider: provider) { throw problem }
        return object
    }

    /// The error an object a service sent says; nil when it isn't one. Every API's error object (`{"error": {"type" |
    /// "status" | "code": …, "message": …}}`); from an OpenAI-compatible service also an error string (`{"error": "…"}`)
    /// and, with no `choices`, a problem object (`{"title", "detail", "status"}`, or `{"status", "message"}`): its status
    /// (else its title) and its detail (else its message, else its title), capped like the other errors.
    static func problem(in object: [String: Any], provider: Provider) -> ProviderError? {
        if let error = object["error"] as? [String: Any] {
            if provider == .hosted, let type = errorType(error), hostedRefusals.contains(type) { return .refused(.hosted) }
            return .stream(provider: provider, type: BedrockClient.capped(errorType(error) ?? "error", 100),
                           message: BedrockClient.capped(error["message"] as? String ?? ""))
        }
        guard provider == .openai else { return nil }
        if let message = object["error"] as? String {
            return .stream(provider: provider, type: "error", message: BedrockClient.capped(message))
        }
        guard object["choices"] == nil else { return nil }
        func text(_ key: String) -> String? { (object[key] as? String).flatMap { $0.isEmpty ? nil : $0 } }
        // Only an error's status: a service may say `"status": "ok"` along the way.
        let status = ((object["status"] as? Int) ?? (object["status"] as? String).flatMap { Int($0) }).flatMap { $0 >= 400 ? $0 : nil }
        let title = text("title"), detail = text("detail") ?? text("message")
        guard status != nil || title != nil || detail != nil else { return nil }
        return .stream(provider: provider, type: BedrockClient.capped(status.map(String.init) ?? title ?? "error", 100),
                       message: BedrockClient.capped(detail ?? title ?? ""))
    }

    /// The key `request` carries (its `x-api-key`, `x-goog-api-key` or `Authorization: Bearer`), to keep out of what an
    /// error says: a service may echo it. Nil for none, or for one too short to be a secret (a local server's "ollama"),
    /// which would mask parts of words.
    static func secret(of request: URLRequest) -> String? {
        let bearer = request.value(forHTTPHeaderField: "Authorization").map { $0.hasPrefix("Bearer ") ? String($0.dropFirst(7)) : $0 }
        guard let key = request.value(forHTTPHeaderField: "x-api-key") ?? request.value(forHTTPHeaderField: "x-goog-api-key") ?? bearer,
              key.count >= 8 else { return nil }
        return key
    }

    /// `text` with `secret` in it masked.
    static func hiding(_ secret: String?, in text: String) -> String {
        guard let secret, text.contains(secret) else { return text }
        return text.replacingOccurrences(of: secret, with: "***")
    }

    /// An error body with `secret` in it masked.
    static func hiding(_ secret: String?, in body: [UInt8]) -> [UInt8] {
        guard let secret else { return body }
        let text = String(decoding: body, as: UTF8.self)
        return text.contains(secret) ? Array(hiding(secret, in: text).utf8) : body
    }

    /// `events(fromData:provider:)`, with `secret` kept out of any error it throws: such a payload is read again with it
    /// masked, so the cap can't cut the key in half either. An answer's text is read as it is.
    static func events(fromData payload: String, provider: Provider, hiding secret: String?) throws -> [BedrockStreamEvent] {
        do {
            return try events(fromData: payload, provider: provider)
        } catch {
            guard let secret, payload.contains(secret) else { throw error }
            return try events(fromData: hiding(secret, in: payload), provider: provider)
        }
    }
}

/// What an OpenAI-compatible stream says besides its events (#248): a JSON object sent outside the `data:` lines (a
/// problem object, `{"title", "detail", "status"}`, after the stream started on a line of its own, or as the whole body
/// over several lines; in a body sent as `application/json`, also a whole Chat Completions answer), and whether it
/// answered in Chat Completions chunks with no text in any and wasn't cut off (`unanswered`: a reasoning model that spent
/// its tokens thinking would be cut off without streaming too). The other providers' streams are read as before.
struct StreamCheck {
    let provider: Provider
    /// The key, masked in what an object says (`HTTPProviders.secret`).
    let secret: String?
    /// Whether the body was sent as `application/json`: an object in it may be the whole answer, not streamed.
    let json: Bool
    private var lines: [String] = []
    private var size = 0
    private var chunks = false
    private var answered = false
    private var cutOff = false
    /// The most of one object read: a problem is a few hundred bytes, a whole answer a few kilobytes.
    private var limit: Int { json ? WholeAnswer.limit : 64 * 1024 }

    init(provider: Provider, secret: String?, json: Bool) {
        self.provider = provider
        self.secret = secret
        self.json = json
    }

    /// Whether Chat Completions chunks came, none had text, and none said it was cut off.
    var unanswered: Bool { chunks && !answered && !cutOff }

    /// A `data:` payload read, into `events`: what was begun outside the `data:` lines wasn't an object.
    mutating func read(payload: String, events: [BedrockStreamEvent]) {
        guard provider == .openai else { return }
        (lines, size) = ([], 0)
        chunks = chunks || payload.contains(#""choices""#)
        answered = answered || events.contains { $0.hasText }
        cutOff = cutOff || events.contains(.messageStop(reason: "max_tokens"))
    }

    /// A line that isn't `data:` read: the events of the whole answer (`json`) the object it ends is, else none. Throws the
    /// error the object says, if it is one.
    mutating func read(line: String) throws -> [BedrockStreamEvent] {
        guard provider == .openai else { return [] }
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !lines.isEmpty || trimmed.hasPrefix("{") else { return [] }
        lines.append(line)
        size += line.utf8.count
        guard size <= limit else {
            (lines, size) = ([], 0)
            return []
        }
        guard trimmed.hasSuffix("}") else { return [] }
        let body = lines.joined(separator: "\n"), text = HTTPProviders.hiding(secret, in: body)
        guard let object = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] else { return [] }
        (lines, size) = ([], 0)
        if let problem = HTTPProviders.problem(in: object, provider: provider) { throw problem }
        // An answer's text is read as it is, the key not masked.
        guard json, object["choices"] != nil else { return [] }
        return try WholeAnswer.events(fromBody: Array(body.utf8), provider: provider, hiding: secret)
    }
}
