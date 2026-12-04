import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for "front context for @" (0.7.7, owner 2026-12-03), written from the spec's acceptance points 1-12
// by a separate agent, without reading the implementation's own tests (AGENTS.md rule 11). Front context = the text of
// what is in front of the user (the window the field is in), read on request.
//
// Through a field's session (`FakeHost`), typed as the user types it: Chinese as pinyin (the stand-in engine knows the
// phrases), English with the input on English. The shell is a stand-in (`Shell`): `SessionServices.frontContext` is
// the seam the spec's "the composer asks the shell for the front context" goes through; the stand-in counts the asks
// and the reads, answers what the test says, and can hold its read until the test lets it go (a read that takes a
// while, as Chrome's tree does). The AI is a stand-in for the on-device model that keeps every request: what was sent
// is read back from it, not assumed. No network, no paid call, no real Accessibility.
//
// What the spec leaves open, read as narrowly as it allows:
//  A. "The chip" is a line of the panel's header (where the existing attachment chip shows: a screenshot's, a copied
//     message's), in the interface language (English here: `Config.uiLanguage`), worded as the spec's table words it:
//     "Slack: conversation, 3 messages", "Page: <title>", "Finder: 2 files", "<App>: window text, N lines", "Reading…".
//  B. "Asks the shell once": `SessionServices.frontContext` is called once for the draft, and its reader run once.
//  C. "The request goes as today" / "goes without context": the prompt the model gets is the one the same keys give in
//     a field where the page-context switch is off (the feature not there), or no request at all where today's rule
//     sends none (secure input, an app with No AI).
//  D. "The hint once": the notice saying nothing could be read is said once for the draft (one `say`: one notice timer
//     with it up), whatever is typed after; it speaks of a screenshot (the existing way, ⌃V).
//  E. "Fails as a screenshot's does": nothing is sent, the attachment goes, a notice says why, and the draft stays, no
//     sooner than the screenshot's timeout (`ScreenText.timeout`, the same rule) after the read started.
//  F. The redaction switch is `Config.redaction.enabled`; "the same redaction as typed text": an email address in the
//     window's text reaches the model as the placeholder an email typed in the request does ("[EMAIL_1]").

@Suite(.serialized)
struct FrontContextAcceptanceTests {
    typealias Suite = FrontContextAcceptanceTests

    // MARK: - Apps and texts

    static let editor = "com.example.editor"
    /// A chat app (`AppClass.chat`).
    static let slackApp = "com.tinyspeck.slackmacgap"
    /// An app set to No AI (`AppProfile.noAI`).
    static let bankApp = "com.example.bank"

    /// A word only the window's text has: a request is found to carry it by this.
    static let marker = "zorblatfrontword"

    /// The pinyin the stand-in engine composes, and its candidates (the first is what Space picks).
    static let pinyin: [String: [String]] = [
        "zhege": ["这个", "这各"],
        "zongjiezhege": ["总结这个"],
        "zhegezenmehui": ["这个怎么回"],
        "zhegezenmehuiweiwanyidian": ["这个怎么回，委婉一点"],
        "zhegeshishenmeyisi": ["这个是什么意思"],
        "jintiantianqizenmeyang": ["今天天气怎么样"],
        "mingtianxiawusandiantixingwokanzhege": ["明天下午3点提醒我看这个"],
        "jizhuzhege": ["记住这个"],
    ]

    /// What the shell reads, by the kind of app the spec names, and the chip the panel names it with.
    static let conversation = FrontContext(app: "Slack", source: .conversation(name: "design-review", messages: [
        "Ann: Can we move the \(marker) review to Friday?",
        "Bo: Friday works for me.",
        "Ann: Great, I will send the invite.",
    ]))
    static let page = FrontContext(app: "Safari", source: .page(PageContext(
        url: "https://example.com/news/1", title: "Quarterly results",
        visible: "Quarterly results\nRevenue rose 4% (\(marker)).")))
    static let files = FrontContext(app: "Finder", source: .files([
        FrontContext.File(name: "notes.txt", path: "/Users/someone/notes.txt", contents: "Buy milk \(marker)"),
        FrontContext.File(name: "photo.png", path: "/Users/someone/photo.png"),
    ]))
    static let window = FrontContext(app: "Notes", source: .window(title: "Groceries", lines: [
        "Eggs", "Bread \(marker)", "Coffee",
    ]))

    struct Kind: Sendable, CustomTestStringConvertible {
        var context: FrontContext
        var chip: String
        var testDescription: String { chip }
    }

    static let kinds: [Kind] = [
        Kind(context: conversation, chip: "Slack: conversation, 3 messages"),
        Kind(context: page, chip: "Page: Quarterly results"),
        Kind(context: files, chip: "Finder: 2 files"),
        Kind(context: window, chip: "Notes: window text, 4 lines"),
    ]

    static let reading = "Reading…"

    // MARK: - Stand-ins

    /// The on-device model (`Provider.apple`): keeps each request, answers it with one line.
    final class Model: AppleModelBackend, @unchecked Sendable {
        let availability = AppleModelAvailability.available
        let contextSize = 4096
        let supportedLanguages: Set<String> = ["de", "en", "es", "fr", "ja", "ko", "zh"]
        private let asked = Locked<[AppleModelRequest]>(initialState: [])

        var requests: [AppleModelRequest] { asked.withLock { $0 } }

        func respond(to request: AppleModelRequest) -> AsyncThrowingStream<AppleModelSnapshot, Error> {
            asked.withLock { $0.append(request) }
            return AsyncThrowingStream { continuation in
                continuation.yield(AppleModelSnapshot(text: "OK"))
                continuation.finish()
            }
        }
    }

    /// The shell's reader of the window in front (`SessionServices.frontContext`): each ask (the app it was asked for)
    /// and each read kept; a read answers `answer`, held (`held`) until the test lets it go (`letGo`).
    final class Shell: @unchecked Sendable {
        let answer: FrontContext?
        let held: Bool
        private let gate = DispatchSemaphore(value: 0)
        private let state = Locked<(asks: [String?], reads: Int)>(initialState: ([], 0))

        init(_ answer: FrontContext?, held: Bool = false) {
            (self.answer, self.held) = (answer, held)
        }

        var asks: Int { state.withLock { $0.asks.count } }
        var askedFor: [String?] { state.withLock { $0.asks } }
        var reads: Int { state.withLock { $0.reads } }

        /// The held reads go on (as many as `count`).
        func letGo(_ count: Int = 1) {
            for _ in 0..<count { gate.signal() }
        }

        func reader(for app: String?) -> (@Sendable () -> FrontContext?)? {
            state.withLock { $0.asks.append(app) }
            let (answer, held, gate, state) = (answer, held, gate, state)
            return {
                state.withLock { $0.reads += 1 }
                if held { gate.wait() }  // on the session's worker thread, never the test's
                return answer
            }
        }
    }

    /// A recognizer that reads the same lines in any image.
    struct Recognizer: TextRecognizer {
        func recognize(image: Data, languages: [String]) async throws -> [RecognizedLine] {
            [RecognizedLine(text: "Invoice 2291 due Friday", box: CGRect(x: 0.05, y: 0.2, width: 0.4, height: 0.03), confidence: 0.95)]
        }
    }

    /// Where `@note` saves: kept.
    final class Notes: NoteDestination, @unchecked Sendable {
        let saved = Locked<[String]>(initialState: [])
        var name: String { "Notes" }
        var leavesDevice: Bool { false }

        func save(_ draft: NoteDraft) async throws -> SavedNoteRef {
            saved.withLock { $0.append(draft.text) }
            return SavedNoteRef(id: nil, title: draft.text)
        }

        func check() async throws -> String { "" }
    }

    /// A custom `run` command (a program).
    static let shout = CustomCommand(name: "shout", type: .run, summary: "Upper case", argv: ["/usr/bin/tr", "a-z", "A-Z"])

    /// The settings: Chinese the main input language, then English; the AI on the device; the interface in English; an
    /// app with No AI; a custom program command.
    static func config(switchOn: Bool = true, redaction: Bool = false) -> Config {
        var config = Config.default
        config.uiLanguage = "en"
        config.setOrder([Language.chinese, .english])
        config.setOrder([OutputLanguage.english, .chinese])
        config.provider = .apple
        config.claudeInBackground = false
        config.commandTrigger = "@"
        config.appProfiles = [Suite.bankApp: AppProfile(noAI: true)]
        config.customCommands = [Suite.shout]
        config.agentPageContext = switchOn
        config.redaction.enabled = redaction
        return config
    }

    // MARK: - A field

    final class Field {
        let host: FakeHost
        let model: Model
        let shell: Shell
        let notes: Notes
        /// What reached outside the field but the AI and the window's reader: an agent, a terminal, a program, a reminder.
        let outside: Locked<[String]>
        /// Secure input on anywhere (the system's, `SessionServices.secureInputActive`).
        let secureInput: Locked<Bool>

        init(_ shell: Shell, config: Config = Suite.config(), app: String = Suite.editor, english: Bool = false,
             selected: String? = nil, recognizer: (any TextRecognizer)? = nil) {
            let engine = FakeEngine()
            engine.dictionary.merge(Suite.pinyin) { $1 }
            let (model, notes, outside, secureInput) = (Model(), Notes(), Locked<[String]>(initialState: []), Locked(initialState: false))
            (self.model, self.notes, self.outside, self.secureInput) = (model, notes, outside, secureInput)
            var services = SessionServices(converter: Converter(loadConfig: { config }, loadJargon: { _ in [] }, appleModel: model),
                                           loadSettings: { config })
            services.levelOne = { .engine(engine) }
            services.programInstalled = { _ in true }
            services.frontContext = { app in shell.reader(for: app) }
            services.secureInputActive = { secureInput.withLock { $0 } }
            if let recognizer { services.recognizeText = recognizer }
            services.noteDestination = { _ in notes }
            services.parseReminder = { ReminderParser(calendar: ReminderParser.localCalendar) { _ in [] }.parse($0, now: Date()) }
            services.addReminder = { _ in outside.withLock { $0.append("reminder") } }
            services.runProgram = { _, input in
                outside.withLock { $0.append("program") }
                return AsyncThrowingStream { continuation in
                    continuation.yield(ConversionUpdate(result: ConversionResult(versions: [CandidateLine(input.uppercased())]),
                                                        rawText: input.uppercased(), isFinal: true, elapsed: 0.1,
                                                        firstTokenLatency: nil, fromCache: false))
                    continuation.finish()
                }
            }
            services.startAgent = { _ in
                outside.withLock { $0.append("agent") }
                return "agent"
            }
            services.runInTerminal = { _, _ in outside.withLock { $0.append("terminal") } }
            services.page = { _ in nil }
            host = FakeHost(services: services)
            self.shell = shell
            host.app = app
            if let selected {
                host.document = selected
                host.selection = 0..<(selected as NSString).length
            }
            host.focus()
            if english { host.composer.setInputMode(.english) }
        }

        // MARK: Keys

        func type(_ text: String) { host.type(text) }
        func press(_ key: KeyEvent) { host.press(key) }

        /// Pinyin, then Space: its first candidate.
        func write(pinyin letters: String) {
            host.type(letters)
            host.press(FakeHost.space)
        }

        /// The magic key, a command's full name and Tab: "@name ", as the command list picks it.
        func pick(_ name: String) {
            host.type("@" + name)
            host.press(FakeHost.tab)
        }

        /// The answers of the session's work handed over until `condition` holds (false: not within `timeout` seconds).
        @discardableResult
        func settle(_ timeout: TimeInterval = 10, until condition: () -> Bool) -> Bool {
            host.settle(timeout: timeout, until: condition)
        }

        /// The answers of the session's work handed over for `seconds`, whatever comes.
        func wait(_ seconds: TimeInterval) { host.settle(timeout: seconds) { false } }

        /// ⏎, and the request that reached the AI for it (nil: none within `timeout` seconds).
        func returnSends(timeout: TimeInterval = 10) -> AppleModelRequest? {
            host.press(FakeHost.enter)
            settle(timeout) { !model.requests.isEmpty }
            return model.requests.first
        }

        // MARK: What it shows

        /// The panel's header now: the attachment chip's line among them.
        var header: [String] { host.panel?.header ?? [] }

        /// Every header line the panel has shown so far.
        var headersShown: [String] {
            host.outputs.flatMap { output -> [String] in
                if case let .panel(model?) = output { return model.header }
                return []
            }
        }

        /// The notices said so far (`InputSession.say`: a notice timer started, then the panel or the notice with it).
        var noticesSaid: [String] {
            var said: [String] = []
            let outputs = host.outputs
            for (index, output) in outputs.enumerated() {
                guard case .startTimer(.notice, _) = output, index + 1 < outputs.count else { continue }
                switch outputs[index + 1] {
                case let .panel(model?): said.append(model.detail ?? Suite.text(of: model))
                case let .notice(text): said.append(text)
                default: break
                }
            }
            return said
        }
    }

    /// All a panel says.
    static func text(of panel: PanelModel) -> String {
        let status: String
        switch panel.status {
        case .none: status = ""
        case let .loading(text), let .hint(text), let .error(text): status = text
        case let .list(text, items): status = ([text] + items).joined(separator: " ")
        }
        return (panel.header + panel.rows.flatMap { [$0.text, $0.comment] }
                + [status, panel.footer, panel.detail ?? "", panel.note ?? ""]).joined(separator: " ")
    }

    /// The prompt the same keys give where the page-context switch is off (the request as it goes without the feature).
    static func promptWithoutFeature(app: String = Suite.editor, english: Bool = false, _ keys: (Field) -> Void) -> String? {
        let field = Field(Shell(nil), config: Suite.config(switchOn: false), app: app, english: english)
        keys(field)
        return field.returnSends()?.prompt
    }

    // MARK: - 1. A pointer, no selection, no attachment: asked once, "Reading…", then the chip

    @Test(arguments: kinds)
    func point01_pointerAsksOnceShowsReadingThenTheChip(kind: Kind) throws {
        let field = Field(Shell(kind.context, held: true))
        defer { field.shell.letGo(4) }
        field.pick("question")
        field.write(pinyin: "zhegeshishenmeyisi")
        #expect(field.host.composer.draft == "@question 这个是什么意思", "\(field.host.composer.draft)")
        // Asked as soon as the request points at the window, before anything is sent.
        #expect(field.settle { field.shell.reads == 1 }, "the shell's reader never ran")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
        #expect(field.shell.askedFor == [Suite.editor], "\(field.shell.askedFor)")
        #expect(field.header.contains(Suite.reading), "while it is read: \(field.header)")
        #expect(field.model.requests.isEmpty, "something was sent before the action key")
        // Typing goes on while it is read (it never waits), and more pointer words don't ask again.
        field.write(pinyin: "zhege")
        #expect(field.host.composer.draft == "@question 这个是什么意思这个", "typing waited for the read: \(field.host.composer.draft)")
        #expect(field.shell.asks == 1, "asked again while it was read: \(field.shell.asks)")
        field.shell.letGo()
        #expect(field.settle { field.header.contains(kind.chip) }, "the chip: \(field.header)")
        #expect(!field.header.contains(Suite.reading), "\(field.header)")
        field.write(pinyin: "zhege")
        field.wait(0.2)
        #expect(field.shell.asks == 1 && field.shell.reads == 1, "asked \(field.shell.asks), read \(field.shell.reads)")
        #expect(field.header.contains(kind.chip), "\(field.header)")
    }

    /// The owner's own examples: one @ ("@ 总结这个") and an English command ("@translate this").
    @Test func point01_oneAtAndEnglishPointersAskOnce() {
        let oneAt = Field(Shell(Suite.window))
        oneAt.type("@")
        oneAt.write(pinyin: "zongjiezhege")
        #expect(oneAt.settle { oneAt.header.contains("Notes: window text, 4 lines") }, "one @: \(oneAt.header)")
        #expect(oneAt.shell.asks == 1, "one @: asked \(oneAt.shell.asks) times")

        let english = Field(Shell(Suite.page), english: true)
        english.pick("translate")
        english.type("this")
        #expect(english.settle { english.header.contains("Page: Quarterly results") }, "@translate this: \(english.header)")
        #expect(english.shell.asks == 1, "@translate this: asked \(english.shell.asks) times")
    }

    // MARK: - 2. No pointer: never asked

    @Test func point02_requestWithoutPointerNeverAsks() {
        let oneAt = Field(Shell(Suite.window))
        oneAt.type("@")
        oneAt.write(pinyin: "jintiantianqizenmeyang")
        #expect(oneAt.host.composer.draft == "@今天天气怎么样", "\(oneAt.host.composer.draft)")
        oneAt.wait(0.2)
        let sent = oneAt.returnSends()
        #expect(sent != nil, "the request wasn't sent")
        #expect(oneAt.shell.asks == 0 && oneAt.shell.reads == 0, "asked \(oneAt.shell.asks), read \(oneAt.shell.reads)")
        #expect(!oneAt.headersShown.contains(Suite.reading), "\(oneAt.headersShown)")

        let english = Field(Shell(Suite.window), english: true)
        english.pick("question")
        english.type("what is the capital of France")
        english.wait(0.2)
        #expect(english.returnSends() != nil, "the request wasn't sent")
        #expect(english.shell.asks == 0, "asked \(english.shell.asks) times")
    }

    // MARK: - 3. A selection or a ⌃V attachment: never asked

    @Test func point03_withSelectionNeverAsks() {
        let selected = "The board meets on Thursday."
        let command = Field(Shell(Suite.window), selected: selected)
        command.pick("question")
        command.write(pinyin: "zhegeshishenmeyisi")
        command.wait(0.2)
        let sent = command.returnSends()
        #expect(command.shell.asks == 0, "@question with a selection: asked \(command.shell.asks) times")
        #expect(sent?.prompt.contains(selected) == true, "the selection is what it's about: \(sent?.prompt ?? "nothing sent")")

        let oneAt = Field(Shell(Suite.window), selected: selected)
        oneAt.type("@")
        oneAt.write(pinyin: "zongjiezhege")
        oneAt.wait(0.2)
        _ = oneAt.returnSends()
        #expect(oneAt.shell.asks == 0, "one @ with a selection: asked \(oneAt.shell.asks) times")
    }

    @Test func point03_withPastedScreenshotNeverAsks() {
        let field = Field(Shell(Suite.window), recognizer: Recognizer())
        field.host.clipboard = .image(Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]))
        field.pick("question")
        field.press(FakeHost.controlV)
        #expect(field.settle { field.headersShown.contains { $0.contains("Screenshot") } && !field.header.isEmpty },
                "the screenshot wasn't attached: \(field.header)")
        #expect(field.settle { !field.host.composer.readingScreenshot }, "the screenshot was never read")
        field.write(pinyin: "zhegeshishenmeyisi")
        field.wait(0.2)
        let sent = field.returnSends()
        #expect(field.shell.asks == 0, "asked \(field.shell.asks) times")
        #expect(sent?.prompt.contains("Invoice 2291") == true, "the screenshot's text goes: \(sent?.prompt ?? "nothing sent")")
    }

    @Test func point03_withPastedTextInReplyNeverAsks() {
        let field = Field(Shell(Suite.conversation), app: Suite.slackApp)
        field.host.clipboard = .text("Are we still on for lunch tomorrow?")
        field.pick("reply")
        field.press(FakeHost.controlV)
        #expect(field.settle { field.header.contains { $0.contains("Copied message") } }, "not attached: \(field.header)")
        field.write(pinyin: "zhegezenmehui")
        field.wait(0.2)
        let sent = field.returnSends()
        #expect(field.shell.asks == 0, "asked \(field.shell.asks) times")
        #expect(sent?.prompt.contains("lunch tomorrow") == true, "the pasted message goes: \(sent?.prompt ?? "nothing sent")")
        #expect(sent?.prompt.contains(Suite.marker) == false, "the window went along with the pasted message")
    }

    /// "The first that exists wins; never two": the window attached, then a screenshot pasted: one attachment goes.
    @Test func point03_screenshotPastedAfterTheWindowNeverTwo() {
        let field = Field(Shell(Suite.window), recognizer: Recognizer())
        field.host.clipboard = .image(Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]))
        field.pick("question")
        field.write(pinyin: "zhegeshishenmeyisi")
        #expect(field.settle { field.header.contains("Notes: window text, 4 lines") }, "\(field.header)")
        field.press(FakeHost.controlV)
        #expect(field.settle { !field.host.composer.readingScreenshot }, "the screenshot was never read")
        let sent = field.returnSends()?.prompt ?? ""
        let both = sent.contains("Invoice 2291") && sent.contains(Suite.marker)
        #expect(!both, "the window and the screenshot both went: \(sent)")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
    }

    // MARK: - 4. Secure input, No AI, the switch off: never asked, no chip, as today

    /// Secure input comes on (another app's password field) while the command is written: the pointer typed then.
    @Test func point04_secureInputNeverAsks() {
        let keys: (Field) -> Void = { field in
            field.pick("question")
            field.secureInput.withLock { $0 = true }
            field.write(pinyin: "zhegeshishenmeyisi")
            field.wait(0.2)
        }
        let today = Field(Shell(nil), config: Suite.config(switchOn: false))
        keys(today)
        let todayDraft = today.host.composer.draft
        let todaySent = today.returnSends(timeout: 1)

        let field = Field(Shell(Suite.window))
        keys(field)
        #expect(field.host.composer.draft == "@question 这个是什么意思", "\(field.host.composer.draft)")
        #expect(field.host.composer.draft == todayDraft, "\(field.host.composer.draft) vs \(todayDraft)")
        let sent = field.returnSends(timeout: 1)
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "asked \(field.shell.asks), read \(field.shell.reads)")
        #expect(!field.headersShown.contains(Suite.reading) && !field.headersShown.contains { $0.hasPrefix("Notes:") },
                "a chip: \(field.headersShown)")
        #expect((sent == nil) == (todaySent == nil), "today: \(todaySent?.prompt ?? "nothing sent"); now: \(sent?.prompt ?? "nothing sent")")
        #expect(field.host.composer.draft == today.host.composer.draft, "\(field.host.composer.draft) vs \(today.host.composer.draft)")
    }

    @Test func point04_noAIAppNeverAsks() {
        let field = Field(Shell(Suite.window), app: Suite.bankApp)
        field.pick("question")
        field.write(pinyin: "zhegeshishenmeyisi")
        #expect(field.host.composer.draft == "@question 这个是什么意思", "\(field.host.composer.draft)")
        field.wait(0.2)
        let sent = field.returnSends(timeout: 1)
        #expect(field.shell.asks == 0, "asked \(field.shell.asks) times")
        #expect(!field.headersShown.contains(Suite.reading) && !field.headersShown.contains { $0.hasPrefix("Notes:") },
                "a chip: \(field.headersShown)")
        #expect(sent == nil, "sent from an app with No AI: \(sent?.prompt ?? "")")

        let oneAt = Field(Shell(Suite.window), app: Suite.bankApp)
        oneAt.type("@")
        oneAt.write(pinyin: "zongjiezhege")
        oneAt.wait(0.2)
        #expect(oneAt.shell.asks == 0, "one @: asked \(oneAt.shell.asks) times")
    }

    @Test func point04_switchOffNeverAsks() {
        let keys: (Field) -> Void = { field in
            field.pick("question")
            field.write(pinyin: "zhegeshishenmeyisi")
            field.wait(0.2)
        }
        let field = Field(Shell(Suite.window), config: Suite.config(switchOn: false))
        keys(field)
        let sent = field.returnSends()
        #expect(field.shell.asks == 0, "asked \(field.shell.asks) times")
        #expect(!field.headersShown.contains(Suite.reading) && !field.headersShown.contains { $0.hasPrefix("Notes:") },
                "a chip: \(field.headersShown)")
        #expect(sent != nil, "the request wasn't sent")
        #expect(sent?.prompt.contains(Suite.marker) == false, "\(sent?.prompt ?? "")")
        #expect(sent?.prompt.contains("这个是什么意思") == true, "\(sent?.prompt ?? "")")
    }

    // MARK: - 5. Taken off with the existing gesture, and it doesn't come back in the draft

    @Test func point05_removedChipDoesNotComeBack() {
        let field = Field(Shell(Suite.window))
        field.pick("question")
        field.write(pinyin: "zhege")
        #expect(field.settle { field.header.contains("Notes: window text, 4 lines") }, "\(field.header)")
        // ⌫ to nothing typed after the command, then ⌫ again: the existing gesture that removes an attachment.
        field.press(backspaceKey)
        field.press(backspaceKey)
        #expect(field.host.composer.draft == "@question ", "\(field.host.composer.draft)")
        field.press(backspaceKey)
        #expect(!field.header.contains("Notes: window text, 4 lines"), "not removed: \(field.header)")
        #expect(field.host.composer.draft == "@question ", "the gesture took the command: \(field.host.composer.draft)")
        // More pointer words in the same draft: not asked again, no chip.
        field.write(pinyin: "zhegeshishenmeyisi")
        field.write(pinyin: "zhege")
        field.wait(0.3)
        #expect(field.shell.asks == 1, "asked again: \(field.shell.asks)")
        #expect(!field.header.contains("Notes: window text, 4 lines") && !field.header.contains(Suite.reading), "\(field.header)")
        let sent = field.returnSends()
        #expect(sent != nil, "the request wasn't sent")
        #expect(sent?.prompt.contains(Suite.marker) == false, "the window went after it was taken off: \(sent?.prompt ?? "")")
    }

    // MARK: - 6. The action key during the read waits, then sends with the context

    @Test func point06_actionKeyWaitsForTheReadThenSendsWithIt() {
        let field = Field(Shell(Suite.conversation, held: true))
        defer { field.shell.letGo(2) }
        field.pick("question")
        field.write(pinyin: "zhegeshishenmeyisi")
        #expect(field.settle { field.shell.reads == 1 }, "not read")
        field.press(FakeHost.enter)
        field.wait(0.5)
        #expect(field.model.requests.isEmpty, "sent before the read ended: \(field.model.requests.map(\.prompt))")
        field.shell.letGo()
        #expect(field.settle { !field.model.requests.isEmpty }, "never sent once read")
        let prompt = field.model.requests.first?.prompt ?? ""
        #expect(prompt.contains(Suite.marker), "sent without the window's text: \(prompt)")
        #expect(prompt.contains("这个是什么意思"), "\(prompt)")
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
    }

    // MARK: - 7. Only the pointer: the text worked on; with more: context

    @Test func point07_onlyThePointerIsTheTextWorkedOn() {
        let field = Field(Shell(Suite.window))
        field.pick("translate")
        field.write(pinyin: "zhege")
        #expect(field.settle { field.header.contains("Notes: window text, 4 lines") }, "\(field.header)")
        let sent = field.returnSends()
        let prompt = sent?.prompt ?? ""
        #expect(prompt.contains("Bread \(Suite.marker)"), "the window's text isn't what is translated: \(prompt)")
        #expect(!prompt.contains("这个"), "the pointer itself was sent as the text: \(prompt)")
    }

    /// The spec's own example of a request that is only the pointer, through one @: "@ 总结这个" (summarize this). Whatever
    /// row ⏎ takes, the window's text is what the request is about.
    @Test func point07_summarizeThisThroughOneAtTakesTheWindow() {
        let field = Field(Shell(Suite.window))
        field.type("@")
        field.write(pinyin: "zongjiezhege")
        #expect(field.settle { field.header.contains("Notes: window text, 4 lines") }, "\(field.header)")
        let rows = field.host.panel?.rows.map { "\($0.text) | \($0.comment)" } ?? []
        let prompt = field.returnSends()?.prompt ?? ""
        #expect(prompt.contains("Bread \(Suite.marker)"), "the window's text isn't in the request: \(prompt); rows: \(rows)")
    }

    @Test func point07_moreThanThePointerTakesItAsContext() {
        let field = Field(Shell(Suite.conversation), app: Suite.slackApp)
        field.type("@")
        field.write(pinyin: "zhegezenmehuiweiwanyidian")
        #expect(field.host.composer.draft == "@这个怎么回，委婉一点", "\(field.host.composer.draft)")
        #expect(field.settle { field.header.contains("Slack: conversation, 3 messages") }, "\(field.header)")
        let sent = field.returnSends()
        let prompt = sent?.prompt ?? ""
        #expect(prompt.contains(Suite.marker), "the conversation isn't in the prompt: \(prompt)")
        #expect(prompt.contains("委婉一点"), "the request isn't in the prompt: \(prompt)")

        let question = Field(Shell(Suite.page), english: true)
        question.pick("question")
        question.type("what does this page say about revenue")
        #expect(question.settle { question.header.contains("Page: Quarterly results") }, "\(question.header)")
        let asked = question.returnSends()?.prompt ?? ""
        #expect(asked.contains(Suite.marker), "the page isn't in the prompt: \(asked)")
        #expect(asked.contains("what does this page say about revenue"), "the question isn't in the prompt: \(asked)")
    }

    // MARK: - 8. Nothing readable: no chip, the hint once, sent without context

    @Test(arguments: [nil, FrontContext(app: "WeChat", source: .window(title: nil, lines: []))])
    func point08_nothingReadableHintsOnceAndSendsWithout(answer: FrontContext?) {
        let keys: (Field) -> Void = { field in
            field.pick("translate")
            field.write(pinyin: "zhege")
        }
        let without = Suite.promptWithoutFeature(keys)
        let field = Field(Shell(answer))
        keys(field)
        #expect(field.settle { field.shell.reads == 1 }, "not read")
        field.wait(0.3)
        let hints = field.noticesSaid.filter { $0.lowercased().contains("screenshot") }
        #expect(hints.count == 1, "the hint: \(field.noticesSaid)")
        #expect(!field.header.contains(Suite.reading) && field.header.allSatisfy { !$0.contains("WeChat") && !$0.hasPrefix("Page:") },
                "a chip: \(field.header)")
        // More pointer words: not asked again, the hint not said again.
        field.write(pinyin: "zhege")
        field.wait(0.3)
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
        #expect(field.noticesSaid.filter { $0.lowercased().contains("screenshot") }.count == 1, "\(field.noticesSaid)")
        // Sent, the request as it goes without the feature.
        let again = Field(Shell(answer))
        keys(again)
        again.settle { again.shell.reads == 1 }
        again.wait(0.3)
        let sent = again.returnSends()?.prompt
        #expect(sent != nil, "the request wasn't sent")
        #expect(sent == without, "with nothing readable: \(sent ?? "nil"); without the feature: \(without ?? "nil")")
    }

    // MARK: - 9. The pointing rule

    /// Requests that point at what is in front, as users type them, in every shipped interface language and English.
    static let pointing: [(language: String, texts: [String])] = [
        ("en", ["summarize this", "How should I reply to this?", "translate the above", "what does this page say",
                "is what he said true", "Explain this."]),
        ("zh-Hans", ["总结这个", "这个怎么回", "上面说的是什么意思", "他说的对吗", "翻译这段", "这是什么"]),
        ("zh-Hant", ["總結這個", "這個怎麼回", "上面說的是什麼意思", "他說的對嗎", "翻譯這段"]),
        ("ja", ["これを要約して", "この内容を翻訳して", "上記を要約して", "これにどう返信する？"]),
        ("ko", ["이거 요약해줘", "이것을 번역해 주세요", "이 메시지에 답장해줘", "위 내용 요약해줘"]),
        ("de", ["Fasse das hier zusammen", "Übersetze diese Nachricht", "Was bedeutet dieser Text?", "Fasse den Text oben zusammen"]),
        ("es", ["Resume esto", "Traduce este mensaje", "¿Qué significa eso?", "Resume lo de arriba", "Resume este texto"]),
        ("fr", ["Résume ceci", "Traduis ce message", "Que veut dire cela ?", "Résume ça", "Résume le texte ci-dessus",
                "Résume cet article"]),
        ("pt-BR", ["Resuma isto", "Traduza esta mensagem", "O que significa isso?", "Resuma o texto acima", "Resuma este texto"]),
    ]

    @Test func point09_pointerWordsOfEveryShippedLanguageAndEnglishPoint() {
        for (language, texts) in Suite.pointing {
            for text in texts {
                #expect(FrontPointer.points(at: text), "\(language): \(text.debugDescription) doesn't point")
            }
        }
    }

    /// The same letters inside other words, where the language writes words apart: no pointer.
    static let notPointing: [(language: String, texts: [String])] = [
        ("en", ["thistle", "a thistle in the garden", "the theses were long", "aboveboard deal", "what's the weather today",
                "translate hello world"]),
        ("de", ["Diesel ist teuer", "obendrein kam er zu spät"]),
        ("es", ["Estoy cansado", "el resto del día", "un queso y un peso"]),
        ("fr", ["une recette de cuisine", "la cassette est vieille", "une cigarette"]),
        ("pt-BR", ["já tinha visto", "uma história longa", "o compromisso"]),
        ("zh-Hans", ["今天天气怎么样", "帮我写一封邮件"]),
    ]

    @Test func point09_sameLettersInsideOtherWordsDoNotPoint() {
        for (language, texts) in Suite.notPointing {
            for text in texts {
                #expect(!FrontPointer.points(at: text), "\(language): \(text.debugDescription) points")
            }
        }
    }

    // MARK: - 10. Non-AI commands and @agent never ask

    @Test func point10_nonAICommandsAndAgentNeverAsk() {
        // `@note` and `@reminder`, typed in Chinese.
        for (command, letters) in [("note", "jizhuzhege"), ("reminder", "mingtianxiawusandiantixingwokanzhege")] {
            let field = Field(Shell(Suite.window))
            field.pick(command)
            field.write(pinyin: letters)
            #expect(field.host.composer.draft.hasPrefix("@\(command) ") && field.host.composer.draft.contains("这个"),
                    "\(field.host.composer.draft)")
            field.wait(0.2)
            field.press(FakeHost.enter)
            field.wait(0.3)
            #expect(field.shell.asks == 0, "@\(command): asked \(field.shell.asks) times")
            #expect(!field.headersShown.contains(Suite.reading), "@\(command): \(field.headersShown)")
        }
        // `@agent` and a program, typed in English.
        for command in ["agent", Suite.shout.name] {
            let field = Field(Shell(Suite.window), english: true)
            field.pick(command)
            field.type("summarize this page")
            #expect(field.host.composer.draft == "@\(command) summarize this page", "\(field.host.composer.draft)")
            field.wait(0.2)
            field.press(FakeHost.enter)
            field.wait(0.3)
            #expect(field.shell.asks == 0, "@\(command): asked \(field.shell.asks) times")
            #expect(!field.headersShown.contains(Suite.reading), "@\(command): \(field.headersShown)")
        }
    }

    // MARK: - 12. Redaction on: the context goes through the same redaction as typed text

    static let secretWindow = FrontContext(app: "Mail", source: .window(title: "Invoice", lines: [
        "Please write to jane.doe@example.com about the \(marker) invoice.",
    ]))

    @Test func point12_redactionHidesTheContextAsTypedText() {
        // Typed: how the switch hides an email in what the user typed.
        let typed = Field(Shell(nil), config: Suite.config(redaction: true), english: true)
        typed.pick("question")
        typed.type("who is jane.doe@example.com")
        let typedPrompt = typed.returnSends()?.prompt ?? ""
        #expect(!typedPrompt.contains("jane.doe@example.com") && typedPrompt.contains("[EMAIL_1]"), "typed: \(typedPrompt)")

        // The window's text: as the text worked on, and as context.
        let worked = Field(Shell(Suite.secretWindow), config: Suite.config(redaction: true))
        worked.pick("translate")
        worked.write(pinyin: "zhege")
        #expect(worked.settle { worked.header.contains { $0.hasPrefix("Mail:") } }, "\(worked.header)")
        let workedPrompt = worked.returnSends()?.prompt ?? ""
        #expect(workedPrompt.contains(Suite.marker), "the window's text wasn't sent: \(workedPrompt)")
        #expect(!workedPrompt.contains("jane.doe@example.com"), "@translate 这个: the email went: \(workedPrompt)")
        #expect(workedPrompt.contains("[EMAIL_1]"), "@translate 这个: \(workedPrompt)")

        let context = Field(Shell(Suite.secretWindow), config: Suite.config(redaction: true), english: true)
        context.pick("question")
        context.type("what should I answer to this")
        #expect(context.settle { context.header.contains { $0.hasPrefix("Mail:") } }, "\(context.header)")
        let contextPrompt = context.returnSends()?.prompt ?? ""
        #expect(contextPrompt.contains(Suite.marker), "the window's text wasn't sent: \(contextPrompt)")
        #expect(!contextPrompt.contains("jane.doe@example.com"), "@question: the email went: \(contextPrompt)")
        #expect(contextPrompt.contains("[EMAIL_1]"), "@question: \(contextPrompt)")

        let reply = Field(Shell(Suite.secretWindow), config: Suite.config(redaction: true), app: Suite.slackApp)
        reply.pick("reply")
        reply.write(pinyin: "zhegezenmehui")
        #expect(reply.settle { reply.header.contains { $0.hasPrefix("Mail:") } }, "\(reply.header)")
        let replyPrompt = reply.returnSends()?.prompt ?? ""
        #expect(replyPrompt.contains(Suite.marker), "the window's text wasn't sent: \(replyPrompt)")
        #expect(!replyPrompt.contains("jane.doe@example.com"), "@reply: the email went: \(replyPrompt)")
    }
}

// MARK: - 6. The read that doesn't end: fails as a screenshot's does

/// A suite of its own: it waits out the screenshot's timeout (`ScreenText.timeout`, 20 s), alongside the others.
@Suite
struct FrontContextTimeoutAcceptanceTests {
    typealias Suite = FrontContextAcceptanceTests

    @Test func point06_readPastTheTimeoutFailsAsAScreenshotDoes() {
        let field = Suite.Field(Suite.Shell(Suite.window, held: true))
        defer { field.shell.letGo(2) }
        field.pick("translate")
        field.write(pinyin: "zhege")
        let started = Date()
        #expect(field.settle { field.shell.reads == 1 }, "not read")
        field.press(FakeHost.enter)
        let draft = field.host.composer.draft
        let saidBefore = field.noticesSaid.count
        // Still waiting a little before the timeout.
        field.wait(max(0, ScreenText.timeout - 2 - Date().timeIntervalSince(started)))
        #expect(field.model.requests.isEmpty, "sent while the read went on")
        #expect(field.host.composer.draft == draft, "\(field.host.composer.draft)")
        // After it: nothing sent, the attachment gone, a notice, the draft kept.
        let failed = field.settle(ScreenText.timeout + 10) {
            !field.header.contains(Suite.reading) && field.noticesSaid.count > saidBefore
                && field.noticesSaid.last.map { !$0.contains(Suite.reading) } == true
        }
        let elapsed = Date().timeIntervalSince(started)
        #expect(failed, "never failed: \(field.header), \(field.noticesSaid)")
        #expect(elapsed >= ScreenText.timeout - 1, "failed after \(elapsed) s")
        field.wait(0.3)
        #expect(field.model.requests.isEmpty, "sent after the timeout: \(field.model.requests.map(\.prompt))")
        #expect(field.host.composer.draft == draft, "the draft: \(field.host.composer.draft)")
        #expect(!field.header.contains { $0.hasPrefix("Notes:") }, "\(field.header)")
    }
}
