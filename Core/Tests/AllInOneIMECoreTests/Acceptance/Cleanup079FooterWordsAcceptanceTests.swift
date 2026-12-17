import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for the UI cleanup of 0.7.9, round 1, requirement R2 ("One word for each footer action") and R4.4,
// written from the spec (aio-notes/cleanup079/SPEC-r1.md, "The word list" and R2) by a separate agent (AGENTS.md rule
// 11): the implementer never edits this file; if a test looks wrong, say so in the PR.
//
// The word list: the bare verb, no "-s", no "to". `insert` / 「上屏」, `close` / 「关闭」, `choose` / 「选择」 (↑↓), `pick` /
// 「选」 (a key that takes a row), `as typed` / 「原样输入」, `back to edit` / 「返回修改」, `previous` / 「上一版」, `ask` /
// 「提问」, `select more` / 「多选」, `type the filter` / 「输入筛选的字」, `delete` / 「删字」. Each footer below is the
// whole footer (`PanelModel.footer`), exactly as the spec's tables give it, on the Mac's key names (`MacTerms`).
//
// Surfaces, driven through what exists today:
//   R2.1 clipboard history (⌃V in a field: `FakeHost`, as ClipboardHistoryFilterTests drives it), all nine footers;
//   R2.2 suggestions (the suggestions world of SuggestionsAcceptanceTests.swift);
//   R2.3 the "@" list, R2.4 the command palette ("@" inside a command's text), R2.5 the recipient list, R2.6 results
//        (`@imessage`'s message to confirm; `@reply`'s three replies refined with ⌘R), R2.7 the recent questions:
//        the composer's keys and the presenter's model (`PanelPresenter.model(for:)`);
//   R2.8 the keycap word for ⌥+number (`PanelModel.hints`).
// The rule is also checked as a sweep over Core's sources (`noFooterInCoreHoldsAnOldWord`): every footer-like text in
// `Core/Sources` (a string literal with "Esc" and " · ", as every footer of R2 has) is free of the old words, so a footer
// added later can't bring one back silently.
//
// Assumptions where the spec leaves a choice:
// 1. Chinese is the interface language "zh" for the sessions (as ClipboardHistoryFilterTests sets it) and "zh-Hans" for
//    the presenter. The paste key is the Mac's `PlatformTerms.mac.paste` (the spec writes it "⌘V"; the Mac's name today is
//    "⌃V", the input method's own paste).
// 2. R2.3 state 2 ("text after @, nothing offered") is reached as OneAtTests reaches it: "@hello" in an app with No AI.
// 3. The palette is reached by "@" typed inside `@improve`'s text (it offers `@translate` there). Its other form,
//    "⟨action key⟩ run · Tab / Space pick · Esc cancel" (a script extension that takes no input highlighted), is checked
//    by the sweep only: no script is offered inside a text today (`CommandPlan.canBeInner`), so no key reaches it.
// 4. The sweep's exception is `Space picks` (the spec: "Not in this round: Space picks, Space picks a word").
@Suite(MacTerms())
struct Cleanup079FooterWordsAcceptanceTests {
    let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")
    let controlV = KeyEvent(keyCode: 0x09, characters: "\u{16}", charactersIgnoringModifiers: "v", modifiers: .control)
    let commandR = KeyEvent(keyCode: 0x0F, characters: "r", charactersIgnoringModifiers: "r", modifiers: .command)

    func presenter(_ language: String) -> PanelPresenter { PanelPresenter(config: .default, language: language, terms: .mac) }
    var en: PanelPresenter { presenter("en") }
    var zh: PanelPresenter { presenter("zh-Hans") }

    func type(_ s: String, _ c: Composer) {
        for ch in s { _ = c.handleKeyDown(ch == "@" ? at : ch == " " ? spaceKey : k(String(ch))) }
    }

    // MARK: - R2.1 Clipboard history

    /// A focused field, its history `texts` (newest first), and `before` done before ⌃V (typing a command's draft).
    func clipboard(_ texts: [String], before: ((FakeHost) -> Void)? = nil) -> FakeHost {
        let composer = Composer()
        composer.setInputMode(.english)
        let host = FakeHost(services: SessionServices(loadSettings: { .default }), composer: composer)
        host.clipboardNow = Date(timeIntervalSince1970: 1_000_000)
        host.clipboardHistory = texts.enumerated().map { index, text in
            ClipboardHistoryItem(text: text, copiedAt: host.clipboardNow.addingTimeInterval(-Double(index + 1) * 60))
        }
        host.clipboard = .text(texts[0])
        host.keepClipboardHistory()
        host.focus()
        before?(host)
        #expect(host.press(FakeHost.controlV), "⌃V shows the history")
        return host
    }

    static let eight = (1...8).map { "memo \($0)" }, five = ["one", "two", "three", "four", "five"]

    /// The nine footers of clipboard history in the interface language `language`, each by the state it is in.
    func clipboardFooters(_ language: String) async -> [String: String] {
        await withInterfaceLanguage(language) {
            var footers: [String: String] = [:]
            func footer(_ host: FakeHost) -> String { host.panel?.footer ?? "<no panel>" }
            // 8: more rows than a page, typing filters.
            let paged = clipboard(Self.eight)
            footers["8 paged"] = footer(paged)
            // 5: one filter typed (it keeps all eight), 1: a filter that keeps none.
            paged.type("memo")
            footers["5 filtered"] = footer(paged)
            // 2: rows selected with a filter typed.
            paged.press(FakeHost.shiftDown)
            footers["2 selecting, filtered"] = footer(paged)
            let none = clipboard(Self.eight)
            none.type("memx")
            footers["1 no row"] = footer(none)
            // 9: a page of rows.
            footers["9 one page"] = footer(clipboard(Self.five))
            // 3, 4: rows selected, more than a page or one page.
            let selectingPaged = clipboard(Self.eight)
            selectingPaged.press(FakeHost.shiftDown)
            footers["3 selecting, paged"] = footer(selectingPaged)
            let selecting = clipboard(Self.five)
            selecting.press(FakeHost.shiftDown)
            footers["4 selecting, one page"] = footer(selecting)
            // 6, 7: inside a command, where what is typed is the command's text (no filter).
            footers["6 command, paged"] = footer(clipboard(Self.eight) { host in
                host.press(FakeHost.escape)
                host.type("@improve ")
            })
            footers["7 command, one page"] = footer(clipboard(Self.five) { host in
                host.press(FakeHost.escape)
                host.type("@improve ")
            })
            return footers
        }
    }

    @Test func r2_1_clipboardHistorysNineFootersInEnglish() async {
        let footers = await clipboardFooters("en")
        let expected = [
            "1 no row": "⌫ delete · Esc close",
            "2 selecting, filtered": "⏎ insert, one per line · ⇧↑⇧↓ select · → type the filter · Esc close",
            "3 selecting, paged": "⏎ insert, one per line · ⇧↑⇧↓ select · ← → page · Esc close",
            "4 selecting, one page": "⏎ insert, one per line · ⇧↑⇧↓ select · → or Esc close",
            "5 filtered": "⏎ insert · ↑↓ choose · ⇧↓ select more · → type the filter · Esc close",
            "6 command, paged": "⏎ insert · ↑↓ choose · ← → page · ⇧↓ select more · Esc close",
            "7 command, one page": "⏎ insert · ↑↓ choose · ⇧↓ select more · → or Esc close",
            "8 paged": "⏎ insert · ↑↓ choose · ← → page · type to filter · ⇧↓ select more · Esc close",
            "9 one page": "⏎ insert · ↑↓ choose · type to filter · ⇧↓ select more · → or Esc close",
        ]
        for (state, footer) in expected.sorted(by: { $0.key < $1.key }) {
            #expect(footers[state] == footer, "\(state): \(footers[state] ?? "-")")
        }
    }

    @Test func r2_1_clipboardHistorysNineFootersInChinese() async {
        let footers = await clipboardFooters("zh")
        let expected = [
            "1 no row": "⌫ 删字 · Esc 关闭",
            "2 selecting, filtered": "⏎ 一行一条上屏 · ⇧↑⇧↓ 多选 · → 输入筛选的字 · Esc 关闭",
            "3 selecting, paged": "⏎ 一行一条上屏 · ⇧↑⇧↓ 多选 · ← → 翻页 · Esc 关闭",
            "4 selecting, one page": "⏎ 一行一条上屏 · ⇧↑⇧↓ 多选 · → 或 Esc 关闭",
            "5 filtered": "⏎ 上屏 · ↑↓ 选择 · ⇧↓ 多选 · → 输入筛选的字 · Esc 关闭",
            "6 command, paged": "⏎ 上屏 · ↑↓ 选择 · ← → 翻页 · ⇧↓ 多选 · Esc 关闭",
            "7 command, one page": "⏎ 上屏 · ↑↓ 选择 · ⇧↓ 多选 · → 或 Esc 关闭",
            "8 paged": "⏎ 上屏 · ↑↓ 选择 · ← → 翻页 · 打字筛选 · ⇧↓ 多选 · Esc 关闭",
            "9 one page": "⏎ 上屏 · ↑↓ 选择 · 打字筛选 · ⇧↓ 多选 · → 或 Esc 关闭",
        ]
        for (state, footer) in expected.sorted(by: { $0.key < $1.key }) {
            #expect(footers[state] == footer, "\(state): \(footers[state] ?? "-")")
        }
    }

    /// Must not change: the first-time line, and what the keys do (⏎ puts the row in, Esc closes with nothing put in).
    @Test func r2_1_theFirstTimeLineAndTheKeysStay() async {
        await withInterfaceLanguage("en") {
            let composer = Composer()
            composer.setInputMode(.english)
            let first = FakeHost(services: SessionServices(loadSettings: { .default }), composer: composer)
            first.clipboardHistory = [ClipboardHistoryItem(text: "one", copiedAt: Date())]
            first.clipboard = .text("one")
            first.firstClipboardPanel = true
            first.keepClipboardHistory()
            first.focus()
            #expect(first.press(FakeHost.controlV))
            #expect(first.panel?.footer == "Kept on this Mac only; turn it off in Settings → Common → Clipboard history",
                    "\(first.panel?.footer ?? "-")")

            let inserts = clipboard(Self.five)
            #expect(inserts.press(FakeHost.enter) && inserts.document == "one" && inserts.panel == nil, "\(inserts.document)")
            let closes = clipboard(Self.five)
            #expect(closes.press(FakeHost.escape) && closes.document.isEmpty && closes.panel == nil, "\(closes.document)")
        }
    }

    // MARK: - R2.2 Suggestions

    func suggestionsFooter(_ language: String) async throws -> String {
        try await withInterfaceLanguage(language) {
            let world = SuggestionsWorld()
            world.config.uiLanguage = language
            try world.github()
            world.runtime.holdLoads = false
            let field = world.field()
            field.type("#7")
            #expect(field.waitForIssues(["#7001", "#7002", "#7090", "#7100", "#789"]))
            return field.host.panel?.footer ?? "<no panel>"
        }
    }

    @Test func r2_2_theSuggestionsFooter() async throws {
        let english = try await suggestionsFooter("en")
        #expect(english == "Tab or ⏎ insert · ↑↓ choose · → or Esc close", "was \"Tab or ⏎ inserts · ↑↓ to pick · → or Esc hides\": \(english)")
        let chinese = try await suggestionsFooter("zh")
        #expect(chinese == "Tab 或 ⏎ 上屏 · ↑↓ 选择 · → 或 Esc 关闭", "was 「Tab 或 ⏎ 插入 · ↑↓ 选择 · → 或 Esc 隐藏」: \(chinese)")
    }

    // MARK: - R2.3 The "@" list, R2.8 the keycap word for ⌥+number

    @Test func r2_3_theMagicKeyAloneWithNothingOffered() throws {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.setInputMode(.english)
        c.commands = []
        _ = c.handleKeyDown(at)
        try #require(c.oneAt != nil && c.oneAtRows.isEmpty, "the premise: \"@\" alone, nothing offered")
        #expect(en.model(for: c).footer == "⏎ as typed · Esc cancel", "was \"⏎ types it as typed · Esc cancel\": \(en.model(for: c).footer)")
        #expect(zh.model(for: c).footer == "⏎ 原样输入 · Esc 取消", "Chinese does not change: \(zh.model(for: c).footer)")
    }

    @Test func r2_3_textAfterTheMagicKeyWithNothingOffered() async {
        for (language, expected, word) in [("en", "⏎ / Esc as typed", "as typed"), ("zh", "⏎ / Esc 原样输入", "原样输入")] {
            await withInterfaceLanguage(language) {
                var config = Config.default
                config.uiLanguage = language
                config.appProfiles["com.example.editor"] = AppProfile(noAI: true)
                var services = SessionServices(loadSettings: { config })
                services.levelOne = { .engine(FakeEngine()) }
                let host = FakeHost(services: services)
                host.focus()
                host.composer.setInputMode(.english)
                host.type("@hello")
                #expect(host.composer.oneAtRows.isEmpty, "the premise: nothing offered")
                let model = host.panel ?? PanelModel()
                #expect(model.footer == expected, "\(language): was \"⏎ types it as typed · Esc as typed\": \(model.footer)")
                // The keycap row shows one hint for the two keys: ⏎ with the words.
                #expect(model.footerHints.hints.first == PanelModel.Hint("⏎", word), "\(language): \(model.footerHints.hints)")
                // Must not change: ⏎ still types it as typed.
                host.press(FakeHost.enter)
                #expect(host.document == "@hello" && !host.composer.isComposing, "\(host.document)")
            }
        }
    }

    @Test func r2_3_theMagicKeyAloneWithRows() throws {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        try #require(!c.oneAtRows.isEmpty, "the premise: \"@\" alone, with rows")
        let english = en.model(for: c), chinese = zh.model(for: c)
        #expect(english.footer == "Type a command's name, or what you want · ⏎ / Tab pick · ↑↓ choose · Esc cancel",
                "was \"… ⏎ / Tab picks · ↑↓ · Esc cancel\": \(english.footer)")
        #expect(chinese.footer == "打命令名，或者想做的事 · ⏎ / Tab 选 · ↑↓ 选择 · Esc 取消",
                "was 「… ⏎ / Tab 选择 · ↑↓ · Esc 取消」: \(chinese.footer)")
        // R2.8: ⌥+number's word is 「选」 in Chinese, "pick" in English (unchanged); the other hints are the presenter's own,
        // as today (must not change).
        #expect(english.hints == [PanelModel.Hint("→", "back to the app"), PanelModel.Hint(en.pickByNumber, "pick"),
                                  PanelModel.Hint("Esc", "cancel")], "\(english.hints)")
        #expect(chinese.hints == [PanelModel.Hint("→", "交还给 App"), PanelModel.Hint(zh.pickByNumber, "选"),
                                  PanelModel.Hint("Esc", "取消")], "was 「直接选」: \(chinese.hints)")
    }

    /// R2.8 in the typed question too: Ask AI's rows, picked by ⌥ and their number.
    @Test func r2_8_askAIsRowsPickByNumberIsXuan() throws {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.setInputMode(.english)
        c.commands = Command.catalog([])
        c.readsFrontContext = { true }
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        type("move the meeting", c)
        try #require(!c.questionAskRows.isEmpty, "the premise: Ask AI's rows offered: \(c.draft)")
        #expect(zh.model(for: c).hints.contains(PanelModel.Hint(zh.pickByNumber, "选")), "was 「直接选」: \(zh.model(for: c).hints)")
        #expect(!zh.model(for: c).hints.contains { $0.text == "直接选" })
        #expect(en.model(for: c).hints.contains(PanelModel.Hint(en.pickByNumber, "pick")), "\(en.model(for: c).hints)")
    }

    // MARK: - R2.4 The command palette

    /// "@improve " picked, then "hi @" and `letters` typed: the palette inside a text (there, the writing command that
    /// pairs with the draft's, and the commands that run inside a text).
    func palette(_ letters: String) throws -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.setInputMode(.english)
        c.commands = Command.catalog([])
        _ = c.handleKeyDown(at)
        type("improve", c)
        _ = c.handleKeyDown(tab)
        try #require(c.draftCommand == .improve, "the premise: @improve picked: \(c.draft)")
        type("hi @" + letters, c)
        try #require(c.paletteQuery == letters && !c.paletteMatches.isEmpty,
                     "the premise: the palette for \(letters): \(c.draft) \(String(describing: c.paletteQuery))")
        return c
    }

    @Test func r2_4_theCommandPalettesFooter() throws {
        let c = try palette("tr")
        #expect(en.model(for: c).footer == "⏎ / Tab / Space pick · Esc cancel", "was \"… Space choose …\": \(en.model(for: c).footer)")
        #expect(zh.model(for: c).footer == "⏎ / Tab / 空格 选 · Esc 取消", "was 「… 空格 选择 …」: \(zh.model(for: c).footer)")
    }

    // MARK: - R2.5 The recipient list, R2.6 results

    var zhang: Recipient { Recipient(name: "张三", handle: "+1 555 0100") }
    var si: Recipient { Recipient(name: "张思", handle: "zs@example.com") }

    /// "@imessage " picked, "zs" typed, two contacts found.
    func recipients() throws -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.setInputMode(.english)
        c.commands = Command.catalog([])
        _ = c.handleKeyDown(at)
        type("ime", c)
        _ = c.handleKeyDown(tab)
        type("zs", c)
        _ = c.receiveRecipients([zhang, si], for: "zs")
        try #require(c.recipientQuery == "zs" && c.currentRecipients.count == 2, "the premise: the recipients listed: \(c.draft)")
        return c
    }

    @Test func r2_5_theRecipientList() throws {
        let c = try recipients()
        #expect(en.model(for: c).footer == "⏎ / Tab pick the recipient · ↑↓ choose · Esc cancel", "was \"… ↑↓ · Esc cancel\": \(en.model(for: c).footer)")
        #expect(zh.model(for: c).footer == "⏎ / Tab 选收件人 · ↑↓ 选择 · Esc 取消", "was 「⏎ / Tab 选择收件人 · ↑↓ · Esc 取消」: \(zh.model(for: c).footer)")
    }

    @Test func r2_6_aMessageToConfirm() throws {
        let c = try recipients()
        _ = c.handleKeyDown(tab)
        try #require(c.messageRecipient == zhang, "the premise: the recipient picked")
        type("hi", c)
        _ = c.handleKeyDown(enterKey)
        try #require(c.phase == .choosing && c.activeCommand?.kind == .message, "the premise: the message to confirm")
        #expect(en.model(for: c).footer == "⏎ send · Esc back to edit", "was \"⏎ send · Esc back to editing\": \(en.model(for: c).footer)")
        #expect(zh.model(for: c).footer == "⏎ 发送 · Esc 返回修改", "Chinese does not change: \(zh.model(for: c).footer)")
        // Must not change: Esc goes back to the draft, the recipient kept.
        _ = c.handleKeyDown(escKey)
        #expect(c.phase == .drafting && c.messageRecipient == zhang, "\(c.phase)")
    }

    /// "@reply " with "Lunch?" pasted, ⏎, three replies in.
    func replies() throws -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.commands = Command.catalog([])
        c.inputLanguages = [.chinese, .english]
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type("reply", c)
        _ = c.handleKeyDown(tab)
        guard case let .readClipboard(read)? = c.handleKeyDown(controlV).effects.last else {
            Issue.record("the premise: ⌃V reads the clipboard")
            throw CancellationError()
        }
        _ = c.pasted(.text("Lunch?"), id: read)
        guard case let .startCommand(_, _, id)? = c.handleKeyDown(enterKey).effects.first else {
            Issue.record("the premise: ⏎ asks for the replies")
            throw CancellationError()
        }
        _ = c.receive(ConversionResult(versions: [CandidateLine("Sure"), CandidateLine("OK"), CandidateLine("No")]), isFinal: true, id: id)
        try #require(c.phase == .choosing && c.offersMoreReplies, "the premise: three replies in")
        return c
    }

    @Test func r2_6_refiningSaysPrevious() throws {
        let c = try replies()
        let more = c.handleKeyDown(commandR)
        try #require(more.effects.contains { if case .startRefine = $0 { true } else { false } } && c.isRefining,
                     "the premise: ⌘R asks for three more: \(more.effects)")
        #expect(en.model(for: c).footer == "Refining… · type the next step meanwhile · Esc previous",
                "was \"… · Esc previous results\": \(en.model(for: c).footer)")
        #expect(zh.model(for: c).footer == "修改中… · 可以接着打下一步要求 · Esc 上一版", "was 「… · Esc 回到上一版」: \(zh.model(for: c).footer)")
    }

    // MARK: - R2.7 / R4.4 Recent questions

    /// "@question " with three recent questions, and `typed` after it.
    func recentQuestions(typed: String = "") throws -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.setInputMode(.english)
        c.commands = Command.catalog([])
        var history = QuestionHistory()
        for (index, question) in ["what is rust", "what is swift", "how do I bake bread"].enumerated() {
            history.record(QuestionHistory.Entry(question: question, answer: "an answer", date: Date().addingTimeInterval(-Double(3 - index) * 3600)))
        }
        c.questionHistory = history
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        type(typed, c)
        try #require(!c.questionMatches.isEmpty && c.questionHighlight == nil, "the premise: the recent questions listed: \(c.draft)")
        return c
    }

    @Test func r2_7_digitsPickARecentQuestion() throws {
        let c = try recentQuestions()
        try #require(c.questionDigitsPick, "the premise: nothing typed, digits pick")
        #expect(en.model(for: c).footer == "Digits pick · ↑↓ choose · \(PlatformTerms.mac.paste) paste · Esc clear",
                "was \"Digits / ↑↓ pick one to see its answer · …\": \(en.model(for: c).footer)")
        #expect(zh.model(for: c).footer == "数字选择 · ↑↓ 选择 · \(PlatformTerms.mac.paste) 粘贴 · Esc 清除", "was 「数字 / ↑↓ 选一个看答案 · …」: \(zh.model(for: c).footer)")
        // Must not change: the line above the footer says what picking does.
        #expect(en.model(for: c).status == .hint("Recently asked: pick one to see its answer again, or write a new question"),
                "\(en.model(for: c).status)")
    }

    @Test func r2_7_digitsTypeWithAQuestionTyped() throws {
        let c = try recentQuestions(typed: "what")
        try #require(!c.questionDigitsPick, "the premise: a question typed, digits are text")
        #expect(en.model(for: c).footer == "⏎ ask · ↑↓ choose · Esc clear", "was \"⏎ ask it · ↑↓ pick one to see its answer · Esc clear\": \(en.model(for: c).footer)")
        #expect(zh.model(for: c).footer == "⏎ 提问 · ↑↓ 选择 · Esc 清除", "was 「⏎ 问这个新问题 · ↑↓ 选一个看答案 · Esc 清除」: \(zh.model(for: c).footer)")
    }

    /// Must not change: a recent question highlighted, and what picking does (a digit shows its saved answer).
    @Test func r2_7_aHighlightedQuestionAndPickingStay() throws {
        let c = try recentQuestions()
        _ = c.handleKeyDown(downKey)
        try #require(c.questionHighlight != nil, "the premise: one highlighted")
        #expect(en.model(for: c).footer == "⏎ show the saved answer · ↑↓ choose · Esc clear", "\(en.model(for: c).footer)")
        let d = try recentQuestions()
        _ = d.handleKeyDown(k("1"))
        #expect(d.showsSavedAnswer, "1 shows the first one's saved answer")
    }

    // MARK: - The rule, swept over Core

    /// Core's sources (Core/Sources), from this file's place.
    static let coreSources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Sources")

    /// Every string literal in Core's sources that reads as a footer: it names Esc and has the footer's " · ".
    static func footerLiterals() throws -> [(file: String, line: Int, text: String)] {
        let literal = try NSRegularExpression(pattern: #""((?:[^"\\]|\\.)*)""#)
        var found: [(String, Int, String)] = []
        let files = FileManager.default.enumerator(at: coreSources, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        for file in files {
            let lines = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n")
            for (number, line) in lines.enumerated() where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                let range = NSRange(line.startIndex..., in: line)
                for match in literal.matches(in: line, range: range) {
                    guard let text = Range(match.range(at: 1), in: line).map({ String(line[$0]) }) else { continue }
                    if text.contains("Esc"), text.contains(" · ") { found.append((file.lastPathComponent, number + 1, text)) }
                }
            }
        }
        return found
    }

    /// The spec's check for the whole of Core: no footer in English holds `inserts`, `hides`, `to pick`, `Tab picks`,
    /// `selects more`, `types the filter`, `types it as typed`, `back to editing` or `previous results` (nor the recent
    /// questions' old words, nor ↑↓ with no word); no footer in Chinese holds 「插入」 or 「隐藏」 (nor 「回到上一版」,
    /// 「问这个新问题」, 「选一个看答案」); and the grammar: no verb with "-s" (`Space picks` is not in this round).
    @Test func noFooterInCoreHoldsAnOldWord() throws {
        let footers = try Self.footerLiterals()
        try #require(footers.count > 30, "the premise: Core's footers found: \(footers.count) in \(Self.coreSources.path)")
        let old = ["inserts", "hides", "to pick", "Tab picks", "selects more", "types the filter", "types it as typed",
                   "back to editing", "previous results", "pick one to see its answer", "ask it", "Space choose", "空格 选择",
                   "插入", "隐藏", "回到上一版", "问这个新问题", "选一个看答案"]
        let verbWithS = try NSRegularExpression(pattern: #"\b(inserts|hides|deletes|picks|selects|types|asks|chooses|closes)\b"#)
        let bareArrows = try NSRegularExpression(pattern: #"↑↓( ·|$)"#)
        var offending: [String] = []
        for (file, line, text) in footers {
            let rest = text.replacingOccurrences(of: "Space picks", with: "")
            let range = NSRange(rest.startIndex..., in: rest)
            if old.contains(where: rest.contains) || verbWithS.firstMatch(in: rest, range: range) != nil
                || bareArrows.firstMatch(in: rest, range: range) != nil {
                offending.append("\(file):\(line) \(text)")
            }
        }
        #expect(offending.isEmpty, "footers with an old word:\n\(offending.joined(separator: "\n"))")
    }
}
