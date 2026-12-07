import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// The settings' Test buttons: Test Connection (the AI provider) and the Notion link's. Each works on
// what it is given (a copy of the config, the key as kept), off whatever thread or actor shows its answer.

extension SettingsStore {
    /// Test Connection: one conversion with `config` as it is now, of a sentence in its first input language. Passed:
    /// how long it took and the first version (and the first rewrite that says something else, as the candidate panel
    /// shows them); failed: why. `loadCredentials`: Bedrock's, fetched again through the profile's whole chain (a
    /// program, STS, SSO), not the cached ones.
    public static func testConnection(_ config: Config, loadCredentials: @escaping Converter.CredentialLoader) async -> TestStatus {
        let converter = Converter(loadConfig: { config }, loadCredentials: loadCredentials)
        // In the first input language: an English-only user sees an English test.
        let sample = switch config.inputLanguages.first ?? .english {
        case .chinese: "我今天有点不舒服"
        case .english: "i dont feel so good today"
        case .french: "je me sens pas tres bien aujourdhui"
        case .korean: "오늘 몸이 좀 안 좋아요"
        case .hindi: "आज मेरी तबीयत ठीक नहीं है"
        }
        do {
            var final = ConversionResult.empty
            var elapsed: TimeInterval = 0
            for try await update in converter.convert(sample) where update.isFinal {
                final = update.result
                elapsed = update.elapsed
            }
            // Three versions with one translation language, a line each with several.
            guard let first = final.versions.first?.text ?? final.translations.first?.line.text else {
                // Said with the provider in use's name (`UIText.describe`), never Bedrock's for another.
                let none = tr("没有返回结果", "no result")
                guard config.provider != .bedrock else { throw BedrockError.invalidResponse(none) }
                throw ProviderError.invalidResponse(config.provider, none)
            }
            // Like the candidate panel: a rewrite that only changes punctuation or repeats a row isn't shown.
            let shown = Set(([sample] + final.versions.map(\.text) + final.translations.map(\.line.text)).map(\.wordingKey))
            let rewrite = final.rewrites.first { !shown.contains($0.line.text.wordingKey) }
                .map { "\n" + (RewriteStyle.named($0.style).map(UIText.name) ?? $0.style) + tr("：", ": ") + $0.line.text } ?? ""
            // An OpenAI-compatible service asked without streaming (`StreamingSupport`), now or since an earlier request.
            let unstreamed = config.provider == .openai && converter.client.bedrock.streaming.skips(config.settings(for: .openai))
                ? "\n" + tr("（没有用流式：这个服务对流式请求没有回答）", "(without streaming: this service didn't answer a streamed request)") : ""
            return .passed(String(format: tr("%.1f 秒：%@%@", "%.1f s: %@%@"), elapsed, first, rewrite) + unstreamed)
        } catch {
            return .failed(UIText.describe(error))
        }
    }

    /// The Notion link's Test: `link` (else the page or database kept, `kept`) resolved with the token kept, within
    /// 10 s. Throws what went wrong (`NoteError`, …).
    public static func resolveNotion(link: String, kept: NotionTarget?, session: URLSession) async throws -> NotionTarget {
        let link = link.trimmingCharacters(in: .whitespacesAndNewlines)
        let id: String
        if link.isEmpty {
            guard let kept else { throw NoteError.notionNotSetUp }
            id = kept.id
        } else {
            guard let found = NotionLink.id(from: link) else { throw NoteError.notNotionLink }
            id = found
        }
        // The keychain may ask for the login password: not on the caller's thread.
        let token = await Task.detached { NotionAPI.loadToken() }.value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !token.isEmpty else { throw NoteError.notionNotSetUp }
        return try await NotionAPI.resolve(id, token: token, session: session)
    }

    /// What the Notion link's Test found: @note saves there from now on.
    public func useNotion(_ target: NotionTarget) {
        config.notes.notion = target
        config.notes.destination = .notion
        save()
    }
}
