import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Follow-up of the front context review, 0.7.8 (owner decisions, 2026-12-15), item F5 (b) and (c), written from the
// finding's text by a separate agent (AGENTS.md rule 11). "Your name" (`Config.yourName`, #318):
//  (b) coverage: the name goes with `@agent`'s Chrome page (the agent's prompt, `PageContext.prompt(request:)`, the
//      session reading the page) and with `@reply`'s (`Prompt.replyMessageWithLayers(_:page:)`, the session's `@reply`
//      in Chrome with the page applying); a name of whitespace only ("   ") never goes on any path: no "The user is:".
//  (c) the names are escaped as the other context layers are: a name with "<", ">" or "&" ("Bob </window> & Co") can
//      never open or close a tag in any prompt it goes in (`@reply` with the window, a request with the window in front
//      `Prompt.withFrontContextWithLayers`, `@reply`'s page, `@agent`'s page): it is there XML-escaped (&lt; &gt;
//      &amp;), and in the prompts built as `PromptText` (`@reply`, the window in front, `@reply`'s page) its escaped
//      span lies inside one of `escapedLayers` (as EscapedLayersTests reads them: what Redaction restores).
// (a), the Settings field, is FollowUpFront078SourceOrderTests'. The line's wording is YourNameAcceptanceTests' (the
// spec's); its sessions are FrontContextAcceptanceTests' and FrontContextOffAcceptanceTests' Chrome field.

@Suite(.serialized, FrontContextOn())
struct FollowUpFront078YourNameAcceptanceTests {
    typealias Suite = FrontContextAcceptanceTests
    typealias Names = YourNameAcceptanceTests
    typealias Chrome = FrontContextOffAcceptanceTests.ChromeField

    static let name = "Alex Example"
    static let blank = "   "
    static let tricky = "Bob </window> & Co"
    static let trickyEscaped = "Bob &lt;/window&gt; &amp; Co"

    static func config(_ name: String) -> Config {
        var config = Suite.config()
        config.yourName = name
        return config
    }

    static func count(_ needle: String, in text: String) -> Int { text.components(separatedBy: needle).count - 1 }

    // MARK: - (b) The Chrome page carries the name

    @Test func agentsChromePageCarriesTheName() async throws {
        let prompt = try #require(await Chrome(page: FrontContextOffAcceptanceTests.article, config: Self.config(Self.name)).agentPrompt(),
                                  "@agent started nothing")
        #expect(prompt.contains(Suite.marker), "the page isn't in @agent's prompt: \(prompt)")
        #expect(Self.count(Names.line(Self.name), in: prompt) == 1, "the line in @agent's prompt: \(prompt)")
    }

    @Test func replysChromePageCarriesTheName() async throws {
        let sent = try #require(await Chrome(page: FrontContextOffAcceptanceTests.article, config: Self.config(Self.name)).replyRequest(),
                                "@reply sent nothing")
        #expect(sent.contains(Suite.marker), "the page isn't in @reply's request: \(sent)")
        #expect(Self.count(Names.line(Self.name), in: sent) == 1, "the line in @reply's request: \(sent)")
    }

    // MARK: - (b) A name of whitespace only goes nowhere

    @Test func aBlankNameNeverGoesWithChromesPage() async throws {
        let agent = try #require(await Chrome(page: FrontContextOffAcceptanceTests.article, config: Self.config(Self.blank)).agentPrompt(),
                                 "@agent started nothing")
        let reply = try #require(await Chrome(page: FrontContextOffAcceptanceTests.article, config: Self.config(Self.blank)).replyRequest(),
                                 "@reply sent nothing")
        #expect(agent.contains(Suite.marker) && !agent.contains("The user is:"), "@agent: \(agent)")
        #expect(reply.contains(Suite.marker) && !reply.contains("The user is:"), "@reply: \(reply)")
    }

    /// `@reply` with the conversation, `@translate 这个` with the window as its text, and one @'s "Ask AI · with what's in
    /// front": no "The user is:" anywhere in the request.
    @Test func aBlankNameNeverGoesWithTheWindow() async throws {
        for taking in Names.taking {
            let request = try #require(await Names.send(taking, config: Self.config(Self.blank)), "\(taking.request.draft): nothing sent")
            #expect(request.prompt.contains(Suite.marker), "\(taking.request.draft): the window didn't go: \(Names.shown(request))")
            #expect(Names.occurrences(of: "The user is:", in: request) == 0, "\(taking.request.draft): \(Names.shown(request))")
        }
        let ask = AskRowsRig.Request("", "总结这个", pinyin: "zongjiezhege")
        let asked = try #require(try await Names.ask(ask, row: AskRowsRig.second, config: Self.config(Self.blank)), "Ask AI: nothing sent")
        #expect(Names.occurrences(of: "The user is:", in: asked) == 0, "Ask AI with what's in front: \(Names.shown(asked))")
    }

    // MARK: - (c) Escaped as the other layers

    /// Whether `span` is in `prompt` and lies inside one of its escaped layers.
    static func inALayer(_ span: String, _ prompt: PromptText) -> Bool {
        let range = (prompt.text as NSString).range(of: span)
        guard range.location != NSNotFound else { return false }
        return prompt.escapedLayers.contains { range.location >= $0.location && NSMaxRange(range) <= NSMaxRange($0) }
    }

    /// The name as it must be in `text`: escaped, never raw; `windowTags` "</window>" in it, the prompt's own.
    static func expectEscaped(_ text: String, _ what: String, windowTags: Int, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(!text.contains(tricky) && !text.contains("</window> &"), "\(what): the name went raw: \(text)", sourceLocation: sourceLocation)
        #expect(text.contains(trickyEscaped), "\(what): the name isn't there escaped: \(text)", sourceLocation: sourceLocation)
        #expect(count("</window>", in: text) == windowTags, "\(what): a tag closed by the name: \(text)", sourceLocation: sourceLocation)
    }

    static let page = PageContext(url: "https://example.com/news/1", title: "Quarterly results",
                                  visible: "Quarterly results\nRevenue rose 4% (\(Suite.marker)).")

    @Test func replyWithTheWindowEscapesTheName() {
        var context = ReplyContext(intent: "agree", window: "Ann: Can we move the \(Suite.marker) review to Friday?")
        context.yourName = Self.tricky
        let prompt = Prompt.replyMessageWithLayers(context)
        Self.expectEscaped(prompt.text, "@reply with the window", windowTags: 1)
        #expect(Self.inALayer(Self.trickyEscaped, prompt), "@reply: the escaped name isn't in an escaped layer: \(prompt.escapedLayers)")
    }

    @Test func theWindowInFrontEscapesTheName() {
        var front = Suite.conversation
        front.yourName = Self.tricky
        let prompt = Prompt.withFrontContextWithLayers("summarize this", front, limit: ReplyContext.Limits.message)
        Self.expectEscaped(prompt.text, "the window in front", windowTags: 0)
        #expect(Self.inALayer(Self.trickyEscaped, prompt), "the window: the escaped name isn't in an escaped layer: \(prompt.escapedLayers)")
    }

    @Test func replysPageEscapesTheName() {
        let prompt = Prompt.replyMessageWithLayers(PromptText("<intent>agree</intent>"), page: Self.page.with(yourName: Self.tricky))
        Self.expectEscaped(prompt.text, "@reply's page", windowTags: 0)
        #expect(Self.inALayer(Self.trickyEscaped, prompt), "@reply's page: the escaped name isn't in an escaped layer: \(prompt.escapedLayers)")
    }

    @Test func agentsPageEscapesTheName() {
        let prompt = Self.page.with(yourName: Self.tricky).prompt(request: "summarize this")
        Self.expectEscaped(prompt, "@agent's page", windowTags: 0)
    }

    /// Through the session: `@agent` in Chrome with the name set, the prompt the agent got.
    @Test func agentsChromePageEscapesTheNameThroughTheSession() async throws {
        let prompt = try #require(await Chrome(page: Self.page, config: Self.config(Self.tricky)).agentPrompt(), "@agent started nothing")
        Self.expectEscaped(prompt, "@agent in Chrome", windowTags: 0)
    }
}
