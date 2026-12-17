import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// The candidate panel as the core makes it (`PanelPresenter`, `PanelModel`), in Simplified Chinese and English: what
/// every shell draws. In the language each presenter is given, whatever the process's is (`UIText.language`).
@Suite(MacTerms())
struct PanelPresenterTests {
    let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")

    func composer(key: ActionKey = .space) -> Composer {
        let c = Composer(engine: FakeEngine(), voiceEnabled: false, actionKey: key)
        c.commands = Command.builtins
        return c
    }

    func type(_ s: String, _ c: Composer) {
        for ch in s { _ = c.handleKeyDown(k(String(ch))) }
    }

    /// "@improve " picked from the palette ("@i", Tab).
    func improveDraft(_ c: Composer) {
        _ = c.handleKeyDown(at)
        type("i", c)
        _ = c.handleKeyDown(tab)
    }

    let zh = PanelPresenter(config: .default, language: "zh-Hans")
    let en = PanelPresenter(config: .default, language: "en")

    // MARK: - Typing

    @Test func pinyinCandidatesAreRowsWithWhatSpaceDoes() {
        let c = composer()
        type("nihao", c)
        let (zh, en) = (zh.model(for: c), en.model(for: c))
        #expect(zh.rows.map(\.text) == ["你好", "拟好"])
        #expect(zh.rows.allSatisfy { $0.kind == .candidate && $0.pickable && $0.icon == nil })
        #expect(zh.highlighted == 0)
        #expect(zh.footer == "空格 选词 · 开头打 @ 用命令")
        #expect(en.footer == "Space picks · type @ first for commands")
        #expect(zh.status == .none && zh.input?.text == c.markedText && zh.header.isEmpty && zh.chip == nil && !zh.transcript)
        // The candidates are the rows: no line of them besides (`candidates`, one @'s).
        #expect(zh.candidates == nil)
        // A click on a row picks what its number would.
        #expect(zh.rows.map(\.choice) == [0, 1])
    }

    @Test func nothingTypedIsAnEmptyPanel() {
        #expect(zh.model(for: composer()) == PanelModel())
    }

    @Test func theCommandListHasIconsAndSummaries() throws {
        let c = composer()
        _ = c.handleKeyDown(at)
        let model = en.model(for: c)
        try #require(!model.rows.isEmpty)
        #expect(model.rows.count <= Composer.oneAtRowsShown)
        #expect(model.rows.allSatisfy { !$0.text.hasPrefix("@") && $0.icon != nil })  // the name alone
        // One @: no label on the rows; ⌥digit is said once in the key hints (owner, 0.7.5).
        #expect(model.rows.map(\.label) == model.rows.indices.map { String($0 + 1) })  // plain numbers; ⌥ in the hints
        let improve = try #require(model.rows.first { $0.text == "improve" })
        #expect(improve.icon == IconToken(.improve, color: .purple))
        #expect(improve.comment == "Polish: a few ways to say it in the same language")
        #expect(zh.model(for: c).rows.first { $0.text == "improve" }?.comment == "润色：同一种语言的几种说法")
        #expect(model.footer == "Type a command's name, or what you want · ⏎ / Tab picks · ↑↓ · Esc cancel")
        // More commands than rows: where the list is.
        try #require(c.oneAtRows.count > Composer.oneAtRowsShown)
        #expect(model.detail == "1–\(model.rows.count) / \(c.oneAtRows.count)")
    }

    // MARK: - One @ while pinyin composes

    /// Pinyin composed after the magic key: one @'s rows, for the text with the first candidate, and the candidates on
    /// their own line (`candidates`, which the shells draw on the side of the panel nearest the caret), never a header
    /// line or a row. The rows are what they'd be with the candidate picked, so as pinyin ends only that line goes.
    @Test func oneAtsRowsAreForTheTextAndThePinyinCandidatesALineOfTheirOwn() throws {
        let c = composer(key: .enter)
        _ = c.handleKeyDown(at)
        type("nihao", c)
        try #require(c.engineState.isComposing && c.oneAt?.text == "你好")
        for presenter in [zh, en] {
            let model = presenter.model(for: c)
            #expect(model.candidates == "1 你好   2 拟好")
            #expect(model.header.isEmpty && model.input?.text == c.markedText && model.status == .none)
            // The rows are one @'s (what can be done with 你好), none of them a candidate; the first highlighted, each
            // clicked by its own index.
            try #require(!model.rows.isEmpty)
            #expect(!model.rows.contains { ["你好", "拟好"].contains($0.text) }, "\(model.rows.map(\.text))")
            #expect(model.rows.allSatisfy(\.pickable) && model.rows.map(\.label) == model.rows.indices.map { String($0 + 1) })
            #expect(model.highlighted == 0 && model.rows.map(\.choice) == model.rows.indices.map { Optional($0) })
        }
        #expect(en.model(for: c).footer == "Space picks a word · ⏎ do the highlighted row · ↑↓ choose")
        let composing = en.model(for: c)
        // Space picks 你好: the candidates' line goes; the rows stay as they were.
        _ = c.handleKeyDown(spaceKey)
        try #require(!c.engineState.isComposing && c.draft == "@你好", "\(c.draft)")
        let picked = en.model(for: c)
        #expect(picked.candidates == nil && picked.header.isEmpty)
        #expect(picked.rows == composing.rows && picked.highlighted == composing.highlighted)
        // Typing pinyin again in the text: the line is back, with the same kind of rows.
        type("nihao", c)
        try #require(c.engineState.isComposing)
        #expect(en.model(for: c).candidates == "1 你好   2 拟好" && en.model(for: c).header.isEmpty)
    }

    /// With text selected, the line of what the panel works on stays the header (above the rows), the candidates of the
    /// instruction being typed a line of their own.
    @Test func withASelectionTheHeaderStaysAndTheCandidatesAreALineOfTheirOwn() throws {
        let c = composer(key: .enter)
        c.readSelection = { Composer.Selection(text: "hello there", range: 0..<11) }
        _ = c.handleKeyDown(at)
        type("nihao", c)
        try #require(c.engineState.isComposing && c.selection != nil)
        let model = en.model(for: c)
        #expect(model.header == [try #require(SessionText.selectionHeader(c, language: "en"))])
        #expect(model.candidates == "1 你好   2 拟好")
        #expect(!model.rows.isEmpty && !model.rows.contains { ["你好", "拟好"].contains($0.text) })
    }

    /// A command's text composed (`@improve nihao`): its candidates are the rows, as in plain typing; no line besides.
    @Test func aCommandsComposedTextHasItsCandidatesAsTheRows() {
        let c = composer()
        improveDraft(c)
        type("nihao", c)
        let model = en.model(for: c)
        #expect(model.rows.map(\.text) == ["你好", "拟好"] && model.candidates == nil && model.header.isEmpty)
    }

    @Test func aScriptStatusLineIsBesideItsName() {
        let script = ScriptCommand(id: "pomodoro", file: URL(fileURLWithPath: "/tmp/p.sh"), name: "pomodoro", title: "Pomodoro")
        let presenter = PanelPresenter(config: .default, language: "en", scriptStatus: { $0.id == "pomodoro" ? "12:04 left" : nil })
        let c = composer()
        c.commands = [Command(name: "pomodoro", kind: .run, script: script)]
        _ = c.handleKeyDown(at)
        #expect(presenter.model(for: c).rows.first?.comment == "Pomodoro · 12:04 left")
    }

    @Test func aDraftSaysWhatToDoNext() {
        let c = composer()
        improveDraft(c)
        let zh = zh.model(for: c)
        #expect(zh.rows.isEmpty)
        #expect(zh.status == .hint("写点内容，或按 ⌃V 粘贴"))
        #expect(zh.footer == "⌃V 粘贴 · ⌫ 删字 · Esc 清除")
        let en = en.model(for: c)
        #expect(en.status == .hint("Write something, or ⌃V to paste"))
        #expect(en.footer == "⌃V paste · ⌫ delete · Esc clear")
    }

    /// The panel is in the presenter's language, not the process's: two sessions can show two.
    @Test func thePresentersLanguageWhateverTheProcesssIs() async {
        let c = composer()
        c.setInputMode(.english)
        improveDraft(c)
        type("hello", c)
        let (english, chinese) = await withInterfaceLanguage("zh") { (en.model(for: c), zh.model(for: c)) }
        let (englishInEnglish, chineseInEnglish) = await withInterfaceLanguage("en") { (en.model(for: c), zh.model(for: c)) }
        #expect(english == englishInEnglish)
        #expect(chinese == chineseInEnglish)
        #expect(english.footer == "⌃V paste · ⌫ delete · Esc clear" && chinese.footer == "⌃V 粘贴 · ⌫ 删字 · Esc 清除")
        #expect(english.status == .hint("Space twice → polish"))
    }

    /// The panel on Windows: its terms, the composer acting on its keys (`Composer.modifierRoles`), as a shell there sets
    /// them.
    func windows(_ c: Composer, language: String = "en") -> PanelModel {
        let roles = c.modifierRoles
        c.modifierRoles = .windows
        defer { c.modifierRoles = roles }
        return PanelPresenter(config: .default, language: language, terms: .windows).model(for: c)
    }

    /// On Windows the keys have Windows' names (`PlatformTerms`); the Mac's text stays as it was.
    @Test func theKeysAsThePlatformNamesThem() throws {
        let c = composer()
        c.setInputMode(.english)
        improveDraft(c)
        #expect(windows(c).footer == "Ctrl+V paste · Backspace delete · Esc clear")
        #expect(windows(c).status == .hint("Write something, or Ctrl+V to paste"))
        #expect(windows(c, language: "zh-Hans").footer == "Ctrl+V 粘贴 · Backspace 删字 · Esc 清除")
        #expect(PanelPresenter(config: .default, language: "en", terms: .mac).model(for: c).footer == "⌃V paste · ⌫ delete · Esc clear")
        // Results (an AI command's conversation): asked with Enter, inserted with Shift+Enter; copied with Ctrl+C once
        // ⌘⏎ shows where it can go on.
        let sent = translating()
        _ = sent.receive(result, isFinal: true, id: 1)
        try #require(sent.phase == .choosing)
        #expect(windows(sent).footer == "Enter ask · Shift+Enter insert · 0–2 pick · Esc close")
        #expect(en.model(for: sent).footer == "⏎ ask · ⇧⏎ insert · 0–2 pick · Esc close")
        _ = sent.handleKeyDown(commandReturn)
        try #require(sent.showsHandoff)
        #expect(windows(sent).footer == "Alt+number continue · Shift+Enter insert · 0–2 pick · Ctrl+C copy · Esc close")
        #expect(en.model(for: sent).footer == "⌥+number continue · ⇧⏎ insert · 0–2 pick · ⌘C copy · Esc close")
        // The action key a tap of Ctrl, in the palette's footer and a draft's hint.
        let tap = composer(key: .optionTap)
        tap.setInputMode(.english)
        improveDraft(tap)
        type("hello", tap)
        #expect(windows(tap).status == .hint("Tap Ctrl → polish"))
        #expect(en.model(for: tap).status == .hint("Tap ⌥ → polish"))
        // A shortcut recorded on the Mac: pressed with Ctrl on Windows.
        let recorded = composer(key: .shortcut(KeyShortcut(keyCode: 0x26, modifiers: .command, name: "⌘J")))
        recorded.setInputMode(.english)
        improveDraft(recorded)
        type("hello", recorded)
        #expect(windows(recorded).status == .hint("Ctrl+J → polish"))
        #expect(en.model(for: recorded).status == .hint("⌘J → polish"))
    }

    /// Which key does what is the composer's (`Composer.modifierRoles`), whatever roles the terms came with: the panel
    /// names the keys the composer acts on, so a shell that sets only one of the two can't make them disagree.
    @Test func theKeysAreTheOnesTheComposerActsOn() throws {
        let sent = translating()
        _ = sent.receive(result, isFinal: true, id: 1)
        try #require(sent.phase == .choosing)
        // The copy key is said once ⌘⏎ shows where the conversation can go on.
        _ = sent.handleKeyDown(commandReturn)
        try #require(sent.showsHandoff)
        var macRoles = PlatformTerms.windows
        macRoles.roles = .mac
        sent.modifierRoles = .windows
        #expect(PanelPresenter(config: .default, language: "en", terms: macRoles).model(for: sent).footer.contains("Ctrl+C copy"))
        // The composer left on the Mac's roles: ⌘, the Windows key there, copies.
        sent.modifierRoles = .mac
        #expect(PanelPresenter(config: .default, language: "en", terms: .windows).model(for: sent).footer.contains("Win+C copy"))
        // The voice key and the action key too.
        let tap = composer(key: .optionTap)
        tap.setInputMode(.english)
        improveDraft(tap)
        type("hello", tap)
        tap.modifierRoles = .windows
        #expect(PanelPresenter(config: .default, language: "en", terms: macRoles).model(for: tap).status == .hint("Tap Ctrl → polish"))
    }

    @Test func appsAndThisDeviceAsThePlatformCallsThem() {
        let word = SearchResult(name: "Word", path: #"C:\ProgramData\Microsoft\Windows\Start Menu\Programs\Word.lnk"#)
        #expect(SessionText.openRow(word, language: "en", terms: .windows).comment == "app")
        #expect(SessionText.openRow(word, language: "en", terms: .mac).comment != "app")
        let c = composer()
        c.attachment = .screenshot(.ready(ScreenText(transcript: ChatTranscript(messages: [.init(speaker: .them, text: "hi"),
                                                                                           .init(speaker: .me, text: "hey")],
                                                                                labelled: true))))
        #expect(SessionText.attachmentHeader(c, language: "en", terms: .mac)
                == ["Screenshot · 2 lines (read on this Mac)", "The image stays on this Mac; only its text is sent"])
        #expect(SessionText.attachmentHeader(c, language: "en", terms: .windows)
                == ["Screenshot · 2 lines (read on this PC)", "The image stays on this PC; only its text is sent"])
        #expect(SessionText.attachmentHeader(c, language: "zh-Hans", terms: .windows) == ["截图 · 2 行（本机识别）", "图片不会离开这台电脑，只发送认出的文字"])
        // In the panel, each a line of the header.
        #expect(PanelPresenter(config: .default, language: "en", terms: .windows).model(for: c).header
                == ["Screenshot · 2 lines (read on this PC)", "The image stays on this PC; only its text is sent"])
    }

    // MARK: - Results

    /// "@improve 你好" sent (Space picks 你好, Space again sends it): request 1 in flight. `letters`: the command picked
    /// ("t": "@translate 你好").
    func translating(_ letters: String = "i") -> Composer {
        let c = composer()
        _ = c.handleKeyDown(at)
        type(letters, c)
        _ = c.handleKeyDown(tab)
        type("nihao", c)
        _ = c.handleKeyDown(spaceKey)
        _ = c.handleKeyDown(spaceKey)
        return c
    }

    /// An AI command's answer (0.7.8): its versions in the drafts block, each with the label the AI gave it.
    let result = ConversionResult(versions: [CandidateLine("```drafts\nlabel: Casual\nHi there.\n---\nlabel: Plain\nHello.\n```")])

    @Test func whileTheAIWritesThePanelSaysSo() throws {
        let c = translating()
        guard case .translating = c.phase else {
            Issue.record("not translating: \(c.phase)")
            return
        }
        // Only the sentence as typed so far, the original, which no digit picks yet; the status says the AI is at work.
        #expect(c.choices.isEmpty && c.chatPicks.map(\.kind) == [.original])
        let model = zh.model(for: c)
        // The footer says the status's word, not another one (owner, 0.7.8).
        #expect(model.footer == "AI 润色中… · 可以接着打下一个问题 · Esc 关闭")
        #expect(model.status == .loading("AI 润色中…"))
        #expect(en.model(for: c).status == .loading("Polishing…"))
        // @translate's says it translates.
        let translate = translating("t")
        #expect(zh.model(for: translate).status == .loading("AI 翻译中…"))
        #expect(en.model(for: translate).status == .loading("Translating…"))
    }

    @Test func resultsAreTheConversationsRowsWithTheTimeTheyTook() throws {
        let c = translating()
        _ = c.receive(result, isFinal: true, id: 1)
        try #require(c.phase == .choosing)
        let timed = PanelPresenter(config: .default, language: "zh-Hans", elapsed: 1.24)
        let model = timed.model(for: c)
        // The text sent, its versions with their labels, then the original (`0`); the next instruction's line selected,
        // ⇧⏎'s mark on version 1.
        #expect(model.transcript && model.rows.map(\.label) == ["", "1", "2", "0"])
        #expect(model.rows.map(\.text) == ["问：你好", "Hi there.", "Hello.", "你好"])
        #expect(model.rows.map(\.comment) == ["", "Casual", "Plain", "原文"])
        #expect(model.highlighted == nil && model.chat?.inserts == 1)
        #expect(model.detail == "1.2s")
        // From the cache it says so; a notice is over either.
        #expect(PanelPresenter(config: .default, language: "en", elapsed: 1.24, fromCache: true).model(for: c).detail == "cached")
        #expect(PanelPresenter(config: .default, language: "en", notice: "已复制", elapsed: 1.24).model(for: c).detail == "已复制")
    }

    @Test func valuesHiddenFromTheAIAreSaidBesideTheTime() throws {
        let c = translating()
        _ = c.receive(result, isFinal: true, id: 1)
        try #require(c.phase == .choosing)
        let model = PanelPresenter(config: .default, language: "en", elapsed: 2, hidden: 2).model(for: c)
        #expect(model.detail == "2 items hidden from the AI · 2.0s")
        #expect(PanelRedaction.hiddenLine(1, language: "zh-Hans") == "已对 AI 隐藏 1 项")
        // Before any result there's nothing to say.
        var idle = PanelModel(detail: "x")
        PanelRedaction.annotate(&idle, choices: [], hidden: 2, phase: .idle, language: "en")
        #expect(idle.detail == "x")
    }

    /// A result whose placeholder the model changed past telling is marked, beside what its row says; the sentence as
    /// typed, a result with the value put back and a row still coming in aren't.
    @Test func aRowWhosePlaceholderChangedIsMarked() {
        let choices = [
            Composer.Choice(label: "0", kind: .original, text: "mail ada@example.com", isComplete: true),
            Composer.Choice(label: "1", kind: .version, text: "write to EMAIL_1 today", isComplete: true),
            Composer.Choice(label: "2", kind: .version, text: "write to ada@example.com", isComplete: true),
            Composer.Choice(label: "3", kind: .version, text: "EMAIL_1 again", isComplete: false),
            Composer.Choice(label: "4", kind: .translation("ja"), text: "[EMAIL_1] に書く", isComplete: true),
        ]
        var model = PanelModel(rows: choices.map { PanelModel.Row(label: $0.label, text: $0.text, kind: .translation) },
                               detail: "1.0s")
        model.rows[4].comment = "日语"
        PanelRedaction.annotate(&model, choices: choices, hidden: 1, phase: .choosing, language: "en")
        #expect(model.rows.map(\.comment) == ["", "⚠ placeholder changed", "", "", "日语 · ⚠ placeholder changed"])
        #expect(model.detail == "1 item hidden from the AI · 1.0s")
        #expect(PanelRedaction.changed(language: "zh-Hans") == "⚠ 占位符被改动")
    }

    // MARK: - An @question conversation

    let commandReturn = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .command)

    /// "@question what is rust" ⏎ in English, answered (request 1); then `followUps`, each asked with ⇧⏎ and answered.
    func conversation(handoff: [ChatHandoff.Destination] = [.claudeCode, .claudeWeb, .chatgpt, .copy],
                      followUps: [(String, String)] = []) -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.handoffChoices = handoff
        c.remembersQuestions = false
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        for ch in "question" { _ = c.handleKeyDown(k(String(ch))) }
        _ = c.handleKeyDown(tab)
        for ch in "what is rust" { _ = c.handleKeyDown(ch == " " ? spaceKey : k(String(ch))) }
        _ = c.handleKeyDown(enterKey)
        _ = c.receive(ConversionResult(versions: [CandidateLine("A systems language.")]), isFinal: true, id: 1)
        for (question, answer) in followUps {
            for ch in question { _ = c.handleKeyDown(ch == " " ? spaceKey : k(String(ch))) }
            let started = c.handleKeyDown(enterKey).effects.lazy.compactMap { effect -> Int? in
                if case let .startRefine(_, id) = effect { return id } else { return nil }
            }.first
            if let started { _ = c.receive(ConversionResult(versions: [CandidateLine(answer)]), isFinal: true, id: started) }
        }
        return c
    }

    /// Its rounds as a chat, oldest first (0.7.8): what was asked ("You", under the round's name) and answered ("AI"), their
    /// text read "Q: " and "A: " as before; a click on an answer picks its round, on a question nothing; nothing is
    /// highlighted once the answer is in (the line is), ↑ moves onto the latest answer, then the one before; the line of
    /// input is the next question, at the bottom, its caret after what is typed, and the header says the round, with no
    /// maximum.
    @Test func aConversationIsItsRoundsAsAChat() throws {
        let c = conversation(followUps: [("who made it", "Graydon Hoare.")])
        try #require(c.isQuestionChat && c.phase == .choosing && c.chatRounds.count == 2)
        let model = en.model(for: c)
        #expect(model.transcript)
        #expect(model.rows.map(\.text) == ["Q: what is rust", "A: A systems language.", "Q: who made it", "A: Graydon Hoare."])
        #expect(model.rows.map(\.said) == ["what is rust", "A systems language.", "who made it", "Graydon Hoare."])
        #expect(model.rows.map(\.chatLine) == [.question(badge: "You", prefix: "Q: ", round: "Round 1"), .answer(badge: "AI", prefix: "A: "),
                                               .question(badge: "You", prefix: "Q: ", round: "Round 2"), .answer(badge: "AI", prefix: "A: ")])
        #expect(model.rows.map(\.label) == ["", "1", "", "2"] && model.rows.map(\.choice) == [nil, 0, nil, 1])
        #expect(model.rows.map(\.pickable) == [false, true, false, true])
        #expect(model.rows.map(\.kind) == [.original, .original, .translation, .translation])
        #expect(model.chat?.current == 2 && model.chat?.earlier == "↑ Round 1" && model.chat?.inserts == 3)
        #expect(model.highlighted == nil && c.chatHighlight == nil && c.highlighted == 1, "the next question's line")
        _ = c.handleKeyDown(upKey)
        #expect(en.model(for: c).highlighted == 3, "↑: onto the latest answer")
        _ = c.handleKeyDown(upKey)
        #expect(en.model(for: c).highlighted == 1 && en.model(for: c).chat?.inserts == 1, "↑: the first answer, ⇧⏎'s mark on it")
        #expect(model.input == PanelModel.Input(text: "", caret: 0) && model.chat?.placeholder == "Ask a follow-up…")
        #expect(model.handoff == nil && model.header.isEmpty)
        #expect(model.footer == "⏎ ask · ⇧⏎ insert · 1–2 pick · Esc close")
        #expect(zh.model(for: c).footer == "⏎ 追问 · ⇧⏎ 上屏 · 1–2 选 · Esc 关闭")
        #expect(zh.model(for: c).chat?.title.hasSuffix(" · 第 2 轮") == true && model.chat?.title.hasSuffix(" · Round 2") == true)
        for ch in "when" { _ = c.handleKeyDown(k(String(ch))) }
        #expect(en.model(for: c).input == PanelModel.Input(text: "when", caret: 4))
    }

    /// With ⌘⏎ (at any round: there is no last one), where it can go on: a title, and the destinations with the
    /// shortcuts that pick them.
    @Test func whereAConversationCanGoOn() throws {
        let c = conversation(handoff: [.claudeCode, .claudeWeb, .chatgpt, .gemini, .copy],
                             followUps: [("who made it", "Graydon Hoare.")])
        try #require(!c.showsHandoff)
        _ = c.handleKeyDown(commandReturn)
        try #require(c.showsHandoff)
        let model = en.model(for: c)
        let handoff = try #require(model.handoff)
        #expect(handoff.title == "Continue in Claude or another AI")
        #expect(handoff.choices.map(\.shortcut) == ["1", "2", "3", "4", "5"])  // ⌥ said in the footer (owner, 0.7.5)
        #expect(handoff.choices.map(\.name) == ["Claude Code", "Claude", "ChatGPT", "Gemini", "Copy"])
        #expect(model.input == nil, "nothing typed to take along")
        #expect(model.footer == "⌥+number continue · ⇧⏎ insert · 1–2 pick · ⌘C copy · Esc close")
        // What is typed goes along: its line under the choices.
        for ch in "and" { _ = c.handleKeyDown(k(String(ch))) }
        let typed = en.model(for: c)
        #expect(typed.input == PanelModel.Input(text: "and", caret: 3))
        #expect(typed.footer == "⌥+number continue, with what you typed · ⇧⏎ insert · 1–2 pick · ⌘C copy · Esc close")
        // On Windows, picked with Ctrl.
        let onWindows = windows(c)
        #expect(onWindows.handoff?.choices.map(\.shortcut) == ["1", "2", "3", "4", "5"])
        #expect(onWindows.footer == "Alt+number continue, with what you typed · Shift+Enter insert · 1–2 pick · Ctrl+C copy · Esc close")
        // At the first round too.
        let early = conversation(handoff: [.copy])
        #expect(en.model(for: early).handoff == nil)
        _ = early.handleKeyDown(commandReturn)
        #expect(en.model(for: early).handoff == PanelModel.Handoff(title: "Continue in Claude or another AI",
                                                                   choices: [.init(shortcut: "1", name: "Copy")]))
        #expect(en.model(for: early).footer.hasPrefix("⌥+number continue · "))
    }

    /// An answer whose placeholder the model changed past telling is marked on its row; the detail says what was hidden.
    @Test func aConversationsChangedPlaceholderIsMarked() throws {
        let c = conversation(followUps: [("and its email", "Write to EMAIL_1.")])
        try #require(c.chatRounds.count == 2)
        let model = PanelPresenter(config: .default, language: "en", elapsed: 1, hidden: 1).model(for: c)
        #expect(model.rows.map(\.comment) == ["", "", "", "⚠ placeholder changed"])
        #expect(model.detail == "1 item hidden from the AI · 1.0s")
        #expect(PanelPresenter(config: .default, language: "en", elapsed: 1).model(for: c).rows.allSatisfy { $0.comment.isEmpty })
    }

    /// Who answered an `@question`, in its footer: the session's CLI, a new conversation, the tokens it used; the AI
    /// provider (said by its note already when it answered for a session that couldn't); nothing on a saved answer.
    @Test func theFooterSaysWhoAnswered() throws {
        let c = conversation()
        try #require(c.isQuestionChat && c.phase == .choosing)
        let session = PanelPresenter.Answer(by: .claudeSession, newConversation: true, tokens: 12_345)
        #expect(PanelPresenter(config: .default, language: "en", elapsed: 2, answer: session).model(for: c).detail
                == "Claude Code · new conversation · 12k tokens · 2.0s")
        #expect(PanelPresenter(config: .default, language: "zh-Hans", elapsed: 2, answer: session).model(for: c).detail
                == "Claude Code · 新对话 · 12k tokens · 2.0s")
        // A follow-up in the same conversation, from a CLI that says no tokens.
        #expect(PanelPresenter(config: .default, language: "en", elapsed: 1, answer: .init(by: .kiroSession)).model(for: c).detail
                == "Kiro CLI · 1.0s")
        #expect(PanelPresenter(config: .default, language: "en", elapsed: 1, answer: .init(by: .provider)).model(for: c).detail
                == "AI provider · 1.0s")
        #expect(PanelPresenter(config: .default, language: "zh-Hans", elapsed: 1, answer: .init(by: .provider)).model(for: c).detail
                == "AI 服务 · 1.0s")
        let note = "The Codex session didn't respond; the AI provider answered this time"
        #expect(PanelPresenter(config: .default, language: "en", elapsed: 1, note: note, answer: .init(by: .provider))
                .model(for: c).detail == note + " · 1.0s")
        #expect([850, 1234, 9999, 12_345].map(PanelPresenter.count) == ["850", "1.2k", "9.9k", "12k"])
    }

    // MARK: - Voice input

    /// A composer as if voice input were on, its voice key held down until dictation started.
    func dictating(key: ActionKey = .space) throws -> (Composer, Int) {
        let c = Composer(engine: FakeEngine(), voiceEnabled: true, actionKey: key)
        c.commands = Command.builtins
        _ = c.handleFlagsChanged(keyCode: VirtualKey.function, modifiers: .function, timestamp: 0)
        _ = c.voiceHoldElapsed()
        return (c, try #require(c.voice.id))
    }

    #if canImport(AppKit)
    /// VoiceOver is told the words heard so far (they show in the input line, which is no element of the panel's): with
    /// nothing heard, or with no voice mark, the status as ever.
    @MainActor @Test func voiceOverIsToldTheWordsHeard() {
        var model = PanelModel(status: .hint("Listening…"), statusIcon: .listening, input: .init(text: "hello there", caret: 11))
        #expect(PanelAccessibility.spoken(model) == "hello there")
        model.input = nil
        #expect(PanelAccessibility.spoken(model) == "Listening…")
        model = PanelModel(status: .hint("⏎ → Notes"), input: .init(text: "nihao", caret: 5))
        #expect(PanelAccessibility.spoken(model) == "⏎ → Notes")
    }
    #endif

    /// Holding fn (the voice key) and letting it go: the status line says it listens, then, once the key is let
    /// go, that it recognizes until the final text is in, after voice input's mark (`statusIcon`, each shell drawing its
    /// own: no emoji in the status's text). What was heard shows once: in the input line, never in the status too.
    @Test func voiceInputsStatusSaysWhatGoesOnAndTheWordsShowOnceInTheInputLine() throws {
        let (c, id) = try dictating()
        func status(_ presenter: PanelPresenter) -> (PanelModel.Status, PanelModel.StatusIcon?) {
            let model = presenter.model(for: c)
            #expect(!(model.statusText ?? "").unicodeScalars.contains { $0.properties.isEmojiPresentation || $0.value == 0x1F399 },
                    "\(model.status)")
            return (model.status, model.statusIcon)
        }
        #expect(status(zh) == (.hint("正在听…"), .listening) && status(en) == (.hint("Listening…"), .listening))
        #expect(zh.model(for: c).inputLine == nil)  // nothing heard yet
        _ = c.voiceText("我今天", id: id)
        #expect(status(zh) == (.hint("正在听…"), .listening) && status(en) == (.hint("Listening…"), .listening))
        for presenter in [zh, en] {
            let model = presenter.model(for: c)
            #expect(model.inputLine == "我今天▏" && model.statusText?.contains("我今天") == false, "\(model)")
        }
        // fn named alone (it has no side); Windows' right Ctrl with its side.
        #expect(zh.model(for: c).footer == "松开 fn 结束 · Esc 取消" && en.model(for: c).footer == "Release fn to stop · Esc cancel")
        #expect(windows(c).footer == "Release right Ctrl to stop · Esc cancel" && windows(c, language: "zh-Hans").footer == "松开右 Ctrl 结束 · Esc 取消")
        _ = c.handleFlagsChanged(keyCode: VirtualKey.function, modifiers: [], timestamp: 0)
        #expect(c.voice == .finishing(id: id, text: "我今天"))
        #expect(status(zh) == (.hint("识别中…"), .recognizing) && status(en) == (.hint("Recognizing…"), .recognizing))
        // The footer only says what Esc does: the status says it recognizes.
        let (zhModel, enModel) = (zh.model(for: c), en.model(for: c))
        #expect(zhModel.inputLine == "我今天▏" && zhModel.statusText == "识别中…")
        #expect(zhModel.footer == "Esc 取消" && enModel.footer == "Esc cancel")
        #expect(zhModel.footerHints.note == nil && zhModel.footerHints.hints == [PanelModel.Hint("Esc", "取消")])
        _ = c.voiceFinished("我今天有点不舒服", id: id)
        #expect(c.voice == .off && zh.model(for: c).statusIcon == nil && en.model(for: c).statusIcon == nil)

        // Let go before anything was heard: it says it recognizes, with no input line.
        let (d, _) = try dictating()
        _ = d.handleFlagsChanged(keyCode: VirtualKey.function, modifiers: [], timestamp: 0)
        let (zhEmpty, enEmpty) = (zh.model(for: d), en.model(for: d))
        #expect(zhEmpty.status == .hint("识别中…") && zhEmpty.statusIcon == .recognizing && zhEmpty.inputLine == nil)
        #expect(enEmpty.status == .hint("Recognizing…") && enEmpty.statusIcon == .recognizing)
        // Nothing else has a mark on its status.
        #expect(zh.model(for: composer()).statusIcon == nil && PanelModel.notice("英").statusIcon == nil)
    }

    /// Dictating after a command's name, Return pressed with the voice key still held (fn: Return with no modifier): what
    /// was heard shows after the command in the input line, once; the footer says it sends once recognized.
    @Test func voiceAfterACommandShowsTheWordsOnceAndSaysItSendsOnceRecognized() throws {
        let c = composer(key: .enter)
        improveDraft(c)
        c.voiceEnabled = true
        _ = c.handleFlagsChanged(keyCode: VirtualKey.function, modifiers: .function, timestamp: 0)
        _ = c.voiceHoldElapsed()
        let id = try #require(c.voice.id)
        _ = c.voiceText("你好", id: id)
        #expect(zh.model(for: c).inputLine == "improve › 你好▏" && zh.model(for: c).statusText == "正在听…")
        #expect(zh.model(for: c).footer == "松开 fn 结束 · ⏎ 直接执行 · Esc 取消")
        #expect(en.model(for: c).footer == "Release fn to stop · ⏎ run now · Esc cancel")
        #expect(windows(c).footer == "Release right Ctrl to stop · Enter run now · Esc cancel")
        _ = c.handleKeyDown(KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r"))
        #expect(c.actsAfterVoice)
        let (zhModel, enModel) = (zh.model(for: c), en.model(for: c))
        #expect(zhModel.inputLine == "improve › 你好▏" && zhModel.statusText == "识别中…" && zhModel.statusIcon == .recognizing)
        #expect(zhModel.footer == "识别完就发送 · Esc 取消" && enModel.footer == "Sends once recognized · Esc cancel")
    }

    /// The marks a shell draws (`StatusIcon`).
    @Test func theStatusMarksAreTheListAShellDraws() {
        #expect(PanelModel.StatusIcon.allCases.map(\.rawValue) == ["listening", "recognizing"])
    }

    // MARK: - Notices and the chip

    @Test func aNoticeOnItsOwnIsAHint() {
        #expect(PanelModel.notice("已复制") == PanelModel(status: .hint("已复制")))
    }

    @Test func theChipListsTheLanguagesWithTheTargetChecked() {
        let chip = TranslateMode.Chip(source: .chinese, target: .english, choices: [.english, OutputLanguage("ja")])
        let zh = PanelPresenter.chipModel(chip, notice: "英", language: "zh-Hans")
        #expect(zh.rows.map(\.label) == ["✓", ""])
        #expect(zh.rows.map(\.text) == ["英文", "日语"])
        #expect(zh.status == .hint("英"))
        #expect(zh.chip == PanelModel.Chip(source: "中", target: "英"))
        #expect(PanelPresenter.chipModel(chip, notice: nil, language: "zh-Hant").chip == PanelModel.Chip(source: "中", target: "英"))
        let en = PanelPresenter.chipModel(TranslateMode.Chip(source: .chinese, target: .english), notice: nil, language: "en")
        #expect(en.chip == PanelModel.Chip(source: "ZH", target: "EN") && en.rows.isEmpty && en.status == .none)
    }
}


/// The icons as data (`IconToken`): no interface language.
struct IconTokenTests {
    @Test func colorsByName() {
        #expect(IconToken.Color.named("#34C759") == .rgb(red: 0x34, green: 0xC7, blue: 0x59))
        #expect(IconToken.Color.named(" systemBlue ") == .blue && IconToken.Color.named("Grey") == .gray)
        #expect(IconToken.Color.named("black") == .grayscale(0.15))
        #expect(IconToken.Color.named("") == nil && IconToken.Color.named("chartreuse") == nil && IconToken.Color.named(nil) == nil)
        #expect(IconToken.Color.named("#12345") == nil)
    }

    /// Each built-in command has a built-in icon of its own; none is the generic one.
    @Test func eachBuiltInCommandHasItsOwn() {
        let builtins = [Command.improve, .translate, .question, .reply, .agent, .open, .note, .reminder, .js, .tasks,
                        .settings, .imessage, .reportIssue]
        let glyphs = builtins.map { IconToken.command($0).glyph }
        #expect(Set(glyphs.map { "\($0)" }).count == builtins.count, "one each")
        #expect(glyphs.allSatisfy { if case let .builtin(builtin) = $0 { return builtin != .command } else { return false } })
        #expect(IconToken.command(Command(name: "made-up", kind: .convert)).glyph == .builtin(.command))
    }

    /// The list a shell maps (`Builtin`): its names are the ones documented, each with an Apple symbol.
    @Test func theBuiltInsAreTheListAShellMaps() {
        #expect(IconToken.Builtin.allCases.map(\.rawValue) == [
            "improve", "translate", "question", "reply", "agent", "open", "note", "reminder", "javascript",
            "tasks", "settings", "message", "reportIssue", "stats", "command", "plugin", "link", "prompt", "run",
            "terminal", "snippet", "scriptInsert", "scriptShow", "scriptList", "scriptSilent", "scriptBackground",
            "scriptStatus", "done", "working", "needsYou", "image",
        ])
        #expect(IconToken.Builtin.allCases.allSatisfy { !$0.appleSymbol.isEmpty && IconToken.Builtin(rawValue: $0.rawValue) == $0 })
    }

    /// A script extension's own glyph, one of emoji, image or symbol, falls back to the icon for what it does.
    @Test func aScriptNamesItsOwnWithAFallback() {
        var script = ScriptCommand(file: URL(fileURLWithPath: "/tmp/s.sh"), name: "s")
        let plain = IconToken.script(script)
        #expect(plain == IconToken(.scriptInsert, color: .teal) && plain.fallback == .scriptInsert)
        script.icon = .symbol("airplane")
        #expect(IconToken.script(script).glyph == .symbol("airplane", fallback: .scriptInsert))
        script.icon = .emoji("🍅")
        #expect(IconToken.script(script).glyph == .emoji("🍅", fallback: .scriptInsert))
        script.icon = .image(URL(fileURLWithPath: "/tmp/icon.png"))
        #expect(IconToken.script(script).glyph == .image(path: "/tmp/icon.png", fallback: .scriptInsert))
        script.output = .list
        #expect(IconToken.script(script).fallback == .scriptList)
    }

    /// A plugin's and a custom command's own symbol falls back to the icon for what they are.
    @Test func pluginsAndCustomCommandsFallBackByWhatTheyAre() {
        var manifest = PluginManifest(name: "stock", version: "1", type: .prompt, prompt: "x")
        let directory = URL(fileURLWithPath: "/tmp/stock")
        #expect(IconToken.plugin(InstalledPlugin(manifest: manifest, directory: directory, isLocal: true)) == IconToken(.plugin, color: .pink))
        manifest.icon = "chart.line.uptrend.xyaxis"
        manifest.color = "green"
        #expect(IconToken.plugin(InstalledPlugin(manifest: manifest, directory: directory, isLocal: true))
                == IconToken(.symbol("chart.line.uptrend.xyaxis", fallback: .plugin), color: .green))
        manifest.type = .link
        #expect(IconToken.plugin(InstalledPlugin(manifest: manifest, directory: directory, isLocal: true)).fallback == .link)
        let top = CustomCommand(name: "top", type: .terminal, argv: ["/usr/bin/top"])
        #expect(IconToken.custom(top) == IconToken(.terminal, color: .grayscale(0.25)))
        let mine = CustomCommand(name: "mine", type: .prompt, prompt: "x", icon: "star.fill", color: "#FF0000")
        #expect(IconToken.custom(mine) == IconToken(.symbol("star.fill", fallback: .prompt), color: .rgb(red: 255, green: 0, blue: 0)))
    }

    @Test func aTasksStateIsItsOwn() {
        #expect([AgentSession.Progress.done, .working, .needsYou].map { IconToken.progress($0).glyph }
                == [.builtin(.done), .builtin(.working), .builtin(.needsYou)])
    }
}
