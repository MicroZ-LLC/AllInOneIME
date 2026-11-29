import Foundation
import Testing
@testable import AllInOneIMECore

// Spec (0.7.6 review item 8, code quality, no behaviour change): "is a key valid for this base URL" is written twice,
// `Converter.hasKey` (Converter+FastRoute.swift) and `APIKeys.Source.sent(by:in:)` (APIKeys.swift). This pins what
// each answers TODAY, so that merging them keeps it. The truth is what a request does: a base URL without a valid
// host gets no key at all (`Converter.isReady` is false), a key saved for another host is refused, a key not yet
// bound to a host goes to the first one it is sent to.
// Known, deliberate difference today: for an invalid base URL `Source.sent(by:in:)` still shows a Keychain key
// without a bound host as set (`.keychain`), while `hasKey` says false (as a request does). The refactor may
// settle it either way for the Source (see the last test); `hasKey` must stay false.

@Suite("Key valid for this base URL: both implementations, as they are", .serialized)
struct KeyValidForBaseURLCharacterizationAcceptanceTests {
    private func config(base: String) throws -> Config {
        let json = #"{"provider": "openai", "openai": {"baseURL": "\#(base)"}}"#
        return try JSONDecoder().decode(Config.self, from: Data(json.utf8))
    }

    /// `body` with an in-memory keychain holding OpenAI's key, saved for `host` (nil: not bound to one).
    private func withKey<T>(boundTo host: String?, _ body: () throws -> T) rethrows -> T {
        var platform = Platform.current
        platform.secrets = .inMemory()
        _ = platform.secrets.write(Provider.openai.rawValue, "sk-test-openai-EXAMPLE", "AllInOneIME: OpenAI", host ?? "", "MPLE", Date())
        return try Platform.$override.withValue(platform, operation: body)
    }

    private func answers(base: String, boundTo host: String?) throws -> (source: APIKeys.Source, hasKey: Bool) {
        let config = try config(base: base)
        return withKey(boundTo: host) {
            (APIKeys.Source.keychain.sent(by: .openai, in: config),
             Converter(loadConfig: { config }).hasKey(.openai, config: config))
        }
    }

    @Test func boundHostMatchesTheBaseURLHost() throws {
        let result = try answers(base: "https://relay.example.com/v1", boundTo: "relay.example.com")
        #expect(result.source == .keychain)
        #expect(result.hasKey == true)
    }

    @Test func boundHostMatchesIgnoringCase() throws {
        let result = try answers(base: "https://Relay.Example.com/v1", boundTo: "relay.example.com")
        #expect(result.source == .keychain)
        #expect(result.hasKey == true)
    }

    @Test func boundHostDiffersFromTheBaseURLHost() throws {
        let result = try answers(base: "https://relay.example.com/v1", boundTo: "api.openai.com")
        #expect(result.source == .none)
        #expect(result.hasKey == false)
    }

    @Test func noBoundHostGoesToAnyValidBaseURL() throws {
        let result = try answers(base: "https://relay.example.com/v1", boundTo: nil)
        #expect(result.source == .keychain)
        #expect(result.hasKey == true)
    }

    @Test func invalidBaseURLHasNoKeyForARequest() throws {
        // No host to send to: a request finds no key, whatever the item says.
        #expect(try answers(base: "not a url", boundTo: "api.openai.com").hasKey == false)
        #expect(try answers(base: "not a url", boundTo: nil).hasKey == false)
    }

    @Test func invalidBaseURLWithAKeyBoundToAnotherHostIsNone() throws {
        #expect(try answers(base: "not a url", boundTo: "api.openai.com").source == .none)
    }

    /// The one place the two differ today (pinned as is; if a refactor makes the Source agree with a request, this
    /// is the single line to update, with the owner's say).
    @Test func invalidBaseURLWithAnUnboundKeychainKeyDiffersToday() throws {
        let result = try answers(base: "not a url", boundTo: nil)
        #expect(result.source == .keychain)
        #expect(result.hasKey == false)
    }
}
