import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Request body for the Bedrock Converse / ConverseStream APIs (the subset we use).
public struct ConverseRequest: Encodable, Equatable, Sendable {
    public struct Text: Encodable, Equatable, Sendable {
        public var text: String
        public init(_ text: String) { self.text = text }
    }

    public struct Message: Encodable, Equatable, Sendable {
        public var role: String
        public var content: [Text]
        /// A screenshot sent with the text (`PromptImage`), only to a model that can see it (`Provider.seesImages`):
        /// before the text, as `{"image": {"format": …, "source": {"bytes": base64}}}` blocks.
        public var images: [PromptImage] = []

        public init(role: String, text: String) {
            self.role = role
            self.content = [Text(text)]
        }

        private enum Keys: String, CodingKey { case role, content }

        private struct ImageBlock: Encodable {
            struct Image: Encodable {
                struct Source: Encodable { var bytes: String }
                var format: String
                var source: Source
            }

            var image: Image
        }

        public func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: Keys.self)
            try container.encode(role, forKey: .role)
            var blocks = container.nestedUnkeyedContainer(forKey: .content)
            for image in images {
                try blocks.encode(ImageBlock(image: .init(format: image.format, source: .init(bytes: image.base64))))
            }
            for text in content { try blocks.encode(text) }
        }
    }

    public struct InferenceConfig: Encodable, Equatable, Sendable {
        public var maxTokens: Int?
        public var temperature: Double?
    }

    /// What the model is asked beyond the Converse API's own fields (Bedrock's `additionalModelRequestFields`; the Claude
    /// API's request has them at its top level): only autocomplete's request has some, to ask a Claude model not to think
    /// (`Autocomplete.Thinking`). Nil: none.
    public struct ModelFields: Encodable, Equatable, Sendable {
        public struct Thinking: Encodable, Equatable, Sendable {
            /// "disabled", or "between_tools" (Claude Sonnet 5.5's no thinking).
            public var type: String
        }

        public var thinking: Thinking?
    }

    public var system: [Text]
    public var messages: [Message]
    public var inferenceConfig: InferenceConfig
    public var additionalModelRequestFields: ModelFields?
}

public enum BedrockStreamEvent: Equatable, Sendable {
    case textDelta(String)
    /// The whole answer so far, in place of the text before it: Apple's on-device model revised what it had sent.
    case textReplaced(String)
    case messageStop(reason: String?)
    case metadata(latencyMs: Int?, inputTokens: Int?, outputTokens: Int?)

    /// `text`, the answer so far, with this event's text in it: a delta added, a replacement in its place. False for the
    /// other events, which leave it as it is.
    func apply(to text: inout String) -> Bool {
        switch self {
        case let .textDelta(delta): text += delta
        case let .textReplaced(whole): text = whole
        case .messageStop, .metadata: return false
        }
        return true
    }
}

public enum BedrockError: Error, LocalizedError, Equatable {
    case invalidRegion(String)
    case http(status: Int, type: String?, message: String)
    case stream(type: String, message: String)
    case invalidResponse(String)
    /// Bedrock doesn't serve `model` in `region` (`isInvalidModel`): the model ID and the region as they were sent.
    case modelNotInRegion(model: String, region: String)

    public var errorDescription: String? {
        switch self {
        case let .invalidRegion(r):
            return "无效的 region：\(r)"
        case let .http(status, type, message):
            return "Bedrock \(type ?? "HTTP \(status)")：\(message)"
        case let .stream(type, message):
            return "Bedrock \(type)：\(message)"
        case let .invalidResponse(detail):
            return "Bedrock 响应无法解析：\(detail)"
        case let .modelNotInRegion(model, region):
            return "Bedrock 在 \(region) 不提供 \(model)"
        }
    }
}

/// Minimal client for `POST /model/{modelId}/converse-stream` on bedrock-runtime.
public struct BedrockClient: Sendable {
    public let session: URLSession
    /// The models that refused a temperature, here and for the other providers of `ChatClient`.
    let temperatureSupport: TemperatureSupport
    /// When something last went to each service on `session`, the origins a request succeeded at, and the HEADs that open
    /// a connection ahead of a request (`Converter.warmConnection`), here and for the other providers of `ChatClient`.
    let warmth: ConnectionWarmth
    /// The OpenAI-compatible backends asked without streaming, for `ChatClient`.
    let streaming: StreamingSupport

    /// The app's own client: a session of its own (`makeSession`), the models that refuse a temperature and the origins a
    /// request succeeded at kept in the caches (`TemperatureSupport.shared`, `WarmOrigins.shared`), the backends that
    /// can't stream the process's (`StreamingSupport.shared`).
    public init() {
        self.init(session: Self.makeSession(), temperatureSupport: .shared, warmOrigins: .shared, streaming: .shared)
    }

    /// A client on `session`, one of the caller's own (a stub's: the tests', the self-test's): the models that refuse a
    /// temperature, the origins a request succeeded at and the backends that can't stream it keeps for itself, in memory,
    /// never in the user's caches.
    public init(session: URLSession) {
        self.init(session: session, temperatureSupport: TemperatureSupport(file: nil))
    }

    init(session: URLSession, temperatureSupport: TemperatureSupport, warmOrigins: WarmOrigins = WarmOrigins(file: nil),
         streaming: StreamingSupport = StreamingSupport()) {
        self.init(session: session, temperatureSupport: temperatureSupport, warmth: ConnectionWarmth(succeeded: warmOrigins),
                  streaming: streaming)
    }

    /// A client on `session` whose connections `warmth` opens ahead (a test's), the rest as `init(session:)`'s.
    init(session: URLSession, warmth: ConnectionWarmth) {
        self.init(session: session, temperatureSupport: TemperatureSupport(file: nil), warmth: warmth, streaming: StreamingSupport())
    }

    private init(session: URLSession, temperatureSupport: TemperatureSupport, warmth: ConnectionWarmth, streaming: StreamingSupport) {
        self.session = session
        self.temperatureSupport = temperatureSupport
        self.warmth = warmth
        self.streaming = streaming
    }

    /// One long-lived session so the TLS connection is reused between conversions.
    public static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        #if canImport(Darwin)
        configuration.waitsForConnectivity = false  // read-only elsewhere (and false there)
        #endif
        configuration.timeoutIntervalForResource = 120
        return URLSession(configuration: configuration)
    }

    public static func endpoint(region: String, modelId: String) throws -> URL {
        let model = SigV4Signer.uriEncode(modelId)
        guard let url = URL(string: try origin(region: region).absoluteString + "/model/\(model)/converse-stream") else {
            throw BedrockError.invalidRegion(region)
        }
        return url
    }

    /// bedrock-runtime's address in `region`, without a path: what the requests there go to.
    public static func origin(region: String) throws -> URL {
        guard !region.isEmpty,
              region.unicodeScalars.allSatisfy({ CharacterSet.lowercaseLetters.contains($0) && $0.isASCII
                  || CharacterSet.decimalDigits.contains($0) && $0.isASCII || $0 == "-" }),
              let url = URL(string: "https://bedrock-runtime.\(region).amazonaws.com")
        else {
            throw BedrockError.invalidRegion(region)
        }
        return url
    }

    /// Builds the signed HTTP request, signed at the real time (`SigV4Signer.sign`). Exposed so tools can capture raw
    /// responses.
    public static func makeRequest(
        _ body: ConverseRequest, modelId: String, region: String,
        credentials: AWSCredentials, timeout: TimeInterval, date: Date = Date()
    ) throws -> URLRequest {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        let data = try encoder.encode(body)
        var request = URLRequest(url: try endpoint(region: region, modelId: modelId), timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.httpBody = data
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/vnd.amazon.eventstream", forHTTPHeaderField: "Accept")
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        SigV4Signer(credentials: credentials, region: region, service: "bedrock")
            .sign(&request, body: data, date: date)
        return request
    }

    /// The answer to `body`, without its temperature for a model that refuses one (`TemperatureSupport`).
    public func converseStream(
        _ body: ConverseRequest, modelId: String, region: String,
        credentials: AWSCredentials, timeout: TimeInterval
    ) -> AsyncThrowingStream<BedrockStreamEvent, Error> {
        let (session, warmth) = (session, warmth)
        warmth.sending(to: try? Self.origin(region: region))
        guard body.inferenceConfig.temperature != nil else {
            return Self.converseStream(body, modelId: modelId, region: region, credentials: credentials, timeout: timeout,
                                       session: session, warmth: warmth)
        }
        return temperatureSupport.adapting(.bedrock, model: modelId) { withoutTemperature in
            var body = body
            if withoutTemperature { body.inferenceConfig.temperature = nil }
            return Self.converseStream(body, modelId: modelId, region: region, credentials: credentials, timeout: timeout,
                                       session: session, warmth: warmth)
        }
    }

    /// One request, `body` as it is.
    /// `warmth` told of an answer (`ConnectionWarmth.answered`).
    static func converseStream(
        _ body: ConverseRequest, modelId: String, region: String,
        credentials: AWSCredentials, timeout: TimeInterval, session: URLSession, warmth: ConnectionWarmth? = nil
    ) -> AsyncThrowingStream<BedrockStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let request = try Self.makeRequest(
                        body, modelId: modelId, region: region, credentials: credentials, timeout: timeout)
                    let (bytes, response) = try await HTTPStream.bytes(for: request, session: session,
                                                           redirect: { _ in nil }, refusesAuthentication: true)
                    guard let http = response as? HTTPURLResponse else {
                        throw BedrockError.invalidResponse("not an HTTP response")
                    }
                    guard http.statusCode == 200 else {
                        var errorBody = [UInt8]()
                        for try await byte in bytes {
                            errorBody.append(byte)
                            if errorBody.count >= 64 * 1024 { break }
                        }
                        throw Self.httpError(
                            status: http.statusCode,
                            typeHeader: http.value(forHTTPHeaderField: "x-amzn-ErrorType"),
                            body: errorBody)
                    }
                    warmth?.answered(request.url)
                    var decoder = EventStreamDecoder()
                    for try await byte in bytes {
                        decoder.append(byte)
                        while let message = try decoder.next() {
                            if let event = try Self.event(from: message) {
                                continuation.yield(event)
                            }
                        }
                    }
                    if decoder.pendingByteCount > 0 {
                        throw BedrockError.invalidResponse("stream ended mid-message")
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: - Decoding

    private struct DeltaPayload: Decodable {
        struct Delta: Decodable { var text: String? }
        var delta: Delta?
    }

    private struct StopPayload: Decodable { var stopReason: String? }

    private struct MetadataPayload: Decodable {
        struct Usage: Decodable { var inputTokens: Int?; var outputTokens: Int? }
        struct Metrics: Decodable { var latencyMs: Int? }
        var usage: Usage?
        var metrics: Metrics?
    }

    private struct ErrorPayload: Decodable {
        var message: String?
        var Message: String?
        var __type: String?
    }

    /// Maps one event-stream message to an event; returns nil for events we ignore
    /// (messageStart, contentBlockStart/Stop). Exception messages are thrown.
    public static func event(from message: EventStreamMessage) throws -> BedrockStreamEvent? {
        let decoder = JSONDecoder()
        let payload = Data(message.payload)
        switch message.string(":message-type") {
        case "event":
            switch message.string(":event-type") {
            case "contentBlockDelta":
                let text = try? decoder.decode(DeltaPayload.self, from: payload).delta?.text
                return text.map { .textDelta($0) }
            case "messageStop":
                return .messageStop(reason: try? decoder.decode(StopPayload.self, from: payload).stopReason)
            case "metadata":
                let meta = try? decoder.decode(MetadataPayload.self, from: payload)
                return .metadata(
                    latencyMs: meta?.metrics?.latencyMs,
                    inputTokens: meta?.usage?.inputTokens,
                    outputTokens: meta?.usage?.outputTokens)
            default:
                return nil
            }
        case "exception":
            let body = try? decoder.decode(ErrorPayload.self, from: payload)
            throw BedrockError.stream(
                type: capped(message.string(":exception-type") ?? "Exception", 100),
                message: capped(body?.message ?? body?.Message ?? String(decoding: message.payload.prefix(2000), as: UTF8.self)))
        case "error":
            throw BedrockError.stream(
                type: capped(message.string(":error-code") ?? "Error", 100),
                message: capped(message.string(":error-message") ?? ""))
        default:
            throw BedrockError.invalidResponse("unknown message type \(capped(message.string(":message-type") ?? "nil", 100))")
        }
    }

    /// Server-provided text ends up in the candidate panel; keep it short.
    static func capped(_ s: String, _ limit: Int = 300) -> String {
        s.count <= limit ? s : String(s.prefix(limit)) + "…"
    }

    static func httpError(status: Int, typeHeader: String?, body: [UInt8]) -> BedrockError {
        let parsed = try? JSONDecoder().decode(ErrorPayload.self, from: Data(body))
        // x-amzn-ErrorType looks like "AccessDeniedException:http://internal.amazon.com/..."
        let type = (typeHeader?.split(separator: ":").first.map(String.init))
            ?? parsed?.__type.flatMap { $0.split(separator: "#").last.map(String.init) }
        let message = parsed?.message ?? parsed?.Message
            ?? String(decoding: body.prefix(500), as: UTF8.self)
        return .http(status: status, type: type.map { capped($0, 100) }, message: capped(message))
    }
}
