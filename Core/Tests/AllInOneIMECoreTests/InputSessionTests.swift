import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// A text field's session (`InputSession`) driven as a shell drives it (`FakeHost`): keys with what the field says
/// around them, the outputs applied to a field of the test's own, the session's work answered on the test's thread. What
/// the Mac's self-test checks of its input controller, here on every platform, without librime, a model or the system:
/// `FakeEngine` for pinyin, stand-ins for programs, notes, reminders, searches and the web page.
///
/// The session sets the process's interface language from its settings (English here): each test runs while it is held
/// (`withInterfaceLanguage`).
@Suite(.serialized)
struct InputSessionTests {
    @Test func handingOffDoesNotWaitOnTheKeyThread() async {
        let entered = Locked(initialState: false)
        let released = Locked(initialState: false)
        let host = host {
            $0.continueClaudeSession = { _ in
                entered.withLock { $0 = true }
                _ = await Timing.eventually(within: 3) { released.withLock { $0 } }
            }
        }
        let started = Date()
        host.session.perform([.continueClaudeSession(followUp: "next")])
        #expect(Date().timeIntervalSince(started) < 0.1)
        #expect(await Timing.eventually(within: 2) { entered.withLock { $0 } })
        released.withLock { $0 = true }
    }

    /// `@question` picked while a CLI is the AI: its process starts ahead, off the key's thread, and nothing there reads
    /// the settings (the Mac's are the main thread's, `LiveConfig`): they're read on the key's thread before.
    @Test func theQuestionPrewarmReadsNoSettingsOffTheKeyThread() async throws {
        let folder = TestScratch.temporary("prewarm-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let fake = FakeClaude()
        let claude = ClaudeSessionManager(launcher: fake, store: ClaudeSessionStore(directory: folder), userSettings: { nil })
        defer { claude.stop() }
        let settings = Settings()
        settings.config.provider = .apple
        settings.config.questionBackend = QuestionBackend(.claude)
        let converter = Converter(loadConfig: { settings.config }, appleModel: StubAppleModel(answer: ["P"]),
                                  questionSessions: [.claude: claude])
        // The key's thread: this one, until the key is handled (synchronous code stays on its thread).
        let keyThread = Locked<UInt?>(initialState: threadID())
        let elsewhere = Locked(initialState: 0)
        let host = host(settings) { services in
            let load = services.loadSettings
            services.loadSettings = {
                if keyThread.withLock({ $0 }) != threadID() { elsewhere.withLock { $0 += 1 } }
                return load()
            }
            services.converter = converter
        }
        host.composer.setInputMode(.english)
        pick("que", in: host)
        keyThread.withLock { $0 = nil }
        #expect(await Timing.eventually(within: 10) { fake.processes.count == 1 }, "its process started ahead")
        #expect(elsewhere.withLock { $0 } == 0, "the settings read off the key's thread")
    }

    /// The settings the session reads: pinyin first, Shift to English; English then Chinese to translate into; English
    /// interface; `@agent` in a terminal, not in the background.
    final class Settings: @unchecked Sendable {
        var config: Config
        init() {
            config = .default
            config.uiLanguage = "en"
            config.setOrder([Language.chinese, .english])
            config.setOrder([OutputLanguage.english, .chinese])
            config.claudeInBackground = false
        }
    }

    /// A session in a field that has the focus, with `adjust`'s services (programs installed, by default).
    func host(_ settings: Settings = Settings(), composer: Composer = Composer(),
              _ adjust: (inout SessionServices) -> Void = { _ in }) -> FakeHost {
        let engine = FakeEngine()
        var services = SessionServices(loadSettings: { settings.config })
        services.levelOne = { .engine(engine) }
        services.programInstalled = { _ in true }
        adjust(&services)
        let host = FakeHost(services: services, composer: composer)
        host.focus()
        return host
    }

    /// `@js` stand-in: what it prints for any code (`SessionServices.runProgram`).
    static func printing(_ text: String, after delay: Duration = .zero) -> @Sendable (CustomCommand, String) -> AsyncThrowingStream<ConversionUpdate, Error> {
        { _, _ in
            AsyncThrowingStream { continuation in
                let task = Task {
                    if delay > .zero { try? await Task.sleep(for: delay) }
                    continuation.yield(ConversionUpdate(result: ConversionResult(versions: [CandidateLine(text)]), rawText: text,
                                                        isFinal: true, elapsed: 0.1, firstTokenLatency: nil, fromCache: false))
                    continuation.finish()
                }
                continuation.onTermination = { _ in task.cancel() }
            }
        }
    }

    /// Picks `command` from the list ("@" and its first letters, Tab).
    func pick(_ letters: String, in host: FakeHost) {
        host.press(FakeHost.at)
        host.type(letters)
        host.press(FakeHost.tab)
    }

    func inEnglish(_ body: () throws -> Void) async rethrows { try await withInterfaceLanguage("en", body) }

    // MARK: - Keys

    @Test func idleKeysGoToTheApp() async {
        await inEnglish {
            let host = host()
            #expect(!host.press(KeyEvent(keyCode: 0x12, characters: "1")), "a digit")
            #expect(!host.press(KeyEvent(keyCode: 0x08, characters: "c", modifiers: .command)), "⌘C")
            #expect(!host.press(FakeHost.enter), "⏎")
            #expect(host.press(KeyEvent(keyCode: 0x2B, characters: ",")) && host.document == "，", "',' types a Chinese comma (\(host.document))")
        }
    }

    @Test func pinyinIsMarkedThenPicked() async {
        await inEnglish {
            let host = host()
            host.type("nihao")
            #expect(host.preedit == "nihao" && host.composer.isComposing)
            #expect(host.panel?.rows.map(\.text).prefix(2) == ["你好", "拟好"], "the candidates in the panel")
            host.press(FakeHost.space)
            #expect(host.document == "你好" && host.preedit.isEmpty && host.panel == nil)
            host.type("nihao")
            host.press(FakeHost.enter)
            #expect(host.document == "你好nihao", "⏎ inserts the letters (\(host.document))")
        }
    }

    @Test func atOpensTheCommandList() async {
        await inEnglish {
            let host = host()
            host.press(FakeHost.at)
            #expect(host.preedit == "@" && host.panel?.rows.first.map { !$0.text.hasPrefix("@") && !$0.text.isEmpty } == true)
            host.type("i")
            host.press(FakeHost.enter)
            #expect(host.preedit == "improve › " && host.composer.draft == "@improve ", "@i ⏎ picks @improve (\(host.preedit))")
        }
    }

    @Test func atRightAfterAWordIsText() async {
        await inEnglish {
            let host = host()
            host.composer.setInputMode(.english)
            for character in "bob@" {
                let key = character == "@" ? FakeHost.at : KeyEvent(keyCode: 0, characters: String(character))
                if !host.press(key) { host.document += String(character) }  // the app types it
            }
            #expect(host.document == "bob@" && !host.composer.isComposing, "no command list after a word (\(host.preedit))")
            host.document += " "
            if !host.press(FakeHost.at) { host.document += "@" }
            #expect(host.document == "bob@ @" && host.composer.draft.isEmpty, "after a space too: only the start opens the list")
            host.document += "\n"
            host.press(FakeHost.at)
            #expect(host.composer.draft == "@", "on a line of its own it opens")
        }
    }

    // MARK: - Secure input and the field

    @Test func secureInputLetsKeysThrough() async {
        await inEnglish {
            let host = host()
            host.secure = true
            #expect(!host.press(KeyEvent(keyCode: 0, characters: "a")) && host.preedit.isEmpty && !host.composer.isComposing)
            #expect(host.session.notice == "Secure input: the input method is paused, keys go straight in")
            host.secure = false
            host.type("ni")
            host.secure = true
            #expect(!host.press(KeyEvent(keyCode: 2, characters: "d")), "a key passes through once it turns on")
            #expect(host.document == "ni" && host.preedit.isEmpty, "the pending letters go in as typed (\(host.document))")
        }
    }

    /// The secure input notice is in the session's interface language (its messages, from its settings), as its other
    /// notices are: not in the process's, which may be another one's meanwhile.
    @Test func secureInputNoticeIsInTheSessionsLanguage() async {
        await inEnglish {
            let host = host()
            host.secure = true
            inInterfaceLanguage("zh") { _ = host.press(KeyEvent(keyCode: 0, characters: "a")) }
            #expect(host.session.notice == "Secure input: the input method is paused, keys go straight in",
                    "English settings: English (\(host.session.notice ?? "-"))")
            let chinese = Settings()
            chinese.config.uiLanguage = "zh"
            let other = self.host(chinese)
            other.secure = true
            inInterfaceLanguage("en") { _ = other.press(KeyEvent(keyCode: 0, characters: "a")) }
            #expect(other.session.notice == "安全输入中：输入法暂停，按键直接输入", "Chinese settings: Chinese (\(other.session.notice ?? "-"))")
        }
    }

    /// A notice is up until its own timer fires or a newer notice takes its place, as the Mac's controller had it before
    /// the session (0.6.5.1): composing again once secure input is off (the notice on the panel's footer, over what is
    /// there) and committing leave the secure input notice up; an older notice's timer leaves the newer one.
    @Test func secureInputNoticeGoesWithItsTimer() async {
        await inEnglish {
            let host = host()
            let notice = Composer.Messages.english.secureInputPaused
            host.secure = true
            host.press(KeyEvent(keyCode: 0, characters: "a"))
            host.secure = false
            host.type("ni")
            host.secure = true
            host.press(KeyEvent(keyCode: 2, characters: "d"))  // said again: secure input came on again
            host.secure = false
            #expect(host.timers.count == 2 && host.session.notice == notice, "\(host.timers)")
            host.send(.timer(host.timers[0]))
            #expect(host.session.notice == notice, "the first notice's timer leaves the second")
            host.type("nihao")
            #expect(host.panel?.detail == notice, "on the panel while composing (\(host.panel?.detail ?? "-"))")
            host.send(.commit)
            // The app ends the composition (a click): the pinyin goes, nothing of it in (#116).
            #expect(host.session.notice == notice && host.document == "ni", "committing leaves it (\(host.document))")
            host.type("nihao")
            host.fireTimers()
            #expect(host.session.notice == nil && host.panel != nil && host.panel?.detail != notice,
                    "its timer takes it down; the panel shows again without it (\(host.panel?.detail ?? "-"))")
        }
    }

    /// What is being typed shows only in the panel's input line, with its caret, never in the field (the owner,
    /// 2026-11-15): pinyin, a command's draft, Code's word; the field gets text only when something goes in.
    @Test func whatIsTypedShowsOnlyInThePanel() async {
        await inEnglish {
            let host = host()
            host.document = "Hi "
            host.type("nihao")
            #expect(host.preedit == "nihao" && host.panel?.input?.caret == 5 && host.document == "Hi ", "\(host.preedit)")
            host.press(KeyEvent(keyCode: VirtualKey.space, characters: " "))
            #expect(host.document == "Hi 你好" && host.preedit.isEmpty && host.panel == nil, "\(host.document) | \(host.preedit)")
            // A command's draft (on a line of its own: only there does the magic key open the list): in the input line, the
            // panel with it.
            host.document += "\n"
            host.composer.setInputMode(.english)
            host.type("@improve ok")
            #expect(host.preedit == "improve › ok" && host.document == "Hi 你好\n", "\(host.preedit)")
            // The app empties the field meanwhile: nothing of ours is there, and the draft is kept.
            host.document = ""
            host.type("!")
            #expect(host.preedit == "improve › ok!" && host.document.isEmpty, "\(host.preedit)")
        }
    }

    /// Leaving the field while pinyin is typed puts nothing of it in and hides the panel, the same in every app (the
    /// owner, 2026-11-15; #116). The app's commit (a click) drops it: the next key starts afresh. The field losing the
    /// focus without a click keeps it for the field (#180): back there it is as it was, and typing goes on.
    @Test(arguments: [SessionEvent.commit, .blur]) func leavingMidCompositionPutsNothingIn(_ leaving: SessionEvent) async {
        await inEnglish {
            let host = host()
            host.document = "Hi "
            host.type("nihao")
            #expect(host.preedit == "nihao" && host.panel != nil)
            host.send(leaving)
            #expect(host.document == "Hi " && host.preedit.isEmpty && host.panel == nil, "\(host.document)")
            var kept = false
            if case .blur = leaving { kept = true }
            #expect(host.composer.isComposing == kept)
            host.focus()
            #expect(host.preedit == (kept ? "nihao" : "") && (host.panel != nil) == kept, "\(host.preedit)")
            host.type("wo")
            #expect(host.preedit == (kept ? "nihaowo" : "wo"), "\(host.preedit)")
            #expect(host.document == "Hi ")
        }
    }

    /// A draft kept on a blur (#180) goes, nothing of it in, once another field takes the focus, the session closes or
    /// the app ends the composition; a click while the focus is elsewhere leaves it; a key with no focus told shows it.
    @Test func aKeptDraftGoesWithAnotherFieldAndStaysThroughAClickElsewhere() async {
        await inEnglish {
            for ending in [SessionEvent.focus(FieldInfo(app: "com.example.other")), .close, .commit, .cancel] {
                let host = host()
                host.type("nihao")
                host.send(.blur)
                host.send(ending)
                #expect(!host.composer.isComposing && host.document.isEmpty && host.panel == nil, "\(ending)")
            }
            let host = host()
            host.type("nihao")
            host.send(.blur)
            host.send(.blur)
            host.send(.pointerDown)
            #expect(host.composer.isComposing && host.panel == nil && host.document.isEmpty)
            host.type("wo")
            #expect(host.preedit == "nihaowo" && host.panel != nil, "\(host.preedit)")
        }
    }

    /// The app cancelled the composition (IMK's `cancelComposition`): nothing goes in, neither the pinyin nor the draft
    /// before it, and the panel goes.
    @Test func aCancelledCompositionPutsNothingIn() async {
        await inEnglish {
            let host = host()
            host.composer.setInputMode(.english)
            host.type("@question why ")
            host.composer.setInputMode(.chinese)
            host.type("nihao")
            #expect(host.composer.isComposing && host.panel != nil)
            host.send(.cancel)
            #expect(host.document.isEmpty && host.preedit.isEmpty && host.panel == nil, "\(host.document)")
            #expect(!host.composer.isComposing)
        }
    }

    /// A mouse down outside the input method's windows (contract v1.4): whatever is being typed goes, nothing of it in
    /// (the pinyin, a command's draft), and the panel goes; the next key starts afresh.
    @Test func aClickLeavesNothing() async {
        await inEnglish {
            let host = host()
            host.document = "Hi\n"
            host.type("nihao")
            host.send(.pointerDown)
            #expect(host.document == "Hi\n" && host.preedit.isEmpty && host.panel == nil, "\(host.document)")
            host.composer.setInputMode(.english)
            host.type("@improve ok")
            #expect(host.preedit == "improve › ok")
            host.send(.pointerDown)
            #expect(host.document == "Hi\n" && host.preedit.isEmpty && host.panel == nil && !host.composer.isComposing, "\(host.document)")
            host.composer.setInputMode(.chinese)
            host.type("wo")
            #expect(host.preedit == "wo", "the next key starts afresh")
        }
    }

    @Test func fieldWantsWhatAKeyMayNeed() async {
        await inEnglish {
            let host = host()
            let a = KeyEvent(keyCode: 0, characters: "a")
            #expect(host.session.fieldWants(for: a, given: FieldContext()) == [.secure], "first whether anything is composed")
            #expect(host.session.fieldWants(for: a, given: FieldContext(read: .secure)) == [.secure], "then nothing else at idle")
            #expect(host.session.fieldWants(for: FakeHost.at, given: FieldContext(read: .secure)) == [.secure, .passwordField, .beforeCaret],
                    "\"@\" may start a command: first whether it's a password field and what is before the caret, nothing else")
            host.send(.passwordField(false, focus: host.session.fieldSession))
            #expect(host.session.fieldWants(for: FakeHost.at, given: FieldContext(read: .secure)) == [.secure, .beforeCaret, .selectedRange],
                    "\"@\" may start a command: where it is")
            let atStart = FieldContext(read: [.secure, .beforeCaret, .selectedRange], beforeCaret: .nothing)
            #expect(host.session.fieldWants(for: FakeHost.at, given: atStart) == [.secure, .beforeCaret, .selectedRange, .selection],
                    "\"@\" may start a command on the selection")
            host.type("ni")
            #expect(host.session.fieldWants(for: a, given: FieldContext(read: .secure)) == [.secure], "composing: nothing is marked to check")
        }
    }

    @Test func atReadsTheFieldOnlyWhereItMayStartACommand() async {
        await inEnglish {
            func at(_ host: FakeHost) -> FieldContext.Parts {
                host.session.fieldWants(for: FakeHost.at, given: FieldContext(read: .secure))
            }
            // Pinyin being typed: "@" goes to the engine.
            let pinyin = host()
            pinyin.type("ni")
            #expect(!at(pinyin).contains(.selection), "\(at(pinyin))")
            // A command written on the selection: "@" goes into its text.
            let selected = host()
            selected.document = "hello world"
            selected.selection = 6..<11
            pick("i", in: selected)
            #expect(selected.composer.draftInPanel && !at(selected).contains(.selection), "\(at(selected))")
            // No engine yet (librime deploying): the key goes to the app.
            let starting = host { $0.levelOne = { .starting } }
            #expect(starting.composer.engine == nil && at(starting) == [.secure], "\(at(starting))")
        }
    }

    @Test func nothingIsReadInAPasswordField() async {
        await inEnglish {
            let host = host()
            // "@" would have the selection read; secure input on for the key's app: nothing but that.
            #expect(host.session.fieldWants(for: FakeHost.at, given: FieldContext(read: .secure, secure: true)) == [.secure])
            // `@reply` written, and a key that runs it: its text would be read…
            pick("rep", in: host)
            #expect(host.composer.draftCommand == .reply, "\(host.composer.draft)")
            #expect(host.session.fieldWants(for: FakeHost.enter, given: FieldContext(read: .secure)).contains(.text))
            // …but not in a field the shell says is a password field (Windows').
            host.send(.focus(FieldInfo(app: host.app, secure: true)))
            #expect(host.session.fieldWants(for: FakeHost.enter, given: FieldContext(read: .secure)) == [.secure])
            #expect(host.session.fieldWants(for: FakeHost.at, given: FieldContext(read: .secure)) == [.secure])
        }
    }

    // MARK: - Level two

    @Test func aRequestsResultGoesIn() async {
        await inEnglish {
            let host = host { $0.runProgram = Self.printing("42") }
            pick("js", in: host)
            host.composer.setInputMode(.english)
            host.type("6*7")
            host.press(FakeHost.enter)
            #expect(host.settle { host.composer.phase == .choosing })
            #expect(host.composer.choices.contains { $0.text == "42" }, "\(host.composer.choices.map(\.text))")
            host.press(FakeHost.enter)
            #expect(host.document.hasSuffix("42") && host.preedit.isEmpty, "\(host.document)")
        }
    }

    @Test func resultsAreTypedOutWhereTheSettingsSay() async {
        await inEnglish {
            let settings = Settings()
            settings.config.typeOut = true
            let host = host(settings) { $0.runProgram = Self.printing("42") }
            pick("js", in: host)
            host.composer.setInputMode(.english)
            host.type("6*7")
            host.press(FakeHost.enter)
            #expect(host.settle { host.composer.phase == .choosing })
            host.press(FakeHost.enter)
            #expect(host.typedOut == ["42"], "\(host.typedOut)")
        }
    }

    @Test func secureInputRefusesRequests() async {
        await inEnglish {
            let ran = Locked(initialState: 0)
            let host = host {
                $0.secureInputActive = { true }
                $0.runProgram = { command, input in
                    ran.withLock { $0 += 1 }
                    return Self.printing("42")(command, input)
                }
            }
            pick("js", in: host)
            host.composer.setInputMode(.english)
            host.type("6*7")
            host.press(FakeHost.enter)
            #expect(host.composer.phase == .failed("Secure input is on (a password field or the lock screen): the command was not run"),
                    "\(host.composer.phase)")
            #expect(ran.withLock { $0 } == 0, "the program never ran")
        }
    }

    @Test func anAppWithoutAIRefusesIt() async {
        await inEnglish {
            let settings = Settings()
            settings.config.appProfiles = ["com.example.chat": AppProfile(noAI: true)]
            let host = FakeHost(services: SessionServices(loadSettings: { settings.config }))
            host.session.services.levelOne = { .engine(FakeEngine()) }
            host.app = "com.example.chat"
            host.focus()
            #expect(host.composer.aiRefusal() == InputSession.aiRefusal)
            host.app = "com.example.mail"
            host.focus()
            #expect(host.composer.aiRefusal() == nil, "another app may use AI")
        }
    }

    @Test func aNewerRequestDropsTheOldOnesAnswer() async {
        await inEnglish {
            let host = host { $0.runProgram = Self.printing("42", after: .milliseconds(100)) }
            pick("js", in: host)
            host.composer.setInputMode(.english)
            host.type("6*7")
            host.press(FakeHost.enter)
            host.press(FakeHost.escape)  // back to the draft: the request stops
            #expect(!host.settle(timeout: 0.3) { host.composer.phase == .choosing }, "its answer counts no more")
            #expect(host.composer.draft == "@js 6*7", "\(host.composer.draft)")
        }
    }

    @Test func anAnswerOfWorkStoppedSinceIsDroppedEvenForTheSameText() async {
        await inEnglish {
            // The first search answers at once; the later ones once the test lets them.
            let (later, go) = (Locked(initialState: false), Locked(initialState: false))
            let host = host {
                $0.loadContacts = {
                    guard later.withLock({ $0 }) else { return [Contact(name: "Ann Old", handles: ["+1 555 0100"])] }
                    while !go.withLock({ $0 }), !Task.isCancelled { try? await Task.sleep(for: .milliseconds(10)) }
                    return [Contact(name: "Ann New", handles: ["+1 555 0101"])]
                }
            }
            host.composer.setInputMode(.english)
            pick("ime", in: host)
            host.type("a")
            // "a"'s answer is in, not handed over yet; meanwhile "an", then "a" again: another search for the same text,
            // which the composer can't tell from the first.
            #expect(host.waitForAnswer { if case .task(_, .recipients(_, _, "a")) = $0 { true } else { false } })
            later.withLock { $0 = true }
            host.type("n")
            host.press(KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}"))
            #expect(host.composer.recipientQuery == "a", "\(host.composer.recipientQuery ?? "-")")
            host.settle(timeout: 0.3) { false }
            #expect(host.composer.currentRecipients.isEmpty, "the stopped search's answer counts no more (\(host.composer.currentRecipients))")
            go.withLock { $0 = true }
            #expect(host.settle { host.composer.currentRecipients.first?.name == "Ann New" }, "the search now does")
        }
    }

    @Test func nothingCountsOnceTheSessionIsClosed() async {
        await inEnglish {
            // A request on its way.
            let host = host { $0.runProgram = Self.printing("42", after: .milliseconds(100)) }
            pick("js", in: host)
            host.composer.setInputMode(.english)
            host.type("6*7")
            host.press(FakeHost.enter)
            host.send(.close)
            #expect(!host.settle(timeout: 0.4) { host.composer.phase == .choosing }, "its answer counts no more")
            // Recipients being looked up.
            let typing = self.host { $0.loadContacts = { [Contact(name: "Ann Lee", handles: ["+1 555 0100"])] } }
            typing.composer.setInputMode(.english)
            pick("ime", in: typing)
            typing.type("ann")
            typing.send(.close)
            #expect(!typing.settle(timeout: 0.4) { !typing.composer.currentRecipients.isEmpty }, "nor theirs")
        }
    }

    @Test func aFieldFocusedAgainAfterItsSessionClosedWorksAsBefore() async {
        await inEnglish {
            let host = host { $0.runProgram = Self.printing("42") }
            host.send(.close)
            host.focus()
            pick("js", in: host)
            host.composer.setInputMode(.english)
            host.type("6*7")
            host.press(FakeHost.enter)
            #expect(host.settle(timeout: 5) { host.composer.phase == .choosing }, "its request answers (\(host.composer.phase))")
            #expect(host.composer.choices.contains { $0.text == "42" }, "\(host.composer.choices.map(\.text))")
        }
    }

    // MARK: - The selection

    @Test func aCommandOnTheSelectionReplacesIt() async {
        await inEnglish {
            let host = host { $0.runProgram = Self.printing("42") }
            host.document = "Total: 6*7 apples"
            host.selection = 7..<10
            pick("js", in: host)
            #expect(host.composer.draftInPanel && host.marked.isEmpty && host.preedit == "js › ", "written in the panel: the field keeps its selection")
            host.press(FakeHost.enter)
            #expect(host.settle { host.composer.phase == .choosing })
            host.press(FakeHost.enter)
            #expect(host.document == "Total: 42 apples", "\(host.document)")
        }
    }

    @Test func aSelectionMovedGivesTheCommandUp() async {
        await inEnglish {
            let host = host()
            host.document = "hello world"
            host.selection = 6..<11
            pick("i", in: host)
            #expect(host.composer.draftInPanel)
            host.selection = 0..<5  // a click
            host.press(KeyEvent(keyCode: 0, characters: "a"))
            #expect(!host.composer.draftInPanel && host.preedit == "a", "given up; the key types as usual (\(host.preedit))")
        }
    }

    // MARK: - Notices, the clipboard

    @Test func aNoticeExpiresOnItsTimer() async {
        await inEnglish {
            let host = host()
            host.secure = true
            host.press(KeyEvent(keyCode: 0, characters: "a"))
            #expect(host.noticeAlone != nil && host.timers.count == 1)
            host.fireTimers()
            #expect(host.session.notice == nil && host.panel == nil && host.noticeAlone == nil)
        }
    }

    @Test func theClipboardIsReadOnceTheKeyIsAnswered() async {
        await inEnglish {
            let host = host()
            pick("i", in: host)
            host.clipboard = .text("hello there")
            #expect(host.press(FakeHost.controlV))
            #expect(host.outputs.contains { if case .readClipboard = $0 { true } else { false } }, "read once the key is answered")
            #expect(host.preedit == "improve › hello there", "\(host.preedit)")
        }
    }

    @Test func theClipboardIsntTakenDuringSecureInput() async {
        await inEnglish {
            /// ⌃V in an `@improve` draft, the clipboard answered after `meanwhile`: the draft then.
            func paste(_ adjust: (inout SessionServices) -> Void = { _ in }, meanwhile: (FakeHost) -> Void) -> String {
                let host = host(Settings(), adjust)
                pick("i", in: host)
                let asked = host.session.handle(.key(FakeHost.controlV, host.context)).outputs
                guard let id = asked.lazy.compactMap({ if case let .readClipboard(id) = $0 { id } else { nil } }).first else {
                    Issue.record("the clipboard isn't asked for: \(asked)")
                    return ""
                }
                meanwhile(host)
                host.send(.clipboard(.text("hunter2"), id: id))
                return host.composer.draft
            }
            #expect(paste(meanwhile: { _ in }).hasSuffix("hunter2"), "taken in otherwise")
            let secure = Locked(initialState: false)
            #expect(!paste({ $0.secureInputActive = { secure.withLock { $0 } } }, meanwhile: { _ in secure.withLock { $0 = true } })
                .contains("hunter2"), "secure input came on (a password prompt)")
            #expect(!paste(meanwhile: { $0.send(.focus(FieldInfo(app: $0.app, secure: true))) }).contains("hunter2"),
                    "a password field")
        }
    }

    // MARK: - Notes and reminders

    /// Saves what it's given, or fails with `failure` (`SessionServices.noteDestination`).
    struct StandInNotes: NoteDestination {
        let saved: Locked<[String]>
        var failure: (any Error)?
        var name: String { "Stand-in" }
        var leavesDevice: Bool { false }
        func save(_ draft: NoteDraft) async throws -> SavedNoteRef {
            if let failure { throw failure }
            saved.withLock { $0.append(draft.text) }
            return SavedNoteRef(id: nil, title: draft.title)
        }
        func check() async throws -> String { "ok" }
    }

    @Test func aNoteIsSavedAndSaysWhere() async {
        await inEnglish {
            let saved = Locked<[String]>(initialState: [])
            let host = host { $0.noteDestination = { _ in StandInNotes(saved: saved) } }
            host.composer.setInputMode(.english)  // letters, not pinyin
            pick("no", in: host)
            host.type("milk")
            host.press(FakeHost.enter)
            #expect(host.session.notice == "Saving to Stand-in…")
            #expect(host.settle { host.session.notice == "Saved to Stand-in" }, "\(host.session.notice ?? "-")")
            #expect(saved.withLock { $0 } == ["milk"] && host.document.isEmpty)
        }
    }

    @Test func aNoteNotSavedComesBack() async {
        await inEnglish {
            let saved = Locked<[String]>(initialState: [])
            let host = host {
                $0.noteDestination = { _ in StandInNotes(saved: saved, failure: NoteError.notionRefused(code: "unauthorized")) }
                $0.needsTheUser = { _ in true }
            }
            host.composer.setInputMode(.english)  // letters, not pinyin
            pick("no", in: host)
            host.type("milk")
            host.press(FakeHost.enter)
            #expect(host.settle { host.composer.draft == "@note milk" }, "back in the draft (\(host.composer.draft))")
            #expect(host.copied == ["milk"] && host.session.notice?.hasPrefix("The text is on the clipboard too. ") == true,
                    "\(host.copied) \(host.session.notice ?? "-")")
        }
    }

    /// Left, and maybe focused again: the field the save came from is gone either way.
    @Test(arguments: [false, true]) func aSaveOutcomeAfterTheFieldWasLeftGoesElsewhere(focusedAgain: Bool) async {
        await inEnglish {
            let saved = Locked<[String]>(initialState: [])
            let host = host {
                $0.noteDestination = { _ in StandInNotes(saved: saved, failure: NoteError.notionTrouble(status: 500)) }
            }
            host.composer.setInputMode(.english)  // letters, not pinyin
            pick("no", in: host)
            host.type("milk")
            host.press(FakeHost.enter)
            host.send(.blur)
            if focusedAgain { host.focus() }
            #expect(host.settle { !host.noticesElsewhere.isEmpty })
            #expect(host.copied == ["milk"] && host.noticesElsewhere.first?.hasPrefix("Not saved; the text is on the clipboard. ") == true,
                    "\(host.noticesElsewhere)")
        }
    }

    @Test func aReminderIsReadThenAdded() async {
        await inEnglish {
            let added = Locked<[ReminderDraft]>(initialState: [])
            let draft = ReminderDraft(title: "Call Ann")
            let host = host {
                $0.parseReminder = { _ in draft }
                $0.addReminder = { reminder in added.withLock { $0.append(reminder) } }
            }
            host.composer.setInputMode(.english)  // letters, not pinyin
            pick("rem", in: host)
            host.type("call Ann")
            host.press(FakeHost.enter)
            #expect(host.composer.phase == .choosing && host.panel?.rows.first?.text == "Call Ann", "one row to confirm")
            host.press(FakeHost.enter)
            #expect(host.session.notice == "Adding to Reminders…")
            #expect(host.settle { host.session.notice == "Added to Reminders" }, "\(host.session.notice ?? "-")")
            #expect(added.withLock { $0 } == [draft])
        }
    }

    // MARK: - @open, @agent

    @Test func openFindsAndOpens() async {
        await inEnglish {
            let recorded = Locked<[String]>(initialState: [])
            let host = host {
                $0.searchFiles = { query, _ in [SearchResult(name: "notes.txt", path: "/tmp/\(query).txt")] }
                $0.recordOpen = { path in recorded.withLock { $0.append(path) } }
            }
            host.composer.setInputMode(.english)  // letters, not pinyin
            pick("ope", in: host)
            host.type("n")  // one letter: searched on ⏎ only
            host.press(FakeHost.enter)
            #expect(host.settle { host.composer.phase == .choosing })
            host.press(FakeHost.enter)
            #expect(host.opened == ["/tmp/n.txt"] && recorded.withLock { $0 } == ["/tmp/n.txt"], "\(host.opened)")
        }
    }

    @Test func agentTakesTheWebPageAlong() async {
        await inEnglish {
            let started = Locked<[String]>(initialState: [])
            let host = host {
                $0.page = { _ in
                    PageSource(wake: {}, release: {}) {
                        { PageContext(url: "https://example.com/build/7", title: "Build 7", visible: "Step 3 failed: missing key") }
                    }
                }
                $0.runInTerminal = { _, prompt in started.withLock { $0.append(prompt) } }
            }
            host.composer.setInputMode(.english)  // letters, not pinyin
            pick("age", in: host)
            host.type("fix it")
            host.press(FakeHost.enter)
            #expect(host.settle { !started.withLock { $0 }.isEmpty } && !host.session.waitsForPage)
            let prompt = started.withLock { $0 }.first ?? ""
            #expect(prompt.contains("fix it") && prompt.contains("Step 3 failed"), "the page went along (\(prompt.count) chars)")
            #expect(host.session.notice?.contains("Build 7") == true, "the notice names the page (\(host.session.notice ?? "-"))")
        }
    }

    @Test func commandsWhoseProgramIsMissingAreNotOffered() async {
        await inEnglish {
            let host = host { $0.programInstalled = { $0 != AgentKind.claude.program() } }
            #expect(host.settle { !host.composer.commands.contains(.agent) })
            #expect(host.composer.commands.contains(.js))
        }
    }

    /// A field that takes the focus has the plugins looked for again (one installed or removed shows up there), in the
    /// background where the shell can (`SessionServices.rescanPlugins`): the focus has them as last looked for at once,
    /// never looking itself (that hashes their files), and the command list takes what was found once the scan ends,
    /// through the session's events; keys before have the list as it was. Once a focus.
    @Test func aFocusLooksForThePluginsAgainInTheBackground() async {
        await inEnglish {
            /// What is installed, and what was found when the plugins were last looked for (what `plugins(false)` gives).
            final class Plugins: @unchecked Sendable {
                var installed: [InstalledPlugin] = []
                var found: [InstalledPlugin] = []
                var lookedHere = 0
                var scans: [@Sendable () -> Void] = []
            }
            let plugins = Plugins()
            let host = host { services in
                services.plugins = { rescan in
                    if rescan { (plugins.lookedHere, plugins.found) = (plugins.lookedHere + 1, plugins.installed) }
                    return plugins.found
                }
                services.rescanPlugins = { plugins.scans.append($0) }
            }
            #expect(plugins.lookedHere == 0 && plugins.scans.count == 1, "\(plugins.lookedHere) \(plugins.scans.count)")
            // One installed meanwhile: keys have the list as it was until the scan ends.
            plugins.installed = [InstalledPlugin(manifest: PluginManifest(name: "x", version: "1.0.0", minAppVersion: "0.5.0", type: .link,
                                                                          url: LinkTests.x),
                                                 directory: URL(fileURLWithPath: "/tmp/x"), isLocal: true)]
            host.press(KeyEvent(keyCode: 0, characters: "a"))
            host.press(FakeHost.escape)
            #expect(!host.composer.commands.contains { $0.name == "x" }, "\(host.composer.commands.map(\.name))")
            // The scan ends, on another thread: the command list has it, no key needed.
            let scanned = plugins.scans.removeFirst()
            plugins.found = plugins.installed
            DispatchQueue.global().async { scanned() }
            #expect(host.settle { host.composer.commands.contains { $0.name == "x" } }, "\(host.composer.commands.map(\.name))")
            // Another field: looked for again, once, in the background.
            host.focus()
            #expect(plugins.lookedHere == 0 && plugins.scans.count == 1, "\(plugins.lookedHere) \(plugins.scans.count)")
        }
    }

    // MARK: - Terminals, voice

    /// The session's messages name the keys the composer acts on (`Composer.modifierRoles`), as its panel does, whatever
    /// roles the platform's terms came with: the right Ctrl to talk, a tap of Ctrl to run, on a composer with Windows'.
    @Test func theMessagesNameTheKeysTheComposerActsOn() async {
        await inEnglish {
            var platform = Platform.current
            platform.terms = .windows
            platform.terms.roles = .mac
            Platform.$override.withValue(platform) {
                let settings = Settings(), composer = Composer()
                settings.config.actionKey = .optionTap
                composer.modifierRoles = .windows
                let host = host(settings, composer: composer)
                #expect(host.composer.messages.holdToTalk == "Hold right Ctrl to talk")
                #expect(host.composer.messages.actionKeyName == "Tap Ctrl")
                #expect(host.composer.translateModeMessages.failed("offline") == "Not translated: offline (Enter to retry)")
            }
        }
    }

    @Test func inATerminalAnArrowEndsTheListTheAtAfterIt() async {
        await inEnglish {
            let host = host()
            host.terminal = true
            host.focus()
            host.composer.setInputMode(.english)
            host.press(FakeHost.at)
            #expect(host.composer.draft == "@")
            host.press(KeyEvent(keyCode: VirtualKey.right, characters: "\u{F703}"))
            #expect(host.document == "@" && host.outputs.last == .commitAfterKey("@") && !host.composer.isComposing,
                    "the arrow only ends the list; the \"@\" goes in after the key (\(host.document))")
        }
    }

    /// The user's setting on (`Config.voiceInput`): a trial, off until turned on.
    static func voiceTurnedOn(_ services: inout SessionServices) {
        let settings = services.loadSettings
        services.loadSettings = {
            var config = settings()
            config.voiceInput = true
            return config
        }
    }

    /// With voice input on (`Features.voiceInput`): fn held on its own.
    @Test func holdingTheVoiceKeyStartsDictation() async {
        await Features.$voiceInputInTests.withValue(true) {
            await inEnglish {
                let host = host {
                    $0.voiceSupported = { true }
                    $0.isVoiceKeyHeld = { true }
                    Self.voiceTurnedOn(&$0)
                }
                host.modifiers(ModifierChange(key: .function, modifiers: .function, timestamp: 100))
                #expect(host.timers.contains { if case .voiceHold = $0 { true } else { false } }, "\(host.timers)")
                host.fireTimers()
                guard case let .startVoice(id, language)? = host.platformActions.last else {
                    Issue.record("no dictation: \(host.platformActions)")
                    return
                }
                #expect(language == .chinese)
                host.send(.voice(.text("你好", id: id)))
                host.modifiers(ModifierChange(key: .function, modifiers: [], timestamp: 101))  // let go
                #expect(host.platformActions.last == .stopVoice(id: id), "\(host.platformActions)")
                host.send(.voice(.finished("你好。", id: id)))
                #expect(host.composer.voice == .off && host.document == "你好。", "the transcript goes in (\(host.document) | \(host.preedit))")
            }
        }
    }

    /// fn with a key the input method is never handed (fn-F, fn-A and the system's other fn shortcuts): no dictation
    /// when the hold is up, no "Hold fn to talk" when it is let go, and its changes stay the app's.
    @Test(arguments: [false, true]) func anFnShortcutTheSessionNeverSawStartsAndSaysNothing(_ heldPast: Bool) async {
        await Features.$voiceInputInTests.withValue(true) {
            await inEnglish {
                let host = host {
                    $0.voiceSupported = { true }
                    $0.isVoiceKeyHeld = { true }
                    $0.keyPressedWithin = { _ in true }
                    Self.voiceTurnedOn(&$0)
                }
                let before = host.outputs.count
                host.modifiers(ModifierChange(key: .function, modifiers: .function, timestamp: 100))
                #expect(!host.composer.tookModifierChange)  // the press is the app's too
                if heldPast { host.fireTimers() }
                host.modifiers(ModifierChange(key: .function, modifiers: [], timestamp: 100.1))
                #expect(!host.composer.tookModifierChange)
                #expect(host.composer.voice == .off && !host.composer.isComposing)
                #expect(!host.platformActions.contains { if case .startVoice = $0 { true } else { false } }, "\(host.platformActions)")
                let notices = host.outputs.dropFirst(before).filter { if case .notice = $0 { true } else { false } }
                #expect(notices.isEmpty && host.noticeAlone == nil, "\(notices)")
            }
        }
    }

    // MARK: - Script extensions

    @Test func aScriptExtensionRunsWhereTheShellRunsIt() async {
        await inEnglish {
            let folder = URL(fileURLWithPath: "/tmp/stand-in-scripts", isDirectory: true)
            let script = ScriptCommand(file: folder.appendingPathComponent("hello.sh"), name: "hello", title: "Hello", output: .show)
            let index = ExtensionIndex(commands: [script])
            let ran = Locked<[String]>(initialState: [])
            let host = host {
                $0.loadExtensions = { _, _ in index }
                $0.startScript = { command, arguments, _, event in
                    ran.withLock { $0.append(command.name + " " + arguments.joined(separator: " ")) }
                    event(.update(CommandRunner.ScriptUpdate(output: .text("hi there"), text: "hi there", isFinal: true)))
                    return 1
                }
            }
            host.send(.focus(FieldInfo(app: host.app)))  // the extensions read again
            host.composer.setInputMode(.english)  // letters, not pinyin
            pick("hel", in: host)
            host.type("you")
            host.press(FakeHost.enter)
            #expect(host.settle { host.composer.phase == .choosing }, "\(host.composer.phase)")
            #expect(ran.withLock { $0 } == ["hello you"] && host.composer.choices.first?.text == "hi there",
                    "\(ran.withLock { $0 }) \(host.composer.choices.map(\.text))")
        }
    }

    @Test func aScriptWhoseEnvironmentCantBeMadeIsLetGo() async {
        await inEnglish {
            let folder = URL(fileURLWithPath: "/tmp/stand-in-scripts", isDirectory: true)
            let script = ScriptCommand(source: .bundle("greeter"), file: folder.appendingPathComponent("greet.sh"), name: "greet",
                                       title: "Greet", output: .show)
            let bundle = ExtensionBundle(folder: folder, name: "greeter", title: "Greeter",
                                         preferences: [.init(name: "token", title: "Token", required: true)])
            let ran = Locked(initialState: 0)
            let host = host {
                $0.loadExtensions = { _, _ in ExtensionIndex(commands: [script], bundles: [bundle]) }
                $0.startScript = { _, _, _, _ in
                    ran.withLock { $0 += 1 }
                    return 1
                }
            }
            host.send(.focus(FieldInfo(app: host.app)))  // the extensions read again
            host.composer.setInputMode(.english)  // letters, not pinyin
            pick("gre", in: host)
            host.type("you")
            host.press(FakeHost.enter)
            #expect(host.settle { host.composer.phase == .failed("Set “Token” for Greeter in the settings first") },
                    "\(host.composer.phase)")
            #expect(ran.withLock { $0 } == 0 && host.session.preparingScripts.isEmpty, "nothing waits to start")
        }
    }

    // MARK: - More of the self-test's

    @Test func aSnippetsCaretGoesWhereItsCursorIs() async {
        await inEnglish {
            let settings = Settings()
            settings.config.customCommands = [CustomCommand(name: "sig", type: .snippet, text: "Best,{cursor}\nAnn")]
            let host = host(settings)
            host.composer.setInputMode(.english)
            host.press(FakeHost.at)
            host.type("sig")
            host.press(FakeHost.enter)
            #expect(host.document == "Best,\nAnn", "\(host.document)")
            #expect(host.outputs.contains(.moveCaret(back: 4, after: "Best,\nAnn")), "the caret back to {cursor}: \(host.outputs.suffix(4))")
        }
    }

    /// A snippet with line breaks goes into a terminal as clipboard history and answers do (`InputSession.intoField`): its
    /// lines kept where they go in as a paste, else on one line (a line break typed there is Return: the shell would run
    /// each line), typed out too. Elsewhere as written.
    @Test func aSnippetsLinesIntoATerminal() async {
        await inEnglish {
            for (terminal, pastes, typesOut, expected) in [(true, false, false, "echo one echo two"), (true, true, false, "echo one\n  echo two"),
                                                            (false, false, false, "echo one\n  echo two"), (true, false, true, "echo one echo two")] {
                let settings = Settings()
                settings.config.customCommands = [CustomCommand(name: "two", type: .snippet, text: "echo one\n  echo two")]
                settings.config.typeOut = typesOut
                let host = host(settings) { $0.pastesInTerminal = { pastes } }
                host.terminal = terminal
                host.focus()
                host.composer.setInputMode(.english)
                host.press(FakeHost.at)
                host.type("two")
                host.press(FakeHost.enter)
                let put = typesOut ? host.typedOut.joined() : host.document
                #expect(put == expected, "terminal \(terminal), pastes \(pastes), typed out \(typesOut): \(put.debugDescription)")
            }
        }
    }

    /// Nothing to translate into: no request and nothing opens by itself; the notice says where, and ⏎ on it puts
    /// the sentence in as typed and opens the settings there (`NoTranslationTargetTests` has the composer's side).
    @Test func nothingToTranslateIntoOpensTheSettingsOnReturn() async {
        await inEnglish {
            let settings = Settings()
            settings.config.setOrder([OutputLanguage.english])
            let host = host(settings)
            host.composer.setInputMode(.english)
            pick("tr", in: host)
            host.type("hello there")
            host.press(FakeHost.enter)
            // The page as the platform's settings name it: the Mac's Common ("Translate to" is there since 0.7.5, #120),
            // Windows' Translate & Rewrite.
            let page = Platform.current.terms.device == .mac ? "Common" : "Translate & Rewrite"
            let notice = "No language to translate into yet: \(Platform.current.terms.enter) opens Settings → \(page) to add one"
            #expect(host.settingsOpened.isEmpty, "\(host.settingsOpened)")
            #expect(host.composer.phase == .failed(notice) && host.composer.failureFixedIn == .translationLanguages,
                    "\(host.composer.phase)")
            #expect(host.panel?.footer.hasPrefix("Space / \(Platform.current.terms.enter) open the settings") == true,
                    "\(host.panel?.footer ?? "-")")
            host.press(FakeHost.enter)
            #expect(host.settingsOpened == [.translationLanguages], "\(host.settingsOpened)")
            #expect(host.document == "hello there" && host.composer.phase == .idle, "\(host.document)")
        }
    }

    @Test func aRenameIsToldOnceAtTheFocus() async {
        await inEnglish {
            let told = Locked(initialState: false)
            let host = host {
                $0.takeRenameNotice = { messages in
                    told.withLock { done in
                        defer { done = true }
                        return done ? nil : messages.renamed(old: "reply", new: "myreply")
                    }
                }
            }
            let first = host.session.notice
            host.session.notice = nil
            host.focus()
            #expect(first?.contains("@myreply") == true && host.session.notice == nil, "\(first ?? "-")")
            // Told when the shell says, after its own notices of the focus: none of those covers it.
            told.withLock { $0 = false }
            host.send(.focus(FieldInfo(app: host.app)))
            #expect(host.session.notice == nil, "not with the focus itself")
            _ = host.session.showNotice("Translate as You Type on")
            _ = host.session.tellBuiltinRenames()
            #expect(host.session.notice?.contains("@myreply") == true, "\(host.session.notice ?? "-")")
        }
    }

    @Test func thePageIsAskedForWhileAgentIsWrittenAndGivenBack() async {
        await inEnglish {
            let calls = Locked<[String]>(initialState: [])
            let host = host {
                $0.page = { _ in
                    PageSource(wake: { calls.withLock { $0.append("wake") } }, release: { calls.withLock { $0.append("release") } }) {
                        { nil }
                    }
                }
            }
            host.composer.setInputMode(.english)
            pick("age", in: host)
            #expect(calls.withLock { $0 } == ["wake"], "asked for once `@agent` is picked")
            host.press(FakeHost.escape)
            host.press(FakeHost.escape)
            #expect(calls.withLock { $0 } == ["wake", "release"], "given back with the draft (\(calls.withLock { $0 }))")
        }
    }

    @Test func backgroundCommandsDontRunDuringSecureInput() async {
        await inEnglish {
            let folder = URL(fileURLWithPath: "/tmp/stand-in-scripts", isDirectory: true)
            let script = ScriptCommand(file: folder.appendingPathComponent("sync.sh"), name: "sync", title: "Sync", input: .none,
                                       arguments: [], background: true)
            let started = Locked<[String]>(initialState: [])
            let secure = Locked(initialState: false)
            let host = host {
                $0.loadExtensions = { _, _ in ExtensionIndex(commands: [script]) }
                $0.secureInputActive = { secure.withLock { $0 } }
                $0.startScriptInBackground = { command, _, _, _ in started.withLock { $0.append(command.name) } }
            }
            host.send(.focus(FieldInfo(app: host.app)))  // the extensions read again
            host.composer.setInputMode(.english)
            secure.withLock { $0 = true }
            pick("syn", in: host)
            host.press(FakeHost.enter)
            // Said, then the composer's own notice of a background command over it (as before the session was the core's).
            #expect(started.withLock { $0 }.isEmpty
                    && host.outputs.contains(.notice("Secure input is on (a password field or the lock screen): the command was not run")),
                    "\(host.session.notice ?? "-")")
            secure.withLock { $0 = false }
            pick("syn", in: host)
            host.press(FakeHost.enter)
            #expect(started.withLock { $0 } == ["sync"], "started on its own once secure input is off")
        }
    }

    @Test func aMessageGoesToTheRecipientPicked() async {
        await inEnglish {
            final class Sender: MessageSender, @unchecked Sendable {
                let sent = Locked<[(String, Recipient)]>(initialState: [])
                func send(_ text: String, to recipient: Recipient) async throws { sent.withLock { $0.append((text, recipient)) } }
            }
            let sender = Sender()
            let recent = Locked<[String]>(initialState: [])
            let host = host {
                $0.loadContacts = { [Contact(name: "Ann Lee", handles: ["+1 555 0100"])] }
                $0.messageSender = sender
                $0.saveRecentHandles = { handles in recent.withLock { $0 = handles } }
            }
            host.composer.setInputMode(.english)
            pick("ime", in: host)
            host.type("ann")
            #expect(host.settle { host.composer.recipientResults.first?.name == "Ann Lee" }, "Contacts searched as typed")
            host.press(FakeHost.enter)  // the recipient
            host.type("see you at 6")
            host.press(FakeHost.enter)  // the message, to confirm
            host.press(FakeHost.enter)  // sent
            #expect(host.settle { host.session.notice == "Sent to Ann Lee" }, "\(host.session.notice ?? "-")")
            #expect(sender.sent.withLock { $0.map(\.0) } == ["see you at 6"] && recent.withLock { $0 } == ["+1 555 0100"])
        }
    }

    // MARK: - The model (a stand-in)

    @Test func aRequestToTheModelThenAFollowUp() async {
        await inEnglish {
            let settings = Settings()
            settings.config.provider = .apple
            let stub = StubAppleModel(answer: ["Canberra is the capital."])
            let converter = Converter(loadConfig: { settings.config }, loadCredentials: { _ in throw AWSConfigError.profileNotFound("none") },
                                      loadKey: { _, _ in nil }, loadJargon: { _ in [] }, appleModel: stub)
            let host = host(settings) { $0.converter = converter }
            host.composer.setInputMode(.english)
            pick("que", in: host)
            host.type("capital of australia")
            host.press(FakeHost.enter)
            #expect(host.settle { host.composer.phase == .choosing }, "\(host.composer.phase)")
            #expect(host.composer.choices.contains { $0.text == "Canberra is the capital." } && host.session.lastElapsed != nil,
                    "\(host.composer.choices.map(\.text))")
            host.type("shorter")
            host.press(FakeHost.enter)  // ⏎ asks a follow-up (0.7.3)
            #expect(host.settle { stub.requests.count == 2 && host.composer.phase == .choosing }, "asked again (\(stub.requests.count))")
            #expect(stub.requests.last.map { "\($0)".contains("shorter") } == true, "with the follow-up")
        }
    }

    /// A click on a row picks what the panel says it does (`PanelModel.Row.choice`): a candidate by its number; in a
    /// conversation, whose rows are its questions and answers, an answer by its round, and nothing for a question.
    @Test func aClickPicksTheRowsChoice() async {
        await inEnglish {
            let typing = host()
            typing.type("nihao")
            #expect(typing.panel?.rows.map(\.choice).prefix(2) == [0, 1])
            typing.send(.pick(1))
            #expect(typing.document == "拟好", "the second candidate (\(typing.document))")

            let settings = Settings()
            settings.config.provider = .apple
            let stub = StubAppleModel(answer: ["Canberra is the capital."])
            let converter = Converter(loadConfig: { settings.config }, loadCredentials: { _ in throw AWSConfigError.profileNotFound("none") },
                                      loadKey: { _, _ in nil }, loadJargon: { _ in [] }, appleModel: stub)
            let host = host(settings) { $0.converter = converter }
            host.composer.setInputMode(.english)
            pick("que", in: host)
            host.type("capital of australia")
            host.press(FakeHost.enter)
            #expect(host.settle { host.composer.phase == .choosing }, "\(host.composer.phase)")
            #expect(host.panel?.transcript == true && host.panel?.rows.map(\.choice) == [nil, 0], "\(host.panel?.rows.map(\.choice) ?? [])")
            host.send(.pick(0))
            #expect(host.document.isEmpty && host.composer.isQuestionChat, "the question picks nothing")
            host.send(.pick(1))
            #expect(host.document == "Canberra is the capital.", "the answer goes in (\(host.document))")
        }
    }

    @Test func improveWithTheModel() async {
        await inEnglish {
            let settings = Settings()
            settings.config.provider = .apple
            settings.config.setOrder([OutputLanguage.english])
            let stub = StubAppleModel(answer: ["```drafts\nlabel: Fixed\nHello there.\n---\nHi there.\n```"])
            let converter = Converter(loadConfig: { settings.config }, loadCredentials: { _ in throw AWSConfigError.profileNotFound("none") },
                                      loadKey: { _, _ in nil }, loadJargon: { _ in [] }, appleModel: stub)
            let host = host(settings) { $0.converter = converter }
            host.composer.setInputMode(.english)
            pick("i", in: host)
            host.type("hello thre")
            host.press(FakeHost.enter)
            #expect(host.settle { host.composer.phase == .choosing }, "\(host.composer.phase)")
            // Its conversation (0.7.8): the versions of the answer's block, then the original.
            #expect(host.composer.isAIChat && host.composer.choices.map(\.text) == ["Hello there.", "Hi there.", "hello thre"],
                    "\(host.composer.choices.map(\.text))")
            host.press(shiftEnterKey)
            #expect(host.document == "Hello there.", "version 1 goes in (\(host.document))")
        }
    }
}

/// This thread, on every platform (`pthread_t` is a pointer on Darwin, an integer on Linux).
private func threadID() -> UInt {
    #if canImport(Darwin)
    UInt(bitPattern: pthread_self())
    #else
    UInt(pthread_self())
    #endif
}
