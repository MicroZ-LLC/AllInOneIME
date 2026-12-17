import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for "front context for @" (0.7.7, owner 2026-12-03), written from the spec's acceptance points 1-12
// and its Revisions 2-6 (2026-12-04) by a separate agent, without reading the implementation's own tests (AGENTS.md rule
// 11). Front context = the text of what is in front of the user (the window the field is in), read on request. Point 9
// and Revisions 4-6's rule (the pointing rule alone) are in FrontPointerAcceptanceTests.swift; points 13-18 (the
// window following the text as it is typed) in FrontContextFollowsTextAcceptanceTests.swift, points 19-23 and
// Revision 5's held action key in FrontContextRevision5AcceptanceTests.swift, and points 24-27 in
// FrontContextRevision6AcceptanceTests.swift, with this suite's stand-ins.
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
//
// Revision 10 (0.7.8) changed One @ and `@question`: no chip in the header there, two rows instead ("Ask AI" and "Ask AI
// · with what's in front"), the window read on the device after a typing pause whatever the words, the words choosing
// only which row is first, one key. The tests of those two surfaces here were rewritten to it (FrontContextAskRowsRig.swift
// says how the rows are read: R1-R9); `@translate`, `@improve`, `@reply` and prompt commands keep revisions 1-7 and
// their tests as they were. Revision 10's own points: FrontContextAskRows*AcceptanceTests.swift.

@Suite(.serialized, FrontContextOn())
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
        "shangmianshuodeshishenmeyisi": ["上面说的是什么意思"],
        "shangmiandefanchengriyu": ["上面的，翻成日语"],
        "jintiantianqizenmeyang": ["今天天气怎么样"],
        "mingtianxiawusandiantixingwokanzhege": ["明天下午3点提醒我看这个"],
        "jizhuzhege": ["记住这个"],
        "zhegezenmemai": ["这个怎么卖"],
        "wohenxihuanzhege": ["我很喜欢这个"],
        "bazhegefanchengriyu": ["把这个翻成日语"],
        "shuzaizhuozishangmian": ["书在桌子上面"],
        "xuyaosangeyueyishang": ["需要三个月以上"],
        "zongjieshangmian": ["总结上面"],
        "tashuode": ["他说的"],
        "zongjietashuode": ["总结他说的"],
        "zongjieyixiazhege": ["总结一下这个"],
        "zhegewojuedebuxing": ["这个，我觉得不行"],
        "zhegezhengshiyidian": ["这个，正式一点"],
        // The bare 下 (FrontPointerXiaAcceptanceTests.swift).
        "zongjiexiazhege": ["总结下这个"],
        "fangxiazhege": ["放下这个"],
        "zhegefanyixia": ["这个翻译下"],
        "fanyixiazhege": ["翻译下这个"],
        // Who does it (FrontPointerWhoDoesItAcceptanceTests.swift).
        "wokanxiazhege": ["我看下这个"],
        "zhegewokanxia": ["这个我看下"],
        "zhegebangwozongjiexia": ["这个帮我总结下"],
        // The two ask rows (FrontContextAskRows*AcceptanceTests.swift): the owner's "@ 总结下".
        "zongjiexia": ["总结下"],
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

    /// The ceiling of a wait for what should come (a chip, a request): it ends as soon as that has come, so only a
    /// failure waits it out, and a busy CI runner may take seconds over milliseconds of work. A wait for what shouldn't
    /// come (nothing sent, never asked) keeps its own short one.
    static let patience: TimeInterval = 30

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

        /// `reader` false: the shell has no reader of the window (`SessionServices.frontContext` as a session has it
        /// unset), a platform with none.
        init(_ shell: Shell, config: Config = Suite.config(), app: String = Suite.editor, english: Bool = false,
             selected: String? = nil, recognizer: (any TextRecognizer)? = nil, history: QuestionHistory = QuestionHistory(),
             reader: Bool = true, field: (FakeHost) -> Void = { _ in }) {
            let engine = FakeEngine()
            engine.dictionary.merge(Suite.pinyin) { $1 }
            let (model, notes, outside, secureInput) = (Model(), Notes(), Locked<[String]>(initialState: []), Locked(initialState: false))
            (self.model, self.notes, self.outside, self.secureInput) = (model, notes, outside, secureInput)
            var services = SessionServices(converter: Converter(loadConfig: { config }, loadJargon: { _ in [] }, appleModel: model),
                                           loadSettings: { config })
            services.levelOne = { .engine(engine) }
            services.programInstalled = { _ in true }
            if reader { services.frontContext = { app in shell.reader(for: app) } }
            services.loadQuestionHistory = { history }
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
            field(host)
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
        /// Waited for suspended, never blocking a thread (`FakeHost.settle` blocks its own): the session's work runs on
        /// the concurrency pool, and a test blocked on one of its threads leaves that work one fewer. On Linux the pool
        /// has a thread per core and adds one a second when they all wait: on CI's 4 cores, with 16 tests at once, the
        /// tests waiting held them all, and milliseconds of work came after their ceilings.
        @discardableResult
        func settle(_ timeout: TimeInterval = Suite.patience, until condition: () -> Bool) async -> Bool {
            let deadline = Date().addingTimeInterval(timeout)
            while true {
                if host.settle(timeout: 0, until: condition) { return true }  // what came handed over, then asked
                if Date() >= deadline { return false }
                do {
                    try await Task.sleep(nanoseconds: 10_000_000)
                } catch {
                    return host.settle(timeout: 0, until: condition)
                }
            }
        }

        /// The answers of the session's work handed over for `seconds`, whatever comes.
        func wait(_ seconds: TimeInterval) async { await settle(seconds) { false } }

        /// ⏎, and the request that reached the AI for it (nil: none within `timeout` seconds).
        func returnSends(timeout: TimeInterval = Suite.patience) async -> AppleModelRequest? {
            host.press(FakeHost.enter)
            await settle(timeout) { !model.requests.isEmpty }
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
    static func promptWithoutFeature(app: String = Suite.editor, english: Bool = false,
                                     _ keys: (Field) -> Void) async -> String? {
        let field = Field(Shell(nil), config: Suite.config(switchOn: false), app: app, english: english)
        keys(field)
        return await field.returnSends()?.prompt
    }

    // MARK: - 1. A pointer, no selection, no attachment: asked once, "Reading…", then the chip

    /// Rewritten (revision 10; was: asked once, "Reading…" then the chip in the header). `@question` and a place pointer
    /// ("上面", wherever it stands): the second row first, its comment "Reading…" while the window is read (asked once, for
    /// this app, nothing sent), typing going on meanwhile; then the words that name what was read, in the row, never in
    /// the header; more typing within the read's 10 s reads nothing more.
    @Test(arguments: kinds)
    func point01_pointerAsksOnceShowsReadingThenTheChip(kind: Kind) async throws {
        typealias Rig = AskRowsRig
        let field = Field(Shell(kind.context, held: true))
        defer { field.shell.letGo(4) }
        field.pick("question")
        field.write(pinyin: "shangmianshuodeshishenmeyisi")
        #expect(field.host.composer.draft == "@question 上面说的是什么意思", "\(field.host.composer.draft)")
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(Rig.secondIndex(field) == 0 && Rig.highlighted(field) == Rig.second, "\(Rig.shown(field))")
        #expect(await field.settle { field.shell.reads == 1 }, "the shell's reader never ran")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
        #expect(field.shell.askedFor == [Suite.editor], "\(field.shell.askedFor)")
        #expect(Rig.comment(field).contains(Suite.reading), "while it is read: \(Rig.shown(field))")
        #expect(field.model.requests.isEmpty, "something was sent before the action key")
        // Typing goes on while it is read (it never waits), and more pointer words don't ask again.
        field.write(pinyin: "zhege")
        #expect(field.host.composer.draft == "@question 上面说的是什么意思这个", "typing waited for the read: \(field.host.composer.draft)")
        #expect(field.shell.asks == 1, "asked again while it was read: \(field.shell.asks)")
        field.shell.letGo()
        #expect(await field.settle { Rig.comment(field).contains(kind.chip) }, "what was read: \(Rig.shown(field))")
        #expect(!Rig.comment(field).contains(Suite.reading), "\(Rig.shown(field))")
        field.write(pinyin: "zhege")
        await field.wait(Rig.quiet)
        #expect(field.shell.asks == 1 && field.shell.reads == 1, "asked \(field.shell.asks), read \(field.shell.reads)")
        #expect(Rig.comment(field).contains(kind.chip), "\(Rig.shown(field))")
        #expect(!Rig.headerShown(field, kind.chip) && !Rig.headerShown(field, Suite.reading), "the header: \(field.headersShown)")
        #expect(field.model.requests.isEmpty, "sent without a key: \(Rig.prompts(field))")
    }

    /// The owner's own examples: an English command ("@translate this", revisions 1-7: the chip in the header, asked
    /// once). One @'s "@ 总结这个" is `point01_oneAtSummarizeThisAsksOnceAndNamesItInTheSecondRow`.
    @Test func point01_oneAtAndEnglishPointersAskOnce() async {
        let english = Field(Shell(Suite.page), english: true)
        english.pick("translate")
        english.type("this")
        #expect(await english.settle { english.header.contains("Page: Quarterly results") }, "@translate this: \(english.header)")
        #expect(english.shell.asks == 1, "@translate this: asked \(english.shell.asks) times")
    }

    /// Rewritten (revision 10) from `point01_oneAtAndEnglishPointersAskOnce`'s One @ half: "@ 总结这个" asks once, and
    /// the second row, first, names what was read.
    @Test func point01_oneAtSummarizeThisAsksOnceAndNamesItInTheSecondRow() async throws {
        typealias Rig = AskRowsRig
        let oneAt = Field(Shell(Suite.window))
        oneAt.type("@")
        oneAt.write(pinyin: "zongjiezhege")
        try #require(Rig.secondIndex(oneAt) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(oneAt))")
        #expect(await oneAt.settle { Rig.comment(oneAt).contains("Notes: window text, 4 lines") }, "one @: \(Rig.shown(oneAt))")
        #expect(Rig.secondIndex(oneAt) == 0, "\(Rig.shown(oneAt))")
        await oneAt.wait(Rig.quiet)
        #expect(oneAt.shell.asks == 1, "one @: asked \(oneAt.shell.asks) times")
        #expect(!Rig.headerShown(oneAt, "Notes:"), "a chip in the header: \(oneAt.headersShown)")
    }

    /// Rewritten (revision 10; was: asked only once the rule says the text points). The rule now chooses only the order:
    /// "what does that" doesn't point ("that" as the last word never does, revision 3), however long typing pauses on
    /// it: the plain row first, the window read on the device all the same; "what does that page say" does ("that"
    /// before a front noun): the second row first, naming the page; nothing sent, and not read again.
    @Test func point01_chipAppearsWhenTheRuleSaysTheTextPoints() async throws {
        typealias Rig = AskRowsRig
        let field = Field(Shell(Suite.page), english: true)
        field.pick("question")
        field.type("what does that")
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        await field.wait(1.2)
        #expect(field.shell.reads == 1, "\"what does that\": read \(field.shell.reads) times")
        #expect(Rig.plainIndex(field) == 0 && Rig.secondIndex(field) == 1, "\"what does that\": \(Rig.shown(field))")
        #expect(Rig.highlighted(field) == Rig.plain, "\(Rig.shown(field))")
        field.type(" page say")
        #expect(field.host.composer.draft == "@question what does that page say", "\(field.host.composer.draft)")
        #expect(await field.settle { Rig.secondIndex(field) == 0 && Rig.comment(field).contains("Page: Quarterly results") },
                "\(Rig.shown(field))")
        #expect(Rig.highlighted(field) == Rig.second, "\(Rig.shown(field))")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
        #expect(field.model.requests.isEmpty, "sent before the action key")
    }

    // MARK: - 2. No pointer: never asked

    /// Rewritten (revision 10; was: never asked). Read on the device after the pause, but nothing of the window is sent:
    /// One @'s rows in their usual order (Ask AI first for a question, the second row right after it) and ⏎ sends what it
    /// sends where the switch is off; `@question`'s plain row first, the same.
    @Test func point02_requestWithoutPointerSendsNothingOfTheWindow() async {
        typealias Rig = AskRowsRig
        await Rig.expectUsualOrder(Rig.Request("", "今天天气怎么样", pinyin: "jintiantianqizenmeyang"))
        await Rig.expectUsualOrder(Rig.Request("question", "what is the capital of France"))
    }

    // MARK: - 3. A selection or a ⌃V attachment: never asked

    @Test func point03_withSelectionNeverAsks() async {
        let selected = "The board meets on Thursday."
        let command = Field(Shell(Suite.window), selected: selected)
        command.pick("question")
        command.write(pinyin: "zhegeshishenmeyisi")
        await command.wait(0.2)
        let sent = await command.returnSends()
        #expect(command.shell.asks == 0, "@question with a selection: asked \(command.shell.asks) times")
        #expect(sent?.prompt.contains(selected) == true, "the selection is what it's about: \(sent?.prompt ?? "nothing sent")")

        let oneAt = Field(Shell(Suite.window), selected: selected)
        oneAt.type("@")
        oneAt.write(pinyin: "zongjiezhege")
        await oneAt.wait(0.2)
        _ = await oneAt.returnSends()
        #expect(oneAt.shell.asks == 0, "one @ with a selection: asked \(oneAt.shell.asks) times")
    }

    @Test func point03_withPastedScreenshotNeverAsks() async {
        let field = Field(Shell(Suite.window), recognizer: Recognizer())
        field.host.clipboard = .image(Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]))
        field.pick("question")
        field.press(FakeHost.controlV)
        #expect(await field.settle { field.headersShown.contains { $0.contains("Screenshot") } && !field.header.isEmpty },
                "the screenshot wasn't attached: \(field.header)")
        #expect(await field.settle { !field.host.composer.readingScreenshot }, "the screenshot was never read")
        field.write(pinyin: "zhegeshishenmeyisi")
        await field.wait(0.2)
        let sent = await field.returnSends()
        #expect(field.shell.asks == 0, "asked \(field.shell.asks) times")
        #expect(sent?.prompt.contains("Invoice 2291") == true, "the screenshot's text goes: \(sent?.prompt ?? "nothing sent")")
    }

    @Test func point03_withPastedTextInReplyNeverAsks() async {
        let field = Field(Shell(Suite.conversation), app: Suite.slackApp)
        field.host.clipboard = .text("Are we still on for lunch tomorrow?")
        field.pick("reply")
        field.press(FakeHost.controlV)
        #expect(await field.settle { field.header.contains { $0.contains("Copied message") } }, "not attached: \(field.header)")
        field.write(pinyin: "zhegezenmehui")
        await field.wait(0.2)
        let sent = await field.returnSends()
        #expect(field.shell.asks == 0, "asked \(field.shell.asks) times")
        #expect(sent?.prompt.contains("lunch tomorrow") == true, "the pasted message goes: \(sent?.prompt ?? "nothing sent")")
        #expect(sent?.prompt.contains(Suite.marker) == false, "the window went along with the pasted message")
    }

    /// Rewritten (revision 10; was: the window's chip, then a screenshot pasted). "The first that exists wins; never two":
    /// `@question` with the window read (the second row naming it), then a screenshot pasted: the second row goes
    /// (R10.5), and ⏎ sends the screenshot alone.
    @Test func point03_screenshotPastedAfterTheWindowNeverTwo() async throws {
        typealias Rig = AskRowsRig
        let field = Field(Shell(Suite.window), recognizer: Recognizer())
        field.host.clipboard = .image(Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]))
        field.pick("question")
        field.write(pinyin: "zhegeshishenmeyisi")
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(await field.settle { Rig.comment(field).contains("Notes: window text, 4 lines") }, "\(Rig.shown(field))")
        field.press(FakeHost.controlV)
        #expect(await field.settle { field.headersShown.contains { $0.contains("Screenshot") } && !field.host.composer.readingScreenshot },
                "the screenshot was never read: \(field.header)")
        #expect(Rig.secondIndex(field) == nil, "the second row beside the screenshot: \(Rig.shown(field))")
        let sent = await field.returnSends()?.prompt ?? ""
        #expect(sent.contains("Invoice 2291"), "the screenshot didn't go: \(sent)")
        #expect(!sent.contains(Suite.marker), "the window and the screenshot both went: \(sent)")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
    }

    // MARK: - 4. Secure input, No AI, the switch off: never asked, no chip, as today

    /// Secure input comes on (another app's password field) while the command is written: the pointer typed then.
    @Test func point04_secureInputNeverAsks() async {
        let keys: (Field) async -> Void = { field in
            field.pick("question")
            field.secureInput.withLock { $0 = true }
            field.write(pinyin: "zhegeshishenmeyisi")
            await field.wait(0.2)
        }
        let today = Field(Shell(nil), config: Suite.config(switchOn: false))
        await keys(today)
        let todayDraft = today.host.composer.draft
        let todaySent = await today.returnSends(timeout: 1)

        let field = Field(Shell(Suite.window))
        await keys(field)
        #expect(field.host.composer.draft == "@question 这个是什么意思", "\(field.host.composer.draft)")
        #expect(field.host.composer.draft == todayDraft, "\(field.host.composer.draft) vs \(todayDraft)")
        let sent = await field.returnSends(timeout: 1)
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "asked \(field.shell.asks), read \(field.shell.reads)")
        #expect(!field.headersShown.contains(Suite.reading) && !field.headersShown.contains { $0.hasPrefix("Notes:") },
                "a chip: \(field.headersShown)")
        #expect((sent == nil) == (todaySent == nil), "today: \(todaySent?.prompt ?? "nothing sent"); now: \(sent?.prompt ?? "nothing sent")")
        #expect(field.host.composer.draft == today.host.composer.draft, "\(field.host.composer.draft) vs \(today.host.composer.draft)")
    }

    @Test func point04_noAIAppNeverAsks() async {
        let field = Field(Shell(Suite.window), app: Suite.bankApp)
        field.pick("question")
        field.write(pinyin: "zhegeshishenmeyisi")
        #expect(field.host.composer.draft == "@question 这个是什么意思", "\(field.host.composer.draft)")
        await field.wait(0.2)
        let sent = await field.returnSends(timeout: 1)
        #expect(field.shell.asks == 0, "asked \(field.shell.asks) times")
        #expect(!field.headersShown.contains(Suite.reading) && !field.headersShown.contains { $0.hasPrefix("Notes:") },
                "a chip: \(field.headersShown)")
        #expect(sent == nil, "sent from an app with No AI: \(sent?.prompt ?? "")")

        let oneAt = Field(Shell(Suite.window), app: Suite.bankApp)
        oneAt.type("@")
        oneAt.write(pinyin: "zongjiezhege")
        await oneAt.wait(0.2)
        #expect(oneAt.shell.asks == 0, "one @: asked \(oneAt.shell.asks) times")
    }

    @Test func point04_switchOffNeverAsks() async {
        let keys: (Field) async -> Void = { field in
            field.pick("question")
            field.write(pinyin: "zhegeshishenmeyisi")
            await field.wait(0.2)
        }
        let field = Field(Shell(Suite.window), config: Suite.config(switchOn: false))
        await keys(field)
        let sent = await field.returnSends()
        #expect(field.shell.asks == 0, "asked \(field.shell.asks) times")
        #expect(!field.headersShown.contains(Suite.reading) && !field.headersShown.contains { $0.hasPrefix("Notes:") },
                "a chip: \(field.headersShown)")
        #expect(sent != nil, "the request wasn't sent")
        #expect(sent?.prompt.contains(Suite.marker) == false, "\(sent?.prompt ?? "")")
        #expect(sent?.prompt.contains("这个是什么意思") == true, "\(sent?.prompt ?? "")")
    }

    /// Revision 2, the field gate: the window is read only where the selection would be read for the same command. A
    /// field told to be a password field (secure input off), and one the shell can't tell apart from one (no
    /// Accessibility): whether the selection goes with "@question" there decides whether the window may be asked for.
    @Test(arguments: ["password field", "can't tell"])
    func revision2_windowReadOnlyWhereTheSelectionWouldBe(kind: String) async {
        let told: (FakeHost) -> Void = { host in
            if kind == "password field" { host.passwordField = true } else { host.cannotTellPasswordField = true }
        }
        let selected = "The board meets on Thursday."
        let selection = Field(Shell(Suite.window), selected: selected, field: told)
        await selection.wait(0.2)
        selection.pick("question")
        selection.write(pinyin: "shangmianshuodeshishenmeyisi")
        await selection.wait(0.3)
        let selectionRead = await selection.returnSends(timeout: 2)?.prompt.contains(selected) == true

        let field = Field(Shell(Suite.window), field: told)
        await field.wait(0.2)
        field.pick("question")
        field.write(pinyin: "shangmianshuodeshishenmeyisi")
        await field.wait(0.6)
        _ = await field.returnSends(timeout: 2)
        #expect(!selectionRead, "\(kind): the selection was read (the gate's premise)")
        #expect((field.shell.asks > 0) == selectionRead, "\(kind): asked \(field.shell.asks) times; selection read: \(selectionRead)")
        #expect(!field.headersShown.contains(Suite.reading), "\(kind): \(field.headersShown)")
    }

    // MARK: - 5. The gesture that takes an attachment off

    /// Rewritten (revision 10) from `point05_removedChipDoesNotComeBack` (`@question`) and
    /// `point05_oneAtBackspaceOnALoneAtTakesOffOnlyTheWindowChip` (One @): One @ and `@question` have no chip before a
    /// pick (revision 10, note 4), so ⌫ has nothing of the window to take off. ⌫ to nothing typed and past it does what
    /// it does where the switch is off (the draft, the header, the panel up or not); the window, read on the device once,
    /// never goes.
    @Test(arguments: ["question", ""])
    func point05_backspaceIsAsBeforeTheFeature(command: String) async {
        typealias Rig = AskRowsRig
        let request = Rig.Request(command, "这个", pinyin: "zhege")
        let today = Rig.switchedOff(english: false)
        let field = Field(Shell(Suite.window))
        var states: [[String]] = [[], []]
        for (index, one) in [today, field].enumerated() {
            request.write(one)
            await one.wait(Rig.quiet)
            for _ in 0..<3 {
                one.press(backspaceKey)
                states[index].append("\(one.host.composer.draft) | \(one.header) | \(one.host.panel != nil)")
            }
        }
        #expect(field.shell.reads == 1, "the window wasn't read after the pause: read \(field.shell.reads)")
        #expect(states[1] == states[0], "now: \(states[1]); without the feature: \(states[0])")
        #expect(!Rig.headerShown(field, "Notes:") && !Rig.headerShown(field, Suite.reading), "a chip: \(field.headersShown)")
        await field.wait(Rig.quiet)
        #expect(field.model.requests.isEmpty, "sent: \(Rig.prompts(field))")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
    }

    /// Revision 5: in One @, a screenshot pasted ("@x", ⌃V) and ⌫ to the lone "@" and past it behave as before the
    /// feature (the switch off).
    @Test func point05_oneAtBackspaceWithAPastedScreenshotAsBefore() async {
        let image = ClipboardContent.image(Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]))
        let today = Field(Shell(nil), config: Suite.config(switchOn: false), english: true, recognizer: Recognizer())
        let field = Field(Shell(Suite.window), english: true, recognizer: Recognizer())
        var states: [[String]] = [[], []]
        for (index, one) in [today, field].enumerated() {
            one.host.clipboard = image
            one.type("@x")
            one.press(FakeHost.controlV)
            await one.settle { one.headersShown.contains { $0.contains("Screenshot") } && !one.host.composer.readingScreenshot }
            await one.wait(0.3)
            states[index].append("\(one.host.composer.draft) | \(one.header) | \(one.host.panel != nil)")
            for _ in 0..<3 {
                one.press(backspaceKey)
                await one.wait(0.3)
                states[index].append("\(one.host.composer.draft) | \(one.header) | \(one.host.panel != nil)")
            }
        }
        #expect(today.headersShown.contains { $0.contains("Screenshot") }, "the premise: no screenshot attached in One @")
        #expect(states[1] == states[0], "now: \(states[1]); before the feature: \(states[0])")
        #expect(field.shell.asks == 0, "asked \(field.shell.asks) times")
    }

    // MARK: - 6. The action key during the read sends nothing; the named chip shows, the next key sends

    /// The keys of a request whose pointer counts at once (Chinese): a command picked and "这个", or One @'s "@总结这个".
    static func pointAtOnce(_ command: String) -> (Field) -> Void {
        { field in
            if command.isEmpty { field.type("@") } else { field.pick(command) }
            field.write(pinyin: command.isEmpty ? "zongjiezhege" : (command == "question" ? "zhegeshishenmeyisi" : "zhege"))
        }
    }

    /// Revised (Revision 6, replacing "the request waits, then is sent"): the action key pressed while "Reading…" shows
    /// never sends. When the read ends the chip that names what was read shows with the notice ("⏎ again to send with
    /// it"), and nothing is sent; the next key sends the request with the window, once. Commands that work on the text
    /// (revisions 1-7); One @'s case, rewritten to revision 10, is `point06_oneAtKeyWhileReadingSendsOnceReadWithNoSecondKey`.
    @Test(arguments: ["translate", "improve"])
    func point06_actionKeyWhileReadingSendsNothingThenTheNamedChipAndTheNextKeySends(command: String) async {
        let field = Field(Shell(Suite.window, held: true))
        defer { field.shell.letGo(2) }
        Suite.pointAtOnce(command)(field)
        let draft = field.host.composer.draft
        #expect(await field.settle { field.shell.reads == 1 && field.header.contains(Suite.reading) }, "not read: \(field.header)")
        field.press(FakeHost.enter)
        await field.wait(0.5)
        #expect(field.model.requests.isEmpty, "sent while \"Reading…\" showed: \(field.model.requests.map(\.prompt))")
        field.shell.letGo()
        #expect(await field.settle { field.header.contains("Notes: window text, 4 lines") }, "the named chip: \(field.header)")
        await field.wait(0.5)
        #expect(field.model.requests.isEmpty, "sent when the read ended, before another key: \(field.model.requests.map(\.prompt))")
        #expect(field.host.composer.draft == draft, "the draft: \(field.host.composer.draft)")
        let again = field.noticesSaid.filter { $0.localizedCaseInsensitiveContains("again") }
        #expect(again.count == 1, "the notice: \(field.noticesSaid)")
        field.press(FakeHost.enter)
        #expect(await field.settle { !field.model.requests.isEmpty }, "the next action key sent nothing")
        let prompt = field.model.requests.first?.prompt ?? ""
        #expect(prompt.contains("Bread \(Suite.marker)"), "sent without the window's text: \(prompt)")
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
    }

    /// Rewritten (revision 10, point 28') from the One @ case of the test above: ⏎ on the second row (first: the text
    /// points) while "Reading…" shows is held; when the read answers with the window, exactly one request goes, with it,
    /// and no second key, no "again" notice.
    @Test func point06_oneAtKeyWhileReadingSendsOnceReadWithNoSecondKey() async throws {
        typealias Rig = AskRowsRig
        let field = Field(Shell(Suite.window, held: true))
        defer { field.shell.letGo(2) }
        Suite.pointAtOnce("")(field)
        let draft = field.host.composer.draft
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(await field.settle { field.shell.reads == 1 && Rig.comment(field).contains(Suite.reading) }, "not read: \(Rig.shown(field))")
        #expect(Rig.highlighted(field) == Rig.second, "\(Rig.shown(field))")
        field.press(FakeHost.enter)
        await field.wait(0.5)
        #expect(field.model.requests.isEmpty, "sent while \"Reading…\" showed: \(Rig.prompts(field))")
        #expect(field.host.composer.draft == draft, "the draft: \(field.host.composer.draft)")
        field.shell.letGo()
        #expect(await field.settle { !field.model.requests.isEmpty }, "the held key sent nothing once read")
        let prompt = field.model.requests.first?.prompt ?? ""
        #expect(prompt.contains("Bread \(Suite.marker)"), "sent without the window's text: \(prompt)")
        await field.wait(0.5)
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
        #expect(!field.noticesSaid.contains { $0.localizedCaseInsensitiveContains("again") }, "a second key asked for: \(field.noticesSaid)")
    }

    /// Rewritten (revision 10, points 32' and R10.4; was: nothing readable, the held key sends without the window). ⏎ on
    /// the second row held while "Reading…" shows, then nothing readable: nothing is sent (no paid call), the draft
    /// stays, the second row stays where it was, dimmed ("Can't read this app"), the highlight on it, and the panel says
    /// to paste a screenshot. One @ and `@question`.
    @Test(arguments: ["question", ""])
    func point06_nothingReadableTheKeyWhileReadingSendsNothing(command: String) async throws {
        typealias Rig = AskRowsRig
        let field = Field(Shell(nil, held: true))
        defer { field.shell.letGo(2) }
        Suite.pointAtOnce(command)(field)
        let draft = field.host.composer.draft
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        let rows = Rig.texts(field)
        #expect(await field.settle { field.shell.reads == 1 && Rig.comment(field).contains(Suite.reading) }, "not read: \(Rig.shown(field))")
        field.press(FakeHost.enter)
        await field.wait(0.5)
        #expect(field.model.requests.isEmpty, "sent while \"Reading…\" showed: \(Rig.prompts(field))")
        field.shell.letGo()
        #expect(await field.settle { Rig.comment(field).contains(Rig.cantRead) }, "not dimmed: \(Rig.shown(field))")
        #expect(await Rig.sendsNothing(field), "nothing readable: the held key sent \(Rig.prompts(field))")
        #expect(field.host.composer.draft == draft, "the draft: \(field.host.composer.draft)")
        #expect(Rig.texts(field) == rows, "the order changed: \(Rig.texts(field)); before: \(rows)")
        #expect(Rig.highlighted(field) == Rig.second, "the highlight moved: \(Rig.shown(field))")
        #expect(Rig.toldCantRead(field), "not told: \(field.noticesSaid); \(Rig.statusLine(field.host.panel))")
    }

    // MARK: - 7. Only the pointer: the text worked on; with more: context

    @Test func point07_onlyThePointerIsTheTextWorkedOn() async {
        let field = Field(Shell(Suite.window))
        field.pick("translate")
        field.write(pinyin: "zhege")
        #expect(await field.settle { field.header.contains("Notes: window text, 4 lines") }, "\(field.header)")
        let sent = await field.returnSends()
        let prompt = sent?.prompt ?? ""
        #expect(prompt.contains("Bread \(Suite.marker)"), "the window's text isn't what is translated: \(prompt)")
        #expect(!prompt.contains("这个"), "the pointer itself was sent as the text: \(prompt)")
    }

    /// Rewritten (revision 10; was: the chip in the header, then ⏎). The spec's own example of a request that is only the
    /// pointer, through one @: "@ 总结这个" (summarize this). The second row first and highlighted, naming the window; ⏎
    /// sends the request with the window's text.
    @Test func point07_summarizeThisThroughOneAtTakesTheWindow() async {
        await AskRowsRig.expectSecondFirstAndSent(AskRowsRig.Request("", "总结这个", pinyin: "zongjiezhege"))
    }

    /// Rewritten (revision 10; was: the chip in the header, then ⏎). More than the pointer: the window goes as context,
    /// the request with it. One @ in a chat app ("这个怎么回，委婉一点": the second row first, naming the conversation),
    /// and `@question` ("what does this page say about revenue": naming the page).
    @Test func point07_moreThanThePointerTakesItAsContext() async {
        typealias Rig = AskRowsRig
        let reply = await Rig.expectSecondFirstAndSent(Rig.Request("", "这个怎么回，委婉一点", pinyin: "zhegezenmehuiweiwanyidian"),
                                                       context: Suite.conversation, chip: "Slack: conversation, 3 messages",
                                                       line: Suite.marker, app: Suite.slackApp)
        if let reply { #expect(reply.contains("委婉一点"), "the request isn't in the prompt: \(reply)") }

        let asked = await Rig.expectSecondFirstAndSent(Rig.Request("question", "what does this page say about revenue"),
                                                       context: Suite.page, chip: "Page: Quarterly results", line: Suite.marker)
        if let asked { #expect(asked.contains("what does this page say about revenue"), "the question isn't in the prompt: \(asked)") }
    }

    /// Revised (Revision 2, review section E): `@translate` with a pointer and an instruction. The window's text is the
    /// text worked on (it is in the request; the pointer isn't sent as text to translate, as it would be in a request
    /// about it), and the rest is the instruction (the language asked for goes along).
    @Test func point07_translateWithAPointerAndAnInstructionWorksOnTheWindow() async {
        let chinese = Field(Shell(Suite.window))
        chinese.pick("translate")
        chinese.write(pinyin: "shangmiandefanchengriyu")
        #expect(chinese.host.composer.draft == "@translate 上面的，翻成日语", "\(chinese.host.composer.draft)")
        #expect(await chinese.settle { chinese.header.contains("Notes: window text, 4 lines") }, "\(chinese.header)")
        let prompt = await chinese.returnSends()?.prompt ?? ""
        #expect(prompt.contains("Bread \(Suite.marker)"), "the window's text isn't what is translated: \(prompt)")
        #expect(!prompt.contains("上面"), "the pointer was sent as text: \(prompt)")
        #expect(["日语", "日本語", "Japanese"].contains { prompt.contains($0) }, "the instruction (Japanese) is lost: \(prompt)")

        let english = Field(Shell(Suite.page), english: true)
        english.pick("translate")
        english.type("this page into Japanese")
        #expect(english.host.composer.draft == "@translate this page into Japanese", "\(english.host.composer.draft)")
        #expect(await english.settle { english.header.contains("Page: Quarterly results") }, "\(english.header)")
        let asked = await english.returnSends()?.prompt ?? ""
        #expect(asked.contains(Suite.marker), "the page's text isn't what is translated: \(asked)")
        #expect(!asked.contains("this page"), "the pointer was sent as text: \(asked)")
        #expect(asked.contains("Japanese") || asked.contains("日本語"), "the instruction (Japanese) is lost: \(asked)")
    }

    // MARK: - 8. Nothing readable: no chip, the hint once, sent without context

    /// Revised (Revision 2): empty means no text. A window with no lines, or a page with no visible text and no selection,
    /// is nothing readable whatever its title.
    static let nothingReadable: [FrontContext?] = [
        nil,
        FrontContext(app: "WeChat", source: .window(title: nil, lines: [])),
        FrontContext(app: "WeChat", source: .window(title: "Design review", lines: [])),
        FrontContext(app: "Safari", source: .page(PageContext(url: "https://example.com/blank", title: "Quarterly results"))),
        FrontContext(app: "Safari", source: .page(PageContext(url: "https://example.com/blank", title: "Quarterly results",
                                                              selection: "", visible: ""))),
    ]

    @Test(arguments: nothingReadable)
    func point08_nothingReadableHintsOnceAndSendsWithout(answer: FrontContext?) async {
        let keys: (Field) -> Void = { field in
            field.pick("translate")
            field.write(pinyin: "zhege")
        }
        let without = await Suite.promptWithoutFeature(keys)
        let field = Field(Shell(answer))
        keys(field)
        #expect(await field.settle { field.shell.reads == 1 }, "not read")
        // The read answered (its hint said, "Reading…" gone), then a moment for anything more.
        let answered = { (one: Field) in
            one.noticesSaid.contains { $0.lowercased().contains("screenshot") } && !one.header.contains(Suite.reading)
        }
        await field.settle { answered(field) }
        await field.wait(0.3)
        let hints = field.noticesSaid.filter { $0.lowercased().contains("screenshot") }
        #expect(hints.count == 1, "the hint: \(field.noticesSaid)")
        let chipped = { (line: String) in
            ["WeChat", "Safari", "Page:", "Design review", "Quarterly results"].contains { line.contains($0) }
        }
        #expect(!field.header.contains(Suite.reading) && !field.header.contains(where: chipped), "a chip: \(field.header)")
        #expect(!field.headersShown.contains(where: chipped), "a chip was shown: \(field.headersShown)")
        // More pointer words: not asked again, the hint not said again.
        field.write(pinyin: "zhege")
        await field.wait(0.3)
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
        #expect(field.noticesSaid.filter { $0.lowercased().contains("screenshot") }.count == 1, "\(field.noticesSaid)")
        // Sent, the request as it goes without the feature.
        let again = Field(Shell(answer))
        keys(again)
        await again.settle { again.shell.reads == 1 && answered(again) }
        let sent = await again.returnSends()?.prompt
        #expect(sent != nil, "the request wasn't sent")
        #expect(sent == without, "with nothing readable: \(sent ?? "nil"); without the feature: \(without ?? "nil")")
    }

    // MARK: - 10. Non-AI commands and @agent never ask

    @Test func point10_nonAICommandsAndAgentNeverAsk() async {
        // `@note` and `@reminder`, typed in Chinese.
        for (command, letters) in [("note", "jizhuzhege"), ("reminder", "mingtianxiawusandiantixingwokanzhege")] {
            let field = Field(Shell(Suite.window))
            field.pick(command)
            field.write(pinyin: letters)
            #expect(field.host.composer.draft.hasPrefix("@\(command) ") && field.host.composer.draft.contains("这个"),
                    "\(field.host.composer.draft)")
            await field.wait(0.2)
            field.press(FakeHost.enter)
            await field.wait(0.3)
            #expect(field.shell.asks == 0, "@\(command): asked \(field.shell.asks) times")
            #expect(!field.headersShown.contains(Suite.reading), "@\(command): \(field.headersShown)")
        }
        // `@agent` and a program, typed in English.
        for command in ["agent", Suite.shout.name] {
            let field = Field(Shell(Suite.window), english: true)
            field.pick(command)
            field.type("summarize this page")
            #expect(field.host.composer.draft == "@\(command) summarize this page", "\(field.host.composer.draft)")
            await field.wait(0.2)
            field.press(FakeHost.enter)
            await field.wait(0.3)
            #expect(field.shell.asks == 0, "@\(command): asked \(field.shell.asks) times")
            #expect(!field.headersShown.contains(Suite.reading), "@\(command): \(field.headersShown)")
        }
    }

    // MARK: - 12. Redaction on: the context goes through the same redaction as typed text

    static let secretWindow = FrontContext(app: "Mail", source: .window(title: "Invoice", lines: [
        "Please write to jane.doe@example.com about the \(marker) invoice.",
    ]))

    @Test func point12_redactionHidesTheContextAsTypedText() async {
        // Typed: how the switch hides an email in what the user typed.
        let typed = Field(Shell(nil), config: Suite.config(redaction: true), english: true)
        typed.pick("question")
        typed.type("who is jane.doe@example.com")
        let typedPrompt = await typed.returnSends()?.prompt ?? ""
        #expect(!typedPrompt.contains("jane.doe@example.com") && typedPrompt.contains("[EMAIL_1]"), "typed: \(typedPrompt)")

        // The window's text: as the text worked on, and as context (`@reply`; `@question`'s is the test below).
        let worked = Field(Shell(Suite.secretWindow), config: Suite.config(redaction: true))
        worked.pick("translate")
        worked.write(pinyin: "zhege")
        #expect(await worked.settle { worked.header.contains { $0.hasPrefix("Mail:") } }, "\(worked.header)")
        let workedPrompt = await worked.returnSends()?.prompt ?? ""
        #expect(workedPrompt.contains(Suite.marker), "the window's text wasn't sent: \(workedPrompt)")
        #expect(!workedPrompt.contains("jane.doe@example.com"), "@translate 这个: the email went: \(workedPrompt)")
        #expect(workedPrompt.contains("[EMAIL_1]"), "@translate 这个: \(workedPrompt)")

        let reply = Field(Shell(Suite.secretWindow), config: Suite.config(redaction: true), app: Suite.slackApp)
        reply.pick("reply")
        reply.write(pinyin: "zhegezenmehui")
        #expect(await reply.settle { reply.header.contains { $0.hasPrefix("Mail:") } }, "\(reply.header)")
        let replyPrompt = await reply.returnSends()?.prompt ?? ""
        #expect(replyPrompt.contains(Suite.marker), "the window's text wasn't sent: \(replyPrompt)")
        #expect(!replyPrompt.contains("jane.doe@example.com"), "@reply: the email went: \(replyPrompt)")
    }

    /// Rewritten (revision 10) from the `@question` part of the test above (was: the chip in the header, then ⏎): the
    /// window's text sent with the second row goes through the same redaction as typed text.
    @Test func point12_redactionHidesTheWindowSentWithTheSecondRow() async throws {
        typealias Rig = AskRowsRig
        let context = Field(Shell(Suite.secretWindow), config: Suite.config(redaction: true), english: true)
        context.pick("question")
        context.type("what should I answer to this")
        try #require(Rig.secondIndex(context) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(context))")
        #expect(await context.settle { Rig.secondIndex(context) == 0 && Rig.comment(context).hasPrefix("Mail:") },
                "\(Rig.shown(context))")
        let contextPrompt = await context.returnSends()?.prompt ?? ""
        #expect(contextPrompt.contains(Suite.marker), "the window's text wasn't sent: \(contextPrompt)")
        #expect(!contextPrompt.contains("jane.doe@example.com"), "@question: the email went: \(contextPrompt)")
        #expect(contextPrompt.contains("[EMAIL_1]"), "@question: \(contextPrompt)")
    }
}

// MARK: - 6 and 22. The read that doesn't end: fails as a screenshot's does, and isn't waited for again

/// A suite of its own: its tests wait out the screenshot's timeout (`ScreenText.timeout`, 20 s), alongside the others,
/// one at a time: each holds a read that doesn't end, and with it a thread of the global queue the shell's reads run
/// on (`SessionTasks.offThePool`), of which Linux has one a core.
@Suite(.serialized, FrontContextOn())
struct FrontContextTimeoutAcceptanceTests {
    typealias Suite = FrontContextAcceptanceTests

    @Test func point06_readPastTheTimeoutFailsAsAScreenshotDoes() async {
        let field = Suite.Field(Suite.Shell(Suite.window, held: true))
        defer { field.shell.letGo(2) }
        field.pick("translate")
        field.write(pinyin: "zhege")
        let started = Date()
        #expect(await field.settle { field.shell.reads == 1 }, "not read")
        field.press(FakeHost.enter)
        let draft = field.host.composer.draft
        let saidBefore = field.noticesSaid.count
        // Still waiting a little before the timeout.
        await field.wait(max(0, ScreenText.timeout - 2 - Date().timeIntervalSince(started)))
        #expect(field.model.requests.isEmpty, "sent while the read went on")
        #expect(field.host.composer.draft == draft, "\(field.host.composer.draft)")
        // After it: nothing sent, the attachment gone, a notice, the draft kept.
        let failed = await field.settle(ScreenText.timeout + Suite.patience) {
            !field.header.contains(Suite.reading) && field.noticesSaid.count > saidBefore
                && field.noticesSaid.last.map { !$0.contains(Suite.reading) } == true
        }
        let elapsed = Date().timeIntervalSince(started)
        #expect(failed, "never failed: \(field.header), \(field.noticesSaid)")
        #expect(elapsed >= ScreenText.timeout - 1, "failed after \(elapsed) s")
        await field.wait(0.3)
        #expect(field.model.requests.isEmpty, "sent after the timeout: \(field.model.requests.map(\.prompt))")
        #expect(field.host.composer.draft == draft, "the draft: \(field.host.composer.draft)")
        #expect(!field.header.contains { $0.hasPrefix("Notes:") }, "\(field.header)")
    }

    // MARK: - 22. After a timeout the next action key sends without the window

    /// Revision 5: the read that timed out (point 6's way: the action key waited for it) isn't waited for again; the next
    /// action key sends at once the request as it goes without the feature, nothing of the window in it.
    @Test func point22_afterATimeoutTheNextActionKeySendsWithoutTheWindow() async {
        let keys: (Suite.Field) -> Void = { field in
            field.pick("translate")
            field.write(pinyin: "zhege")
        }
        let without = await Suite.promptWithoutFeature(keys)
        let field = Suite.Field(Suite.Shell(Suite.window, held: true))
        defer { field.shell.letGo(3) }
        keys(field)
        let started = Date()
        #expect(await field.settle { field.shell.reads == 1 }, "not read")
        field.press(FakeHost.enter)
        let saidBefore = field.noticesSaid.count
        let failed = await field.settle(ScreenText.timeout + Suite.patience) {
            !field.header.contains(Suite.reading) && field.noticesSaid.count > saidBefore
        }
        #expect(failed, "never timed out: \(field.header), \(field.noticesSaid)")
        #expect(Date().timeIntervalSince(started) >= ScreenText.timeout - 1, "timed out early")
        await field.wait(0.3)
        #expect(field.model.requests.isEmpty, "sent after the timeout: \(field.model.requests.map(\.prompt))")
        // The next action key: sent at once (not after another wait: sooner than another timeout, which a busy
        // machine's seconds don't reach), without the window.
        let pressed = Date()
        let sent = await field.returnSends()?.prompt
        let took = Date().timeIntervalSince(pressed)
        #expect(sent != nil, "the next action key sent nothing")
        #expect(took < ScreenText.timeout - 1, "sent after \(took) s: the window waited for again")
        #expect(sent?.contains(Suite.marker) == false, "the window went: \(sent ?? "")")
        #expect(sent == without, "now: \(sent ?? "nil"); without the feature: \(without ?? "nil")")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
    }
}
