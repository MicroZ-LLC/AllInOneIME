import Foundation

/// The kind of an error a request failed with, for the public log and `@reportissue`'s trace: never a message a server
/// sent (moved out of InputSession.swift, which may not grow).
extension InputSession {
    /// An error's kind without any server-provided text (safe for the public log).
    public func errorKind(_ error: Error) -> String { services.errorKind(error) ?? Self.errorKind(error) }

    public static func errorKind(_ error: Error) -> String {
        switch error {
        case let BedrockError.http(status, type, _): return "http \(status) \(type ?? "-")"
        case let BedrockError.stream(type, _): return "stream \(type)"
        case BedrockError.invalidResponse: return "invalid response"
        case BedrockError.invalidRegion: return "invalid region"
        case let ProviderError.http(provider, status, type, _): return "\(provider.rawValue) http \(status) \(type ?? "-")"
        case let ProviderError.stream(provider, type, _): return "\(provider.rawValue) stream \(type)"
        case let ProviderError.missingKey(provider): return "\(provider.rawValue) no key"
        case let ProviderError.refused(provider): return "\(provider.rawValue) refused"
        case ProviderError.signedOut: return "hosted signed out"
        case ProviderError.quotaExhausted: return "hosted quota exhausted"
        case let NoteError.notionRefused(code): return "notion refused \(code)"
        case let NoteError.notionTrouble(status): return "notion http \(status)"
        case let error as NoteError: return "note \(String(describing: error).prefix { $0 != "(" })"
        case let urlError as URLError: return "url \(urlError.code.rawValue)"
        default: return String(describing: type(of: error))
        }
    }
}
