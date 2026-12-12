import Foundation
import Testing
@testable import AllInOneIMECore

/// ⌘V with a draft pending: the clipboard's text joins the draft instead of the document.
extension ComposerTests {
    var pasteKey: KeyEvent { KeyEvent(keyCode: 0x09, characters: "v", charactersIgnoringModifiers: "v", modifiers: .command) }

    /// ⌘V, then the clipboard's `text` arrives; returns the delivery's effects.
    @discardableResult
    func paste(_ text: String?, into c: Composer) -> [Composer.Effect] {
        let r = c.handleKeyDown(pasteKey)
        guard case let .readClipboard(id)? = r.effects.last else {
            Issue.record("⌘V didn't ask for the clipboard: \(r)")
            return []
        }
        return c.pasted(text.map(ClipboardContent.text) ?? .none, id: id)
    }

    @Test func pastedTextJoinsACommandDraftAndTheActionKeyRunsOnIt() {
        let (c, _) = improveDraft(key: .enter)
        // The key is answered at once (the app doesn't paste); the text follows.
        #expect(c.handleKeyDown(pasteKey) == .consumed([.updateMarkedText, .showPanel, .readClipboard(id: 1)]))
        #expect(c.pasted(.text("这个方案我觉得还不够好，需要再改一下"), id: 1) == [.updateMarkedText, .showPanel])
        #expect(c.draft == "@improve 这个方案我觉得还不够好，需要再改一下" && c.markedText == "improve › 这个方案我觉得还不够好，需要再改一下")
        #expect(c.handleKeyDown(enterKey).effects.first == .startConversion(input: "这个方案我觉得还不够好，需要再改一下", id: 1))
        // Other commands take it too; @open searches for it as you type.
        let (q, _) = composer(key: .enter)
        _ = q.handleKeyDown(at)
        type("q", q)
        _ = q.handleKeyDown(tab)
        paste("What is a monad?", into: q)
        #expect(q.handleKeyDown(enterKey).effects.first == .startCommand(.question, input: "What is a monad?", id: 1))
        let (o, _) = composer(key: .enter)
        _ = o.handleKeyDown(at)
        type("o", o)
        _ = o.handleKeyDown(tab)
        paste("~/Documents/report.pdf", into: o)
        #expect(o.liveQuery == "~/Documents/report.pdf")
    }

    @Test func pastingContinuesWhatWasTypedLikeAnyPaste() {
        // Pinyin still pending is converted first; the text follows exactly (no space added).
        let (c, _) = improveDraft(key: .enter)
        type("nihao", c)
        #expect(c.handleKeyDown(pasteKey).effects.first == .updateMarkedText && !c.engineState.isComposing)
        #expect(c.draft == "@improve 你好")
        _ = c.pasted(.text("，最近怎么样"), id: 1)
        #expect(c.draft == "@improve 你好，最近怎么样")
        let (e, _) = english(key: .enter)  // English before the draft: the mode can't change mid-way
        _ = e.handleKeyDown(at)
        type("i", e)
        _ = e.handleKeyDown(tab)
        type("Summary", e)
        _ = e.handleKeyDown(spaceKey)  // a space, as in any text
        paste("the meeting went well", into: e)
        _ = e.handleKeyDown(spaceKey)
        paste("  and\n", into: e)  // several pastes add up; each is trimmed at the ends
        #expect(e.draft == "@improve Summary the meeting went well and")
    }

    @Test func oneAtsTextTakesThePasteAsItIs() {
        // A name being typed isn't picked (Tab or ⏎ picks it): the paste joins one @'s text, the pinyin converted first.
        let (c, _) = composer(key: .enter)
        _ = c.handleKeyDown(at)
        type("imp", c)
        paste("hello world", into: c)
        #expect(c.draft == "@imphello world" && c.draftCommand == nil && c.oneAt?.text == "imphello world")
        // A command picked first takes it as its text.
        let (p, _) = composer(key: .enter)
        _ = p.handleKeyDown(at)
        type("imp", p)
        _ = p.handleKeyDown(tab)
        paste("hello world", into: p)
        #expect(p.draft == "@improve hello world" && p.draftCommand == .improve && p.paletteQuery == nil)
        // "@" alone is an at sign (a mention): it goes in as typed and the app pastes after it.
        let (m, _) = composer(key: .enter)
        _ = m.handleKeyDown(at)
        let r = m.handleKeyDown(pasteKey)
        #expect(!r.handled && commits(r) == ["@"] && !r.effects.contains(.readClipboard(id: 1)))
    }

    @Test func linesBecomeOneLine() {
        func pasted(_ text: String) -> String {
            let (c, _) = improveDraft(key: .enter)
            paste(text, into: c)
            return c.sentText
        }
        #expect(pasted("第一行\r\n第二行。\n\n  第三行\u{2028}four\n") == "第一行第二行。第三行 four")
        #expect(pasted("Plan:\n- step one\n- step two") == "Plan: - step one - step two")
        #expect(pasted("see https://example.com/\nthanks") == "see https://example.com/ thanks")  // the URL stays whole
        #expect(pasted("(a)\n(b)\n50%\nof users") == "(a) (b) 50% of users")
        #expect(pasted("One.\nTwo\u{1B}[31m\n") == "One. Two [31m")  // control characters become spaces
        #expect(pasted("日本語\nの文\n한국어\n문장") == "日本語の文 한국어 문장")  // Korean lines get a space (owner, 2026-11-14)
    }

    @Test func withoutADraftTheAppPastesAndWithoutTextANoticeSaysSo() {
        // Nothing pending, pinyin only: ⌘V is the app's (the clipboard isn't read). Results showing are a conversation's
        // (0.7.8), whose line ⌘V pastes on (ChatEditingAcceptanceTests).
        let (idle, _) = composer(key: .enter)
        #expect(idle.handleKeyDown(pasteKey) == .passThrough)
        let (pinyin, _) = composer(key: .enter)
        type("ni", pinyin)
        #expect(!pinyin.handleKeyDown(pasteKey).handled)
        let (results, _) = improveDraft(key: .enter)
        type("nihao", results)
        _ = results.handleKeyDown(enterKey)
        #expect(results.isLevelTwo && results.handleKeyDown(pasteKey).effects.contains { if case .readClipboard = $0 { true } else { false } })
        // ⌘⇧V (paste and match style) and other shortcuts are unchanged.
        let (s, _) = improveDraft(key: .enter)
        let (ref, _) = improveDraft(key: .enter)
        #expect(s.handleKeyDown(KeyEvent(keyCode: 0x09, characters: "v", charactersIgnoringModifiers: "V", modifiers: [.command, .shift]))
                == ref.handleKeyDown(k("a", mods: .command)))
        // No text (an image, a password, not allowed): the draft stays, with a notice.
        let (c, _) = improveDraft(key: .enter)
        #expect(paste(nil, into: c) == [.notice(c.messages.nothingToPaste)] && c.draft == "@improve ")
        #expect(paste(" \n\t ", into: c) == [.notice(c.messages.nothingToPaste)] && c.draft == "@improve ")
    }

    @Test func aPasteArrivingLateIsDroppedOnceTheDraftIsGone() {
        let (c, _) = improveDraft(key: .enter)
        type("nihao", c)
        let r = c.handleKeyDown(pasteKey)
        #expect(r.effects.last == .readClipboard(id: 1))
        _ = c.handleKeyDown(enterKey)  // sent before the clipboard arrived
        #expect(c.pasted(.text("late"), id: 1).isEmpty && c.sentText == "你好")
        let (d, _) = improveDraft(key: .enter)
        _ = d.handleKeyDown(pasteKey)
        _ = d.handleKeyDown(escKey)  // cleared
        #expect(d.pasted(.text("late"), id: 1).isEmpty && d.draft.isEmpty)
        let (f, _) = improveDraft(key: .enter)
        _ = f.handleKeyDown(pasteKey)
        _ = f.handleKeyDown(pasteKey)  // only the latest ⌘V counts
        #expect(f.pasted(.text("first"), id: 1).isEmpty && f.pasted(.text("second"), id: 2) == [.updateMarkedText, .showPanel])
        #expect(f.draft == "@improve second")
    }

    @Test func commandVPastesIntoACommandWhereTheAppPastesItself() {
        // Terminals paste on ⌘V themselves (the Mac's key tap keeps it from them then): in a command not run yet it is
        // the same paste as in any other app (the integrator, 2026-11-15: one behaviour everywhere).
        let (c, _) = improveDraft(key: .enter)
        c.pastesIntoDraft = false
        let (ref, _) = improveDraft(key: .enter)
        #expect(c.handleKeyDown(pasteKey) == ref.handleKeyDown(pasteKey))
    }

    var controlV: KeyEvent { KeyEvent(keyCode: 0x09, characters: "\u{16}", charactersIgnoringModifiers: "v", modifiers: .control) }

    func readsClipboard(_ effects: [Composer.Effect]) -> Bool {
        effects.contains { if case .readClipboard = $0 { return true } else { return false } }
    }

    @Test func controlVPastesIntoTheCommandInEveryApp() {
        // Terminals included (no app pastes on ⌃V by itself), after text already typed.
        for terminal in [false, true] {
            let (c, _) = improveDraft(key: .enter)
            c.pastesIntoDraft = !terminal
            type("nihao", c)
            let r = c.handleKeyDown(controlV)
            #expect(r.handled && r.effects.last == .readClipboard(id: 1), "terminal: \(terminal)")
            #expect(c.draft == "@improve 你好" && !c.engineState.isComposing)  // the pinyin is converted first
            #expect(c.pasted(.text("，这个方案还不够好"), id: 1) == [.updateMarkedText, .showPanel])
            #expect(c.draft == "@improve 你好，这个方案还不够好")
            #expect(c.handleKeyDown(enterKey).effects.first == .startConversion(input: "你好，这个方案还不够好", id: 1))
        }
        // One @'s text takes it as it is, as with ⌘V.
        let (p, _) = composer(key: .enter)
        _ = p.handleKeyDown(at)
        type("imp", p)
        #expect(p.handleKeyDown(controlV).effects.last == .readClipboard(id: 1))
        _ = p.pasted(.text("hello world"), id: 1)
        #expect(p.draft == "@imphello world")
        // Nothing pending, or "@" alone (a mention): ⌃V is the app's (a shell's literal next, a text
        // view's page down), and the clipboard isn't read.
        let (idle, _) = composer(key: .enter)
        #expect(idle.handleKeyDown(controlV) == .passThrough)
        let (m, _) = composer(key: .enter)
        _ = m.handleKeyDown(at)
        let mention = m.handleKeyDown(controlV)
        #expect(commits(mention) == ["@"] && !mention.handled && !readsClipboard(mention.effects))
        // Results showing: an AI command's conversation (0.7.8), whose next instruction's line takes it as @question's
        // does, never the draft sent; ⌃⇧V is not ⌃V.
        let (l, _) = improveDraft(key: .enter)
        type("nihao", l)
        _ = l.handleKeyDown(enterKey)
        #expect(l.isAIChat && l.handleKeyDown(controlV).effects.last == .readClipboard(id: 1))
        #expect(l.pasted(.text("more formal"), id: 1) == [.showPanel] && l.refineText == "more formal" && l.sentText == "你好")
        let (s, _) = improveDraft(key: .enter)
        let shifted = KeyEvent(keyCode: 0x09, characters: "\u{16}", charactersIgnoringModifiers: "V", modifiers: [.control, .shift])
        #expect(!readsClipboard(s.handleKeyDown(shifted).effects) && s.draft == "@improve ")
    }

    @Test func theActionKeyOnAnEmptyCommandOnlyHints() {
        // Nothing after the command: a hint; the clipboard isn't read (⌃V or ⌘V brings its text in).
        for terminal in [false, true] {
            let (c, _) = improveDraft(key: .enter)
            c.pastesIntoDraft = !terminal
            #expect(c.handleKeyDown(enterKey) == .consumed([.notice(c.messages.typeAfterCommand)]) && !c.isLevelTwo)
            #expect(c.draft == "@improve ")
        }
        // An Option tap as the action key too.
        let (t, _) = palette("i")
        _ = t.handleKeyDown(tab)
        #expect(tapOption(t) == [.notice(t.messages.typeAfterCommand)] && t.draft == "@improve ")
        // A command with text after it runs as before.
        let (d, _) = improveDraft(key: .enter)
        type("nihao", d)
        #expect(d.handleKeyDown(enterKey).effects.first == .startConversion(input: "你好", id: 1))
    }

    @Test func tooMuchOnTheClipboardIsRefused() {
        let (c, _) = improveDraft(key: .enter)
        let tooLong = [.notice(c.messages.pasteTooLong)] as [Composer.Effect]
        #expect(paste(String(repeating: "字", count: Composer.maxPasteLength + 1), into: c) == tooLong)
        #expect(paste(String(repeating: "长", count: Composer.maxPasteLength * 9), into: c) == tooLong)  // refused unread
        #expect(c.draft == "@improve ")
        let ok = String(repeating: "字", count: Composer.maxPasteLength)
        paste(ok, into: c)
        #expect(c.sentText == ok)
        #expect(Composer.Messages.chinese.pasteTooLong.contains(String(Composer.maxPasteLength)))
    }

    @Test func longInputGetsRoomForTheWholeAnswer() {
        var config = Config.default
        let lines = 3
        #expect(Prompt.request(for: "你好", config: config).inferenceConfig.maxTokens == config.maxTokens)
        let paragraph = String(repeating: "这个方案还需要再讨论一下。", count: 30)  // 390 characters
        let tokens = Prompt.request(for: paragraph, config: config).inferenceConfig.maxTokens ?? 0
        #expect(tokens >= paragraph.count * lines && tokens <= 8192)
        #expect(Prompt.request(for: String(repeating: "字", count: Composer.maxPasteLength), config: config)
                .inferenceConfig.maxTokens == 8192)
        // A limit the user set stays as it is.
        config.maxTokens = 300
        #expect(Prompt.request(for: paragraph, config: config).inferenceConfig.maxTokens == 300)
        config.maxTokens = 4000
        #expect(Prompt.request(for: paragraph, config: config).inferenceConfig.maxTokens == 4000)
    }
}

/// Commands that run code (`Command.runsCode`) never run from text the user didn't type.
extension ComposerTests {
    /// A script plugin from the library: it fetches nothing here, but it runs inside a text as plugins do.
    var calculatorPlugin: InstalledPlugin {
        InstalledPlugin(manifest: PluginManifest(name: "calculator", version: "1.0.0", type: .script, script: "main.js"),
                        directory: URL(fileURLWithPath: "/tmp/calculator"), isLocal: false)
    }

    @Test func pastedCodeCommandsStayText() {
        let catalog = Command.catalog([CustomCommand(name: "stock", type: .run, argv: ["stock", "{input}"]), CommandExamples.python],
                                      plugins: [calculatorPlugin])
        // "@py …" (Settings' example) in a paste: no plan, the text goes to @improve as it is, and the user is told.
        let (c, _) = improveDraft(key: .enter)
        c.commands = catalog
        paste("Bonjour @py「print(1)」 merci", into: c)
        let effects = c.handleKeyDown(enterKey).effects
        #expect(effects.first == .startConversion(input: "Bonjour @py「print(1)」 merci", id: 1))
        #expect(effects.contains(.notice(c.messages.codeNotRun)))
        // Other commands in it still run (a plugin's, @calculator); a custom run command doesn't.
        let (s, _) = improveDraft(key: .enter)
        s.commands = catalog
        paste("budget @calculator 1200*12 and @stock AAPL", into: s)
        let started = s.handleKeyDown(enterKey).effects
        guard case let .startPlan(_, plan, _)? = started.first else {
            Issue.record("expected a plan, got \(started)")
            return
        }
        #expect(plan.inner.map(\.command.name) == ["calculator"] && plan.inner.first?.argument == "1200*12"
                && started.contains(.notice(s.messages.codeNotRun)))
        // A draft given back (a note that couldn't be saved) is outside text too.
        let r = Composer(engine: FakeEngine())
        r.commands = catalog
        _ = r.restoreDraft(.improve, text: "@js 1+1")
        #expect(r.handleKeyDown(enterKey).effects.first == .startConversion(input: "@js 1+1", id: 1))
    }

    @Test func aCustomRunCommandsTextRunsNoCommands() {
        // Its text goes to the user's program exactly as typed, like @js's: "@" in it opens no command list.
        let catalog = Command.catalog([CustomCommand(name: "lint", type: .run, argv: ["lint", "{input}"]),
                                       CustomCommand(name: "stock", type: .run, argv: ["stock", "{input}"])])
        let c = Composer(engine: FakeEngine())
        c.commands = catalog
        c.setInputMode(.english)
        func type(_ text: String) {
            for ch in text { _ = c.handleKeyDown(ch == "@" ? at : ch == " " ? spaceKey : k(String(ch))) }
        }
        type("@lint x @")
        #expect(c.draft == "@lint x @" && c.paletteQuery == nil)
        type("stock AAPL")
        let effects = c.handleKeyDown(enterKey).effects
        guard case let .startRun(command, input, _)? = effects.first else {
            Issue.record("expected the command to run, got \(effects)")
            return
        }
        #expect(command.name == "lint" && input.contains("@stock AAPL"))
    }
}
