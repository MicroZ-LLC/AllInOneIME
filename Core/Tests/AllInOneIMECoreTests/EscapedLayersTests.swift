import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

struct EscapedLayersTests {
    private func converter(_ stub: StubAppleModel, word: String = "AT&T", session: ClaudeSessionManager? = nil) -> Converter {
        var settings = Config.default
        settings.provider = .apple
        if session != nil { settings.questionBackend = .claudeSession }
        settings.redaction = RedactionSettings(enabled: true, customWords: [word])
        let config = settings
        return Converter(loadConfig: { config }, appleModel: stub, claudeSession: session)
    }

    private func final(_ stream: AsyncThrowingStream<ConversionUpdate, Error>) async throws -> ConversionUpdate {
        var last: ConversionUpdate?
        for try await update in stream where update.isFinal { last = update }
        return try #require(last)
    }

    private func turn(_ answer: String, _ instruction: String) -> Refinement.Turn {
        .init(answer: ConversionResult(versions: [CandidateLine(answer)]), instruction: instruction)
    }

    @Test func replyHidesAnAmpersandConfiguredInFullWidth() async throws {
        let stub = StubAppleModel(answer: ["Call [ITEM_1].\n---\nYes.\n---\nNo."])
        let converter = converter(stub, word: "AT＆T")
        let prompt = Prompt.replyMessageWithLayers(ReplyContext(intent: "confirm", message: "Call AT&T"))
        let reply = try await final(converter.generate(.reply, input: prompt.text, escapedLayers: prompt.escapedLayers))
        let sent = try #require(stub.requests.first).prompt
        #expect(sent.contains("Call [ITEM_1]"))
        #expect(!sent.contains("AT&amp;T") && !sent.contains("AT&T"))
        #expect(reply.hidden == 1)
        #expect(reply.result.versions.first?.text == "Call AT&T.")
    }

    @Test func screenshotRestoresTheOriginalWhitespaceOfAHiddenPhrase() throws {
        let settings = RedactionSettings(enabled: true, customWords: ["AT&T Research"])
        var redaction = try #require(Redaction(settings))
        let prompt = Prompt.withScreenshotWithLayers("Read", "AT&T\nResearch")
        let sent = redaction.hide(prompt)
        #expect(sent.contains("[ITEM_1]") && !sent.contains("AT&amp;T"))
        #expect(redaction.restore("[ITEM_1]") == "AT&T\nResearch")
    }

    @Test func questionCacheDistinguishesAScreenshotFromItsLiteralCopy() async throws {
        let stub = StubAppleModel(answer: ["[ITEM_1]"])
        let converter = converter(stub)
        let prompt = Prompt.withScreenshotWithLayers("Read", "AT&T")
        let shot = try await final(converter.generate(.question, input: prompt.text, escapedLayers: prompt.escapedLayers))
        let raw = try await final(converter.generate(.question, input: prompt.text))
        let again = try await final(converter.generate(.question, input: prompt.text, escapedLayers: prompt.escapedLayers))
        #expect(shot.result.versions.first?.text == "AT&T")
        #expect(!raw.fromCache && raw.result.versions.first?.text == "AT&amp;T")
        #expect(again.fromCache && again.result == shot.result)
        #expect(stub.requests.count == 2)
    }

    @Test func questionCacheDistinguishesScreenshotsInFollowUps() async throws {
        let converter = converter(StubAppleModel(answer: ["[ITEM_1]"]))
        let conversation = QuestionConversation(web: .open, attachments: [1: .init(text: "AT&T", image: nil)])
        let shot = try await final(converter.generate(.question, input: "Hi", turns: [turn("Hello", "Read")], conversation: conversation))
        let literal = Prompt.withScreenshot("Read", "AT&T")
        let raw = try await final(converter.generate(.question, input: "Hi", turns: [turn("Hello", literal)]))
        #expect(shot.result.versions.first?.text == "AT&T")
        #expect(!raw.fromCache && raw.result.versions.first?.text == "AT&amp;T")
    }

    @Test func replyCacheDistinguishesEscapedAndLiteralMessages() async throws {
        let converter = converter(StubAppleModel(answer: ["Call [ITEM_1].\n---\nYes.\n---\nNo."]))
        let prompt = Prompt.replyMessageWithLayers(ReplyContext(intent: "confirm", message: "Call AT&T"))
        let reply = try await final(converter.generate(.reply, input: prompt.text, escapedLayers: prompt.escapedLayers))
        let raw = try await final(converter.generate(.reply, input: prompt.text))
        #expect(reply.result.versions.first?.text == "Call AT&T.")
        #expect(!raw.fromCache && raw.result.versions.first?.text == "Call AT&amp;T.")
    }

    @Test func cliReplayKeepsEachRoundsSpellingAfterSkippingAKnownRound() async throws {
        let root = TestScratch.temporary("escaped-layers-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let fake = FakeClaude()
        let session = ClaudeSessionManager(launcher: fake, store: ClaudeSessionStore(directory: root), userSettings: { nil })
        defer { session.stop() }
        let converter = converter(StubAppleModel(), session: session)
        var conversation = QuestionConversation()
        let first = converter.generate(.question, input: "Hi", conversation: conversation)
        try #require(await Timing.eventually { fake.last?.messages.count == 1 })
        let process = try #require(fake.last)
        process.started()
        process.messageStarted()
        process.text("Hello")
        process.done("Hello")
        _ = try await final(first)

        conversation.attachments[1] = .init(text: "AT&T", image: nil)
        let literal = Prompt.withScreenshot("Read", "AT&T")
        let turns = [turn("Hello", "Read"), turn("One", literal), turn("Two", "Compare")]
        let next = converter.generate(.question, input: "Hi", turns: turns, conversation: conversation)
        try #require(await Timing.eventually { fake.last?.messages.last?.contains("Compare") == true })
        let replay = try #require(fake.last?.messages.last)
        #expect(!replay.contains("Hello"))
        #expect(replay.contains(literal.replacingOccurrences(of: "AT&amp;T", with: "[ITEM_1]") + "\nAnswer: One"))
        #expect(replay.contains(literal.replacingOccurrences(of: "AT&amp;T", with: "[ITEM_2]") + "\nAnswer: Two"))
        let reply = "[ITEM_1] and [ITEM_2]"
        process.messageStarted()
        process.text(reply)
        process.done(reply)
        #expect(try await final(next).result.versions.first?.text == "AT&T and AT&amp;T")
    }
}
