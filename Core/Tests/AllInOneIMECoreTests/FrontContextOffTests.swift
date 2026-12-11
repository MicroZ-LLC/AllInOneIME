import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// The window in front (0.7.7's) is switched on in 0.7.8 (`Features.frontContext`); with the switch off every command
// behaves as in 0.7.6. These tests turn it off for their own tasks (`FrontContextSwitchedOff`); the tests of the feature
// itself say it is on (`FrontContextSwitchedOn`), whatever ships.

/// The window in front on for the suite's tests (`Features.frontContextInTests`), as a build with the switch on has it.
/// A recursive suite trait is applied to each test function, so it is a test trait too, and it scopes each test case
/// (`VoiceSwitchedOff`'s way).
struct FrontContextSwitchedOn: SuiteTrait, TestTrait, TestScoping {
    var isRecursive: Bool { true }

    func scopeProvider(for test: Test, testCase: Test.Case?) -> FrontContextSwitchedOn? {
        testCase == nil ? nil : self
    }

    func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
        try await Features.$frontContextInTests.withValue(true) { try await function() }
    }
}

/// The window in front off for the suite's tests (`Features.frontContextInTests`), as a build with the switch off has it.
struct FrontContextSwitchedOff: SuiteTrait, TestTrait, TestScoping {
    var isRecursive: Bool { true }

    func scopeProvider(for test: Test, testCase: Test.Case?) -> FrontContextSwitchedOff? {
        testCase == nil ? nil : self
    }

    func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
        try await Features.$frontContextInTests.withValue(false) { try await function() }
    }
}

/// With the window in front switched off (`FrontContextSwitchedOff`; it ships on in 0.7.8): a request typed after @ is never checked for a pointer, no
/// read is asked for, no chip, "Reading…" or hint shows, one @'s rows keep the order of release 0.7.6 and one action key
/// does what it did there; `@agent` and `@reply` in Chrome still take the page (scoped to the reply box's thread or pane),
/// and Settings words the privacy switch as 0.7.6 did.
@Suite(FrontContextSwitchedOff())
struct FrontContextOffTests {
    typealias Effect = Composer.Effect
    let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")
    let slack = FrontContext(app: "Slack", source: .conversation(name: "general", messages: ["Alice: lunch at 12?", "Bob: ok"]))
    /// Requests that point at the window when the feature is on.
    static let pointing = ["总结这个", "summarize this", "what does this page say", "上面说的对吗", "这个怎么回"]

    // MARK: - Helpers

    /// A composer whose session would allow the read (`readsFrontContext`): only the switch keeps it from asking.
    func composer() -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.setInputMode(.english)
        c.readsFrontContext = { true }
        return c
    }

    @discardableResult
    func type(_ text: String, _ c: Composer) -> [Effect] {
        text.flatMap { c.handleKeyDown($0 == " " ? spaceKey : k(String($0))).effects }
    }

    /// "@command text", every effect on the way.
    @discardableResult
    func draft(_ c: Composer, _ command: String, _ text: String) -> [Effect] {
        var effects = c.handleKeyDown(at).effects
        effects += type(command, c)
        effects += c.handleKeyDown(tab).effects
        return effects + type(text, c)
    }

    func askedOrWaited(_ effects: [Effect]) -> [Effect] {
        effects.filter {
            switch $0 {
            case .readFrontContext, .frontPause: return true
            default: return false
            }
        }
    }

    func started(_ effects: [Effect]) -> (Command, String)? {
        for effect in effects {
            switch effect {
            case let .startCommand(command, input, _): return (command, input)
            case let .startConversion(input, _): return (.translate, input)
            default: continue
            }
        }
        return nil
    }

    // MARK: - The switch

    /// 0.7.8 ships the switch on; a task (these tests') turns it off for itself, and on again.
    @Test func theSwitchShipsOnAndATaskCanTurnItOff() {
        #expect(Features.frontContextShipped)
        #expect(!Features.frontContext)
        #expect(Features.$frontContextInTests.withValue(nil) { Features.frontContext })
        #expect(Features.$frontContextInTests.withValue(true) { Features.frontContext })
    }

    // MARK: - No pointer check, no read, no chip

    /// "@ 总结这个" and the AI commands with a pointer: nothing is asked for, whatever the session allows, not after a typing
    /// pause or the action key either; no chip, no "Reading…", nothing set aside.
    @Test(arguments: ["question", "reply", "translate", "improve"])
    func aCommandWithAPointerReadsNothing(command: String) {
        for text in Self.pointing {
            let c = composer()
            c.commands = Command.catalog([])
            var effects = draft(c, command, text)
            effects += type(".", c)
            #expect(askedOrWaited(effects).isEmpty, "\(command) \(text)")
            #expect(c.attachment == nil && !c.readingFrontContext && !c.startsWhenFrontRead, "\(command) \(text)")
            #expect(SessionText.attachmentHeader(c, language: "en").isEmpty && SessionText.attachmentHeader(c, language: "zh-Hans").isEmpty)
            #expect(!c.frontOnDraft && c.front == nil && !c.frontTaken)
        }
    }

    /// One @: the typed request is never checked for a pointer, the rows are the order of 0.7.6 (Ask AI not put first for
    /// a window), and ⏎ does the highlighted row at once: no key is held for a read.
    @Test func oneAtKeepsItsOrderAndItsKeys() throws {
        for text in Self.pointing {
            let c = composer()
            _ = c.handleKeyDown(at)
            let effects = type(text, c) + type(".", c)
            #expect(askedOrWaited(effects).isEmpty, "\(text)")
            #expect(c.attachment == nil && !c.attachmentPutsAskFirst)
            let first = try #require(c.oneAtRows.first)
            // The same rows as for a request that points at nothing: a pointer makes no difference.
            let plain = composer()
            _ = plain.handleKeyDown(at)
            type(text.replacingOccurrences(of: "这个", with: "那个").replacingOccurrences(of: "this", with: "tha"), plain)
            #expect(plain.oneAtRows.first == first, "\(text)")
            let key = c.handleKeyDown(enterKey).effects
            #expect(askedOrWaited(key).isEmpty && !c.readingFrontContext)
            #expect(!key.contains(.notice(FrontContext.reading(InterfaceWords(language: c.messages.language)))))
            #expect(!key.contains(.notice(FrontContext.sendAgain(InterfaceWords(language: c.messages.language)))))
            #expect(c.attachment == nil)
        }
    }

    /// The premise of the revision-6 tests, as 0.7.6 had it, changed in 0.7.8: "summarize this" in one @ has the rows
    /// of any free text, Ask AI first (owner, 2026-12-10), once; the pointer adds nothing.
    @Test func oneAtPutsAskAIFirstForAPointerAsForAnyFreeText() {
        let c = composer()
        _ = c.handleKeyDown(at)
        type("summarize this.", c)
        #expect(c.oneAtRows.first == OneAt.Action.write(.question) && c.oneAtRows.filter { $0 == .write(.question) }.count == 1,
                "\(c.oneAtRows)")
    }

    /// One action key sends what is typed, as it did: no window with it, no first key that only reads and shows, nothing
    /// cut from the text for a pointer.
    @Test func oneActionKeySendsWhatIsTyped() throws {
        let question = composer()
        draft(question, "question", "总结这个")
        let (command, input) = try #require(started(question.handleKeyDown(enterKey).effects))
        #expect(command == .question && input == "总结这个")

        let converting = composer()
        converting.commands = Command.catalog([])
        draft(converting, "translate", "这个")
        let (convert, text) = try #require(started(converting.handleKeyDown(enterKey).effects))
        #expect(convert == .translate && text == "这个")

        let improving = composer()
        draft(improving, "improve", "上面的，翻成日语")
        let (_, improved) = try #require(started(improving.handleKeyDown(enterKey).effects))
        #expect(improved == "上面的，翻成日语")
    }

    /// A window handed to the composer anyway (a stray answer) never goes with a request: nothing is attached for it.
    @Test func aStrayReadAnswerAttachesNothing() {
        let c = composer()
        draft(c, "question", "what is this?")
        #expect(c.frontContextRead(slack, id: 1).isEmpty)
        #expect(c.attachment == nil && c.front == nil)
    }

    // MARK: - Through the session

    /// "@ summarize this" in a chat app, in Chrome and in Finder: the shell's reader is never asked for, nothing shows (no chip,
    /// "Reading…", or "take a screenshot, ⌃V" hint), the draft is as typed; with the privacy switch on and off.
    @Test(arguments: ["com.tinyspeck.slackmacgap", "com.google.Chrome", "com.apple.finder"], [true, false])
    func theSessionNeverAsksTheShellToRead(app: String, privacySwitch: Bool) {
        let asked = Locked(initialState: 0)
        var config = Config.default
        config.uiLanguage = "en"
        config.agentPageContext = privacySwitch
        let fixed = config
        var services = SessionServices(loadSettings: { fixed })
        let read = slack
        services.frontContext = { _ in
            asked.withLock { $0 += 1 }
            return { read }
        }
        services.levelOne = { .engine(FakeEngine()) }
        let host = FakeHost(services: services)
        host.app = app
        host.focus()
        host.composer.setInputMode(.english)
        for typed in ["question", ""] {
            host.press(FakeHost.at)
            host.type(typed)
            if !typed.isEmpty { host.press(FakeHost.tab) }
            host.type("summarize this")
            host.type(" ")
            #expect((typed.isEmpty ? host.composer.oneAt?.text : host.composer.draft)?.contains("summarize this") == true, "the draft was typed (\(typed.isEmpty ? "one @" : typed)): \(host.composer.draft)")
            // A short wait: the reader is asked for on the key itself (`asked`), so nothing is left to come; a long one would hold
            // a pool thread for the full default 10 s per case, and 12 such cases starve the work of the tests beside them.
            #expect(host.settle(timeout: 0.3) { asked.withLock { $0 } > 0 || host.composer.attachment != nil } == false)
            #expect(asked.withLock { $0 } == 0 && host.composer.attachment == nil, "\(app) \(typed)")
            let shown = ([host.noticeAlone, host.panel?.detail].compactMap { $0 } + (host.panel?.header ?? [])).joined(separator: "\n")
            for word in ["Reading", "读取", "screenshot", "截图", "conversation", "对话", "Page:", "网页："] {
                #expect(!shown.contains(word), "\(app) \(typed): \(shown)")
            }
            host.press(FakeHost.escape)
            host.press(FakeHost.escape)
        }
    }

    /// `@agent` in Chrome takes the page along, as in 0.7.6 (it is the privacy switch's, never the window in front's).
    @Test func agentInChromeTakesThePageAlong() {
        let started = Locked<[String]>(initialState: [])
        var config = Config.default
        config.uiLanguage = "en"
        config.claudeInBackground = false  // runs in Terminal (`runInTerminal`)
        let fixed = config
        var services = SessionServices(loadSettings: { fixed })
        services.page = { _ in
            PageSource(wake: {}, release: {}) {
                { PageContext(url: "https://example.com/build/7", title: "Build 7", visible: "Step 3 failed: missing key") }
            }
        }
        services.runInTerminal = { _, prompt in started.withLock { $0.append(prompt) } }
        services.levelOne = { .engine(FakeEngine()) }
        services.programInstalled = { _ in true }
        let host = FakeHost(services: services)
        host.app = "com.google.Chrome"
        host.focus()
        host.composer.setInputMode(.english)
        host.press(FakeHost.at)
        host.type("age")
        host.press(FakeHost.tab)
        host.type("fix this")
        host.press(FakeHost.enter)
        #expect(host.settle { !started.withLock { $0 }.isEmpty })
        let prompt = started.withLock { $0 }.first ?? ""
        #expect(prompt.contains("fix this") && prompt.contains("Step 3 failed"), "the page went along: \(prompt)")
    }

    /// `@reply` with nothing selected or pasted takes the page where the shell says it applies, and `@agent` too.
    @Test func replyTakesThePageWhereItApplies() {
        let c = composer()
        c.pageContextApplies = { true }
        draft(c, "reply", "politely decline")
        #expect(c.replyTakesPage && c.attachment == nil)
    }

    // MARK: - What a Chrome page gives @agent and @reply (#275: the reply box's thread or pane, never the page around it)

    /// The caret in the reply box of an open email: `@agent`'s and `@reply`'s page layers hold the thread, never the inbox's
    /// rows or the navigation; a page with no message box is the visible page, as before.
    @Test func theChromePageIsTheRepliesThreadOnly() {
        let read = PageContext.make(page: Self.mail(), url: "https://mail.example.com/#inbox/1", title: "Re: Plan - Mail",
                                    selection: nil, viewport: Self.window)
        let agent = read.prompt(request: "@agent summarize"), reply = Prompt.replyMessage("draft", page: read)
        for sent in [agent, reply] {
            #expect(sent.contains("THREAD-BODY-2") && sent.contains("<thread>") && !sent.contains("<visible>"))
            for part in ["INBOX-ROW", "NAV-LABEL"] { #expect(!sent.contains(part), "\(part)") }
        }
        let whole = PageContext.make(page: Self.mail(focused: false), url: "u", title: "t", selection: nil, viewport: Self.window)
        #expect(whole.layers().joined().contains("INBOX-ROW-01") && !whole.layers().joined().contains("<thread>"))
    }

    // MARK: - Settings

    /// The privacy switch (`agentPageContext`, as before) says what it did in 0.7.6, the Chrome page `@agent` and `@reply`
    /// take, in the Mac's document in both languages; with the feature on it says the window in front.
    @Test func settingsWordsThePrivacySwitchAsRelease076Did() throws {
        func label(_ language: String) throws -> String {
            let folder = TestScratch.temporary("front-off-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("config.json")
            try Data(#"{"uiLanguage": "\#(language)"}"#.utf8).write(to: url)
            let library = PluginLibrary(directory: folder.appendingPathComponent("plugins", isDirectory: true))
            let service = SettingsService(store: SettingsStore(configURL: url), platform: .mac, library: library)
            return try #require(service.document().field("agentPageContext")).label
        }
        #expect(try label("en") == "@agent and @reply take the Chrome page along")
        #expect(try label("zh") == "@agent 和 @reply 带上 Chrome 里的网页")
        let on = try Features.$frontContextInTests.withValue(true) { try label("en") }
        #expect(on == "@ reads the window in front and the Chrome page")
    }
}

// MARK: - The page of a mail web app, as PageScopeTests measures it (placeholder text only)

extension FrontContextOffTests {
    static let window = CGRect(x: 0, y: 34, width: 1470, height: 922)

    static func filler(_ marker: String, _ count: Int) -> String {
        String((marker + " " + String(repeating: "lorem ipsum dolor sit amet ", count: count / 27 + 1)).prefix(count - 1)) + "."
    }

    /// The navigation and the inbox's table before the open thread, then its messages and the reply box.
    static func mail(focused: Bool = true) -> PageNode {
        var y: CGFloat = 40
        func frame() -> CGRect {
            defer { y += 20 }
            return CGRect(x: 20, y: y, width: 900, height: 16)
        }
        func text(_ words: String) -> PageNode { PageNode(role: "AXStaticText", value: words, frame: frame()) }
        func group(_ children: [PageNode], subrole: String? = nil, id: String? = nil, role: String = "AXGroup") -> PageNode {
            PageNode(role: role, subrole: subrole, domID: id, children: children)
        }
        let navigation = group(["Compose", "Inbox 12", "Sent"].map { text("NAV-LABEL \($0)") }, subrole: "AXLandmarkNavigation")
        let inbox = group([group((1...18).map { row in
            group([group([text(filler(String(format: "INBOX-ROW-%02d", row), 360))], role: "AXCell")], role: "AXRow")
        }, role: "AXTable")], subrole: "AXTabPanel")
        let messages = (1...3).map {
            group([text(String(format: "THREAD-MSG-2%d Sender", $0)), text(filler(String(format: "THREAD-BODY-2%d", $0), 180))])
        }
        let box = PageNode(role: "AXTextArea", label: "Message Body", value: "", focused: focused, frame: frame())
        let replyForm = group([text("REPLY-FORM To: Recipient Example"), group([box])], subrole: "AXLandmarkRegion", id: "reply-form")
        let thread = group(messages + [group([replyForm])], id: "thread")
        let main = group([inbox, group([group([thread])], id: "thread-outer")], subrole: "AXLandmarkMain", id: "main")
        return PageNode(role: "AXWebArea", frame: window, children: [navigation, group([group([main])])])
    }
}
