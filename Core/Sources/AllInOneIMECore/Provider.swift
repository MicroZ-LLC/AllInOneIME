import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Where requests to the model go. Bedrock signs with AWS keys from ~/.aws; the others take an API
/// key (`APIKeys`).
public enum Provider: String, Codable, CaseIterable, Sendable {
    case bedrock
    /// The Claude API (api.anthropic.com).
    case anthropic
    /// The Gemini API (generativelanguage.googleapis.com).
    case gemini
    /// Any OpenAI-compatible chat completions API: OpenAI, DeepSeek, Qwen, OpenRouter, Ollama, …
    case openai
    /// The developer's own service (`HostedService`): sign in with Google, free requests each day.
    case hosted
    /// Apple's on-device model (`AppleModel`, macOS 26): no key, nothing leaves the Mac.
    case apple

    /// The providers the settings offer (the hosted one once it is set up; Apple's on macOS 26 and later, greyed out
    /// with the reason when it can't be used).
    public static var offered: [Provider] { offered(apple: AppleModel.system.availability) }

    static func offered(apple: AppleModelAvailability) -> [Provider] {
        [.bedrock, .anthropic, .gemini, .openai] + (HostedService.isConfigured ? [.hosted] : [])
            + (apple.isOffered ? [.apple] : [])
    }

    public var displayName: String {
        switch self {
        case .bedrock: return "Amazon Bedrock"
        case .anthropic: return "Claude API"
        case .gemini: return "Gemini API"
        case .openai: return "OpenAI-compatible API"
        case .hosted: return "AllInOneIME Cloud"
        case .apple: return "Apple Intelligence (on this Mac)"
        }
    }

    /// The host of the provider's own service (its default base URL's): the one its `keyVariables` go to.
    var ownHost: String { HTTPProviders.host(of: .defaults(for: self)) ?? "" }

    /// Environment variables (of the user's login shell) that hold the API key when the keychain has none.
    public var keyVariables: [String] {
        switch self {
        case .bedrock, .hosted, .apple: return []
        case .anthropic: return ["ANTHROPIC_API_KEY"]
        case .gemini: return ["GEMINI_API_KEY", "GOOGLE_API_KEY"]
        case .openai: return ["OPENAI_API_KEY"]
        }
    }
}

/// The model settings of one API-key provider (`Config.anthropic`, `.gemini`, `.openai`).
/// Unset fields fall back to the provider's defaults (`ProviderSettings.defaults`).
public struct ProviderSettings: Codable, Equatable, Sendable {
    public var model: String?
    /// The API's base URL, e.g. "https://api.deepseek.com/v1" for an OpenAI-compatible service.
    public var baseURL: String?
    /// How much the model thinks: the Claude API's `output_config.effort`, Gemini's
    /// `thinkingConfig.thinkingLevel`, OpenAI's `reasoning_effort` ("low", "medium", "high").
    /// An empty string sends nothing (for models that don't take it).
    public var effort: String?
    /// Sent only when set: the current Claude models reject any non-default value.
    public var temperature: Double?

    public init(model: String? = nil, baseURL: String? = nil, effort: String? = nil, temperature: Double? = nil) {
        self.model = model
        self.baseURL = baseURL
        self.effort = effort
        self.temperature = temperature
    }

    public static func defaults(for provider: Provider) -> ProviderSettings {
        switch provider {
        case .bedrock:
            return ProviderSettings()
        case .hosted:
            // The model is the service's; the app only knows where it is.
            return ProviderSettings(model: "hosted", baseURL: HostedService.baseURL, effort: "")
        case .anthropic:
            // The fastest, cheapest Claude at low effort: an input method waits on every sentence.
            return ProviderSettings(model: "claude-haiku-5-5", baseURL: "https://api.anthropic.com", effort: "low")
        case .gemini:
            return ProviderSettings(model: "gemini-3.8-flash", baseURL: "https://generativelanguage.googleapis.com",
                                    effort: "low")
        case .openai:
            // OpenAI's most efficient model; another service's model is typed in with its base URL.
            return ProviderSettings(model: "gpt-6-luna", baseURL: "https://api.openai.com/v1", effort: "")
        case .apple:
            // The system's model, nothing to choose.
            return ProviderSettings(model: AppleModel.modelName, effort: "")
        }
    }

    /// These settings with the provider's defaults for whatever is unset or empty.
    public func resolved(for provider: Provider) -> ProviderSettings {
        let d = Self.defaults(for: provider)
        func pick(_ value: String?, _ fallback: String?) -> String? {
            guard let value = value?.trimmingCharacters(in: .whitespaces), !value.isEmpty else { return fallback }
            return value
        }
        let base = pick(baseURL, d.baseURL)
        // OpenAI's default model is OpenAI's: another service at its own base URL has no default. OpenAI's written
        // another way ("…/v1/", the host in capitals) is still OpenAI's.
        let defaultModel = provider == .openai && Self.comparable(base) != Self.comparable(d.baseURL) ? nil : d.model
        return ProviderSettings(model: pick(model, defaultModel), baseURL: base,
                                effort: effort ?? d.effort, temperature: temperature ?? d.temperature)
    }

    /// A base URL as compared: without the trailing "/" (as requests go, `HTTPProviders.makeRequest`), the scheme and
    /// host in lower case. The path keeps its case: a server may tell it apart.
    static func comparable(_ url: String?) -> String {
        let url = (url ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard let scheme = url.range(of: "://") else { return url }
        let path = url[scheme.upperBound...].firstIndex(of: "/") ?? url.endIndex
        return url[..<path].lowercased() + url[path...]
    }

    /// `effort`, or nil when nothing is to be sent.
    var effortToSend: String? {
        guard let effort = effort?.trimmingCharacters(in: .whitespaces), !effort.isEmpty else { return nil }
        return effort
    }
}

public enum ProviderError: Error, LocalizedError, Equatable {
    /// No API key in the keychain or the login shell's environment.
    case missingKey(Provider)
    /// No model set (an OpenAI-compatible service has no default).
    case missingModel(Provider)
    case invalidBaseURL(String)
    /// `http://` to a host on the internet: the key and the text would go unencrypted.
    case insecureBaseURL(String)
    /// The keychain's key was saved for another host than the base URL's (`APIKeys.load(_:for:)`).
    case keyForAnotherHost(Provider, saved: String)
    /// No key saved, and the one in the login shell (`variable`) goes only to the provider's own service, not the base
    /// URL's (`APIKeys.shellKeyGoes`).
    case shellKeyForAnotherHost(Provider, variable: String)
    case http(provider: Provider, status: Int, type: String?, message: String)
    case stream(provider: Provider, type: String, message: String)
    /// The model declined the request (the Claude API's `refusal` stop reason, Gemini's SAFETY finish).
    case refused(Provider)
    case invalidResponse(Provider, String)
    /// The hosted service: not signed in (or the session ended).
    case signedOut
    /// The hosted service: no free requests left today and no paid ones.
    case quotaExhausted

    public var errorDescription: String? {
        switch self {
        case let .missingKey(p): return "No API key for the \(p.displayName): add one in the settings"
        case let .missingModel(p): return "No model set for the \(p.displayName)"
        case let .invalidBaseURL(url): return "Invalid base URL: \(url)"
        case let .insecureBaseURL(url): return "Not sent over http:// to the internet (only to this Mac or the local network): \(url)"
        case let .keyForAnotherHost(p, saved):
            return "The \(p.displayName) API key was saved for \(saved), not this base URL: save the key again for it"
        case let .shellKeyForAnotherHost(p, variable):
            return "$\(variable) is sent only to \(p.ownHost), not this base URL: save a key for this service in the settings"
        case let .http(p, status, type, message): return "\(p.displayName) \(type ?? "HTTP \(status)"): \(message)"
        case let .stream(p, type, message): return "\(p.displayName) \(type): \(message)"
        case .refused(.apple): return "Apple Intelligence declined this request"
        case .refused(.hosted): return "The AI declined this request"
        case let .refused(p): return "The \(p.displayName) declined this request"
        case let .invalidResponse(p, detail): return "Couldn't read the \(p.displayName) response: \(detail)"
        case .signedOut, .quotaExhausted: return Self.hostedAdvice(self, onDevice: AppleModel.system.availability == .available)
        }
    }

    /// What a signed-out or used-up AllInOneIME Cloud says to do (`errorDescription`). With Apple Intelligence on this
    /// Mac (`onDevice`), switching to it in Settings → Assistant too: the Assistant itself runs on it then. Without it,
    /// the Assistant would fail the same way, so only signing in or a key of one's own.
    public static func hostedAdvice(_ error: ProviderError, onDevice: Bool) -> String? {
        switch error {
        case .signedOut:
            return onDevice ? "Sign in to AllInOneIME Cloud in the settings, or switch to Apple Intelligence in Settings → Assistant"
                : "Sign in to AllInOneIME Cloud in the settings, or add your own API key"
        case .quotaExhausted:
            return onDevice ? "No requests left today: subscribe or add your own API key in the settings, or switch to Apple Intelligence in Settings → Assistant"
                : "No requests left today: subscribe, or add your own API key in the settings"
        default: return nil
        }
    }
}

/// Streams one request to the configured provider. The events are the same for every provider
/// (`BedrockStreamEvent`): text deltas, then the stop reason ("max_tokens" when cut off).
public struct ChatClient: Sendable {
    public let bedrock: BedrockClient
    /// The on-device model (`Provider.apple`).
    public let apple: any AppleModelBackend
    /// What the on-device model's timeout is measured on (`AppleModel.stream`): a test's moves by hand.
    public let appleClock: any Clock<Duration>
    public var session: URLSession { bedrock.session }

    public init(bedrock: BedrockClient = BedrockClient(), apple: any AppleModelBackend = AppleModel.system,
                appleClock: any Clock<Duration> = ContinuousClock()) {
        self.bedrock = bedrock
        self.apple = apple
        self.appleClock = appleClock
    }

    /// The profile's credentials (`AWSCredentialResolver.shared` by default): fetched when the profile's kind needs it.
    public typealias CredentialLoader = @Sendable (_ profile: String) async throws -> AWSSharedConfig.Resolved
    /// The key for `provider` to send to `host` (nil: none); throws when that key isn't for `host`.
    public typealias KeyLoader = @Sendable (_ provider: Provider, _ host: String) throws -> String?

    public func stream(_ body: ConverseRequest, config: Config, loadCredentials: @escaping CredentialLoader,
                       loadKey: KeyLoader) -> AsyncThrowingStream<BedrockStreamEvent, Error> {
        do {
            switch config.provider {
            case .bedrock:
                return bedrockStream(body, config: config, loadCredentials: loadCredentials)
            case .anthropic, .gemini, .openai, .hosted:
                let provider = config.provider
                let settings = config.settings(for: provider)
                // A base URL with no host (typed without https://) is what's wrong, not the key looked up for it.
                guard let host = HTTPProviders.host(of: settings) else {
                    throw ProviderError.invalidBaseURL(settings.baseURL ?? "")
                }
                guard let key = try loadKey(provider, host)?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty else {
                    throw provider == .hosted ? ProviderError.signedOut : ProviderError.missingKey(provider)
                }
                let maxTokens = body.inferenceConfig.maxTokens ?? config.maxTokens
                let request = try HTTPProviders.makeRequest(body, provider: provider, settings: settings, key: key,
                                                            maxTokens: maxTokens, timeout: config.timeoutSeconds)
                let warmth = bedrock.warmth
                warmth.sending(to: request.url)
                let (session, streaming) = (session, bedrock.streaming)
                // An OpenAI-compatible service that answers a stream with nothing is asked without streaming
                // (`StreamingSupport`); the other providers stream as they are.
                let send: @Sendable (URLRequest) -> AsyncThrowingStream<BedrockStreamEvent, Error> = { request in
                    guard provider == .openai else { return SSEStream.events(request, provider: provider, session: session, warmth: warmth) }
                    return streaming.adapting(settings) { streamed in
                        streamed ? SSEStream.events(request, provider: provider, session: session, warmth: warmth, throwingUnanswered: true)
                            : WholeAnswer.events(request, provider: provider, session: session, warmth: warmth)
                    }
                }
                // The Claude API and OpenAI-compatible services: without the temperature for a model that refuses one
                // (`TemperatureSupport`), around the above. Gemini and the hosted service send theirs as they are.
                guard provider == .anthropic || provider == .openai, settings.temperature != nil else { return send(request) }
                var without = settings
                without.temperature = nil
                let retry = try HTTPProviders.makeRequest(body, provider: provider, settings: without, key: key,
                                                          maxTokens: maxTokens, timeout: config.timeoutSeconds)
                return bedrock.temperatureSupport.adapting(provider, model: settings.model ?? "") { withoutTemperature in
                    send(withoutTemperature ? retry : request)
                }
            case .apple:
                return AppleModel.stream(body, backend: apple, maxTokens: body.inferenceConfig.maxTokens ?? config.maxTokens,
                                         timeout: config.timeoutSeconds, clock: appleClock)
            }
        } catch {
            return AsyncThrowingStream { $0.finish(throwing: error) }
        }
    }
}
