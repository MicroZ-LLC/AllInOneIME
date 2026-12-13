import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for rules of 0.7.8 that no test held (the test-quality review of release-0.7.8: each rule below was
// broken in the code and every test still passed). Written by a separate agent from the rules as the review states them,
// not from the implementation's tests (AGENTS.md rule 11). Each test goes through the field's session (`FakeHost`) where
// the rule is the session's, or the composer where the rule is the conversation's own keys; the stand-ins are the
// acceptance suites' (`FrontContextAcceptanceTests`' field and shell, `QCStubProtocol`'s Claude API endpoint).
//  1. Secure input refuses every round of a conversation, not only the first: a later round sends nothing.
//  2. With the privacy switch (`agentPageContext`) off, `@agent` and `@reply` in Chrome never read the page.
//  3. A custom redaction word inside text the request escapes (a selection `@reply` answers: "AT&T" is "AT&amp;T" in
//     its XML) comes back as the user wrote it in what is inserted.
//  5. Ask AI with what's in front, on Finder's files: the row names the files and that their text goes too.
//  6. Part of a message selected with the mouse, ⇧⏎ inserts that part (typed out where results are typed).
//  7. ⌘V in a conversation pastes on its line in every app, those that paste on ⌘V themselves too (Terminal, Notes).
//  8. A conversation too long for the model's context goes fitted (round 1 and the latest kept), and the panel says
//     the earlier rounds were shortened.
@Suite(.serialized, FrontContextOn())
struct Review078GapsAcceptanceTests {
    typealias Suite = FrontContextAcceptanceTests
    typealias Field = FrontContextAcceptanceTests.Field
    typealias Shell = FrontContextAcceptanceTests.Shell

    private static let shiftReturn = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .shift)
    private static let commandV = KeyEvent(keyCode: 0x09, characters: "v", charactersIgnoringModifiers: "v", modifiers: .command)
    private static let left = KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}")

    /// Everything a panel shows, as one text.
    private static func shown(_ panel: PanelModel?) -> String { panel.map(Suite.text(of:)) ?? "" }

    // MARK: - 1. Secure input and a conversation's later round

    /// An `@question` answered with secure input off; then secure input comes on (a password field elsewhere, the lock
    /// screen) and the next question is typed and sent: nothing reaches the AI, and the panel says why.
    @Test func r1_secureInputRefusesALaterRoundOfAConversation() async throws {
        let field = Field(Shell(nil), english: true, reader: false)
        field.pick("question")
        field.type("capital of france")
        field.press(FakeHost.enter)
        let answered = await field.settle { field.model.requests.count == 1 && field.host.composer.isQuestionChat
            && field.host.composer.phase == .choosing }
        try #require(answered, "round 1 wasn't answered: \(field.model.requests.count) requests, \(field.host.composer.phase)")
        field.secureInput.withLock { $0 = true }
        field.type("and of spain")
        try #require(field.host.composer.refineText == "and of spain", "the next question wasn't typed: \(field.host.composer.refineText)")
        field.press(FakeHost.enter)
        await field.wait(0.8)
        #expect(field.model.requests.count == 1, "a later round went to the AI during secure input: \(field.model.requests.map(\.prompt))")
        #expect(Self.shown(field.host.panel).contains("Secure input is on"), "no word of secure input: \(Self.shown(field.host.panel))")
    }

    // MARK: - 2. The privacy switch off: no Chrome page for @agent and @reply

    typealias ChromeField = FrontContextOffAcceptanceTests.ChromeField

    @Test func r2_agentInChromeTakesNoPageWithThePrivacySwitchOff() async {
        let field = ChromeField(page: FrontContextOffAcceptanceTests.article, config: Suite.config(switchOn: false))
        let prompt = await field.agentPrompt()
        #expect(prompt?.contains("summarize this") == true, "@agent wasn't started: \(prompt ?? "nil")")
        #expect(prompt?.contains(Suite.marker) == false, "the page went with @agent: \(prompt ?? "nil")")
        #expect(field.pageReads.withLock { $0 } == 0, "the page was read \(field.pageReads.withLock { $0 }) times")
    }

    @Test func r2_replyInChromeTakesNoPageWithThePrivacySwitchOff() async {
        let field = ChromeField(page: FrontContextOffAcceptanceTests.article, config: Suite.config(switchOn: false))
        let sent = await field.replyRequest()
        #expect(sent?.contains("agree") == true, "@reply wasn't sent: \(sent ?? "nil")")
        #expect(sent?.contains(Suite.marker) == false, "the page went with @reply: \(sent ?? "nil")")
        #expect(field.pageReads.withLock { $0 } == 0, "the page was read \(field.pageReads.withLock { $0 }) times")
    }

    // MARK: - 3. A custom redaction word in escaped text, through the session

    /// "Call AT&T" selected, "AT&T" a custom word to hide: `@reply confirm` sends neither form of it, and the reply picked
    /// goes in after the message with "AT&T" as written (not "AT&amp;T", the form the request's XML has it in).
    @Test func r3_aCustomWordInTheSelectionComesBackAsWrittenInTheReply() async throws {
        try await withInterfaceLanguage("en") {
            var config = Suite.config()
            config.redaction = RedactionSettings(enabled: true, customWords: ["AT&T"])
            let settings = config
            let model = StubAppleModel(answer: ["Sure, calling [ITEM_1] now.\n---\nWill reach [ITEM_1].\n---\nOn it with [ITEM_1]."])
            var services = SessionServices(converter: Converter(loadConfig: { settings }, loadJargon: { _ in [] }, appleModel: model),
                                           loadSettings: { settings })
            services.levelOne = { .engine(FakeEngine()) }
            services.page = { _ in nil }
            let host = FakeHost(services: services)
            host.document = "Call AT&T"
            host.selection = 0..<9
            host.focus()
            host.composer.setInputMode(.english)
            host.type("@reply")
            host.press(FakeHost.tab)
            host.type("confirm")
            try #require(host.composer.draftCommand == .reply, "\(host.composer.draft)")
            host.press(FakeHost.enter)
            let answered = host.settle { !model.requests.isEmpty && host.composer.phase == .choosing
                && host.panel?.rows.contains { $0.text.hasPrefix("Sure") } == true }
            try #require(answered, "no reply: \(Self.shown(host.panel))")
            let prompt = try #require(model.requests.first?.prompt)
            #expect(!prompt.contains("AT&T") && !prompt.contains("AT&amp;T"), "the custom word went to the AI: \(prompt)")
            host.press(FakeHost.enter)
            #expect(host.document == "Call AT&T\nSure, calling AT&T now.", "inserted: \(host.document)")
        }
    }

    // MARK: - 5. Finder's files: their text goes too, and the row says so

    static let finderFiles = FrontContext(app: "Finder", source: .files([
        FrontContext.File(name: "a.txt", path: "/Users/someone/a.txt", contents: "hello"),
        FrontContext.File(name: "b.png", path: "/Users/someone/b.png"),
    ]))

    struct Words: Sendable, CustomTestStringConvertible {
        var language: String
        var row: String
        var comment: String
        var testDescription: String { language }
    }

    static let words: [Words] = [
        Words(language: "en", row: "Ask AI · with what's in front", comment: "Finder: 2 files · The text of 1 file goes too"),
        Words(language: "zh-Hans", row: "问 AI · 带上眼前的内容", comment: "Finder：2 个文件 · 1 个文件的内容也会发送"),
    ]

    /// `@question 上面说的是什么意思` in front of two files selected in Finder, one with text: once read, the second ask row's
    /// words are the chip and the note that the file's text goes too, exactly, in the interface language.
    @Test(arguments: words)
    func r5_finderFilesRowSaysTheirTextGoesToo(words: Words) async throws {
        var config = Suite.config()
        config.uiLanguage = words.language
        let field = Field(Shell(Self.finderFiles), config: config)
        field.pick("question")
        field.write(pinyin: "shangmianshuodeshishenmeyisi")
        func comment() -> String? { field.host.panel?.rows.first { $0.text == words.row }?.comment }
        try #require(comment() != nil, "no \"\(words.row)\" row: \(Self.shown(field.host.panel))")
        let read = await field.settle { field.shell.reads == 1 && comment()?.hasPrefix("Finder") == true }
        try #require(read, "the files weren't read: \(Self.shown(field.host.panel))")
        #expect(comment() == words.comment, "the row says: \(comment() ?? "nil")")
    }

    // MARK: - 6 and 7. The conversation's keys (the composer)

    private static func type(_ text: String, in composer: Composer) {
        for character in text { _ = composer.handleKeyDown(character == " " ? spaceKey : k(String(character))) }
    }

    /// An `@question` answered "First line\nSecond line", its line empty.
    private static func chat() -> Composer {
        let composer = Composer(engine: FakeEngine(), actionKey: .enter)
        composer.setInputMode(.english)
        _ = composer.handleKeyDown(FakeHost.at)
        type("question", in: composer)
        _ = composer.handleKeyDown(FakeHost.tab)
        type("made up", in: composer)
        let id = composer.handleKeyDown(enterKey).effects.compactMap { effect -> Int? in
            if case let .startCommand(_, _, id) = effect { return id }
            return nil
        }.first ?? 0
        _ = composer.receive(ConversionResult(versions: [CandidateLine("First line\nSecond line", isComplete: true)]), isFinal: true, id: id)
        return composer
    }

    private static func answerRow(_ composer: Composer) -> Int? {
        PanelPresenter(config: .default, language: "en", terms: .mac).model(for: composer).rows.firstIndex { $0.text.contains("First line") }
    }

    /// "First" dragged over in the answer, then ⇧⏎: "First" goes in, not the whole answer; where the app's results are typed
    /// out (`typesResults`), it is typed out.
    @Test(arguments: [false, true])
    func r6_partOfAMessageSelectedInsertsOnlyThatPart(typesResults: Bool) throws {
        let composer = Self.chat()
        composer.typesResults = typesResults
        try #require(composer.isQuestionChat && composer.phase == .choosing)
        let row = try #require(Self.answerRow(composer))
        _ = composer.selectChatText(row: row, range: 0..<5, text: "First")
        try #require(composer.chatSelection == "First")
        let insert = composer.handleKeyDown(Self.shiftReturn)
        #expect(insert.handled)
        if typesResults {
            #expect(insert.effects.contains(.typeOut("First")), "\(insert.effects)")
        } else {
            #expect(insert.effects.contains(.commit("First")), "\(insert.effects)")
        }
        #expect(!insert.effects.contains(.commit("First line\nSecond line")) && !insert.effects.contains(.typeOut("First line\nSecond line")),
                "the whole answer went in: \(insert.effects)")
    }

    /// In an app that pastes on ⌘V itself (`pastesIntoDraft` false: Terminal, Notes), ⌘V in a conversation still pastes
    /// on its line, at the caret.
    @Test func r7_commandVPastesOnTheConversationsLineInAnAppThatPastesItself() throws {
        let composer = Self.chat()
        composer.pastesIntoDraft = false
        Self.type("ab", in: composer)
        _ = composer.handleKeyDown(Self.left)
        try #require(composer.refineText == "ab" && composer.refineCaret == 1)
        let paste = composer.handleKeyDown(Self.commandV)
        #expect(paste.handled, "⌘V wasn't taken")
        let id = paste.effects.compactMap { effect -> Int? in
            if case let .readClipboard(id) = effect { return id }
            return nil
        }.first
        let read = try #require(id, "the clipboard wasn't read: \(paste.effects)")
        _ = composer.pasted("X", id: read)
        #expect(composer.refineText == "aXb" && composer.isQuestionChat, "the line: \(composer.refineText)")
    }

    // MARK: - 8. A long conversation fitted to the model's context

    /// Sixty rounds of long answers from a model whose context the code doesn't know (`QuestionChat.defaultContextSize`):
    /// the last request keeps round 1 and the latest question, leaves rounds out between them, and the panel says the
    /// earlier rounds were shortened.
    @Test func r8_aLongConversationIsFittedAndThePanelSaysSo() async throws {
        try await withInterfaceLanguage("en") {
            let stub = "fit-\(UUID().uuidString.lowercased()).test"
            var config = Suite.config()
            config.provider = .anthropic
            config.anthropic = ProviderSettings(model: "test-model", baseURL: "https://\(stub)")
            config.rememberQuestions = false
            let settings = config
            let converter = Converter(client: BedrockClient(session: QCStubProtocol.session()), loadConfig: { settings },
                                      loadCredentials: { _ in throw CocoaError(.userCancelled) },
                                      loadKey: { _, _ in "sk-test" }, loadJargon: { _ in [] })
            var services = SessionServices(converter: converter, loadSettings: { settings })
            services.levelOne = { .engine(FakeEngine()) }
            services.page = { _ in nil }
            let host = FakeHost(services: services)
            host.focus()
            host.composer.setInputMode(.english)
            let rounds = 60
            let body = String(repeating: "This answer goes on at length about the question. ", count: 48)
            for round in 1...rounds { QCStubProtocol.enqueue(stub, .answer("Answer \(round). " + body)) }
            host.type("@question")
            host.press(FakeHost.tab)
            host.type("round 1 please")
            host.press(FakeHost.enter)
            for round in 1...rounds {
                if round > 1 {
                    host.type("round \(round) please")
                    host.press(FakeHost.enter)
                }
                let answered = host.settle(timeout: 30) {
                    QCStubProtocol.bodies(stub).count == round && host.composer.phase == .choosing && host.composer.isQuestionChat
                }
                try #require(answered, "round \(round) wasn't answered: \(QCStubProtocol.bodies(stub).count) sent, \(host.composer.phase)")
            }
            let last = try QCSent(try #require(QCStubProtocol.bodies(stub).last))
            let users = last.messages.filter { $0.role == "user" }.map(\.text)
            #expect(users.first?.contains("round 1 please") == true, "round 1 isn't first: \(users.first ?? "none")")
            #expect(users.last?.contains("round \(rounds) please") == true, "the latest question isn't last: \(users.last ?? "none")")
            #expect(users.count < rounds, "every round went: \(users.count) questions")
            // Left out between round 1 and the latest that fit: the rounds after round 1 first.
            #expect(!users.contains { $0.contains("round 2 please") }, "round 2 went: \(users.count) questions")
            #expect(host.panel?.detail?.contains("earlier rounds shortened") == true, "the panel's detail: \(host.panel?.detail ?? "nil")")
        }
    }
}
