import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for the `@reply` fix (0.7.8 RC, point 4 of 4), written from the spec by a separate agent (AGENTS.md
// rule 11). AllInOneIME Cloud (`Provider.hosted`) passes a model's refusal on as an HTTP 502 whose error type names the
// filter that blocked it ("OpenAIcontent_filter", "OpenAIBlocked", "GeminiBlocked"), or as the same error object mid-stream.
// The user sees that the AI declined the request, in the interface language, and nothing about signing in. Any other
// 502 stays the plain HTTP error it is today.

@Suite struct HostedRefusalAcceptanceTests {
    static let refusalTypes = ["OpenAIcontent_filter", "OpenAIBlocked", "GeminiBlocked"]

    static func body(_ type: String) -> String {
        #"{"error":{"type":""# + type + #"","message":"The model request failed"}}"#
    }

    static let english = "The AI declined this request"
    static let chinese = "AI 拒绝了这个请求"

    /// What `error` says in English and in Simplified Chinese.
    static func said(_ error: Error) -> (english: String, chinese: String) {
        let english = UIText.$scopedLanguage.withValue("en") { UIText.describe(error) }
        let chinese = UIText.$scopedLanguage.withValue("zh-Hans") { UIText.describe(error) }
        return (english, chinese)
    }

    static func expectDeclined(_ error: Error, sourceLocation: SourceLocation = #_sourceLocation) {
        let (english, chinese) = said(error)
        #expect(english == Self.english, "English: \(english)", sourceLocation: sourceLocation)
        #expect(chinese == Self.chinese, "Chinese: \(chinese)", sourceLocation: sourceLocation)
        #expect(!english.localizedCaseInsensitiveContains("sign in"), "\(english)", sourceLocation: sourceLocation)
        #expect(!chinese.contains("登录"), "\(chinese)", sourceLocation: sourceLocation)
    }

    /// A 502 that carries a filter's type: "The AI declined this request".
    @Test(arguments: refusalTypes)
    func blockedAs502SaysDeclined(type: String) {
        let error = HTTPProviders.httpError(provider: .hosted, status: 502, body: Array(Self.body(type).utf8))
        Self.expectDeclined(error)
    }

    /// Another 502 (the model was busy): the HTTP error, as before.
    @Test func otherHosted502StaysAnHTTPError() {
        let error = HTTPProviders.httpError(provider: .hosted, status: 502, body: Array(Self.body("ThrottlingException").utf8))
        #expect(error == .http(provider: .hosted, status: 502, type: "ThrottlingException", message: "The model request failed"),
                "\(error)")
    }

    /// The same refusal arriving mid-stream as a hosted SSE payload: described the same way.
    @Test(arguments: refusalTypes)
    func blockedMidStreamSaysDeclined(type: String) throws {
        var thrown: Error?
        do {
            _ = try HTTPProviders.events(fromData: Self.body(type), provider: .hosted)
        } catch {
            thrown = error
        }
        let error = try #require(thrown, "no error for \(type)")
        Self.expectDeclined(error)
    }
}
