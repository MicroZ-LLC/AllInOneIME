import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// What the panel model says only about how a shell draws it (`PanelModel.hints`, `note`, `candidatesHint`, `pending`;
/// a row's `action`, `tag`, `commentDescribes`, `lead`): the footer as a few keys, what ⏎ does on one @'s rows, a
/// result's style as a tag, the places of results on their way. The rest of the model (the footer's text, the comments)
/// stays as it was: these are beside it.
@Suite(MacTerms())
struct PanelLookTests {
    let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")
    let zh = PanelPresenter(config: .default, language: "zh-Hans")
    let en = PanelPresenter(config: .default, language: "en")

    func composer(key: ActionKey = .space) -> Composer {
        let c = Composer(engine: FakeEngine(), voiceEnabled: false, actionKey: key)
        c.commands = Command.builtins
        return c
    }

    func type(_ s: String, _ c: Composer) {
        for ch in s { _ = c.handleKeyDown(k(String(ch))) }
    }

    /// "@improve 你好" sent: request 1 in flight.
    func translating() -> Composer {
        let c = composer()
        _ = c.handleKeyDown(at)
        type("i", c)
        _ = c.handleKeyDown(tab)
        type("nihao", c)
        _ = c.handleKeyDown(spaceKey)
        _ = c.handleKeyDown(spaceKey)
        return c
    }

    func hints(_ pairs: [(String, String)]) -> [PanelModel.Hint] { pairs.map { PanelModel.Hint($0.0, $0.1) } }

    // MARK: - The footer as keys

    @Test func aFooterIsReadAsTheKeysItNames() {
        func read(_ footer: String) -> (note: String?, hints: [PanelModel.Hint]) { PanelModel(footer: footer).footerHints }
        // A key, its words; a part without one as words.
        #expect(read("空格 选词 · 开头打 @ 用命令").hints == hints([("空格", "选词"), ("", "开头打 @ 用命令")]))
        // Of several keys for one thing, the action key's (else the first), Esc where it is one of them (fixafter078 F4:
        // Esc shown wherever it does something); ↑↓ left out. Esc said where fewer than three other keys fill the footer
        // (owner, 0.7.8).
        #expect(read("Tab 或 ⏎ 插入 · ↑↓ 选择 · → 或 Esc 隐藏").hints == hints([("⏎", "插入"), ("Esc", "隐藏")]))
        #expect(read("⏎ / Tab / 空格 选择 · Esc 取消").hints == hints([("⏎", "选择"), ("Esc", "取消")]))
        #expect(read("⌃V paste · ⌫ delete · Esc clear").hints == hints([("⌃V", "paste"), ("⌫", "delete"), ("Esc", "clear")]))
        #expect(read("Ctrl+V paste · Backspace delete · Esc clear").hints == hints([("Ctrl+V", "paste"), ("Backspace", "delete"), ("Esc", "clear")]))
        // Esc alone is said; something going on is the note.
        let running = read("运行中… · Esc 停止")
        #expect(running.note == "运行中…" && running.hints == hints([("Esc", "停止")]))
        // Digits and ↑↓ never, and three at most; Esc left out where three others fill the footer.
        #expect(read("⏎ a · ⇧⏎ b · ⌘C c · Esc d").hints == hints([("⏎", "a"), ("⇧⏎", "b"), ("⌘C", "c")]))
        #expect(read("Tab accept · Esc dismiss").hints == hints([("Tab", "accept"), ("Esc", "dismiss")]))
        #expect(read("⏎ a · ⇧↓ b · 1–5 c · 0 d · ⌘C e · ⌘V f · ⌫ g").hints == hints([("⏎", "a"), ("⌘C", "e"), ("⌘V", "f")]))
        // Only words: none (the footer is drawn as it is).
        let words = read("只存在这台 Mac 上；在设置 →「通用」→「剪贴板历史」里可以关掉")
        #expect(words.note == nil && words.hints.isEmpty)
        // The presenter's own, when it gave them.
        let chosen = PanelModel(footer: "⏎ a · ⌘C b", hints: hints([("⏎", "上屏")]), note: "x")
        #expect(chosen.footerHints.note == "x" && chosen.footerHints.hints == hints([("⏎", "上屏")]))
    }

    // MARK: - Results

    /// An AI command's results are its conversation (0.7.8): the footer's keys are @question's, the versions carry the
    /// labels the AI gave them (no style tags any more), and the original comes last, as `0`.
    @Test func anAICommandsResultsSayTheirTwoKeysAndTheOriginalLast() throws {
        let c = translating()
        _ = c.receive(ConversionResult(versions: [CandidateLine("```drafts\nlabel: 口语\nHi there.\n---\nHello.\n```")]),
                      isFinal: true, id: 1)
        try #require(c.phase == .choosing && c.isAIChat)
        let model = zh.model(for: c)
        #expect(model.footerHints.hints == hints([("⏎", "追问"), ("⇧⏎", "上屏"), ("Esc", "关闭")]))
        #expect(en.model(for: c).footerHints.hints == hints([("⏎", "ask"), ("⇧⏎", "insert"), ("Esc", "close")]))
        // On Windows, with its keys.
        c.modifierRoles = .windows
        #expect(PanelPresenter(config: .default, language: "en", terms: .windows).model(for: c).footerHints.hints
                == hints([("Enter", "ask"), ("Shift+Enter", "insert"), ("Esc", "close")]))
        c.modifierRoles = .mac
        // Its line of input asks for more of the same, not a question (owner, 0.7.8).
        #expect(model.chat?.placeholder == "接着说…" && en.model(for: c).chat?.placeholder == "Follow up…")
        // The footer's text says it all: 0 to 2 pick.
        #expect(model.footer.contains("0–2 选"))
        // The versions with their labels (none where the AI gave none), the original last; no tag, no action beside them.
        let picked = model.rows.filter(\.pickable)
        #expect(picked.map(\.text) == ["Hi there.", "Hello.", "你好"] && picked.map(\.comment) == ["口语", "", "原文"])
        #expect(picked.last?.label == "0" && model.rows.allSatisfy { $0.tag == nil && $0.action == nil })
        #expect(model.pending == 0 && model.note == nil)
    }

    /// While the AI writes, the conversation holds no places: the original is there from the start, the status says it
    /// is being answered (the footer's note doesn't say it again: owner, 0.7.8) and Esc closes; a version streaming in
    /// takes its row before the original's.
    @Test func whileTheAIWritesTheOriginalIsThereAndTheFooterSaysSo() throws {
        let c = translating()
        guard case .translating = c.phase else {
            Issue.record("not translating: \(c.phase)")
            return
        }
        let model = zh.model(for: c)
        #expect(model.pending == 0 && model.note == nil)
        #expect(model.rows.last?.text == "你好" && model.rows.last?.comment == "原文" && model.rows.last?.pickable == true)
        #expect(model.footerHints.note == nil && model.footerHints.hints.last == PanelModel.Hint("Esc", "关闭"))
        let english = en.model(for: c).footerHints
        #expect(english.note == nil && english.hints.last == PanelModel.Hint("Esc", "close"))
        #expect(model.status == .loading("AI 润色中…"))
        // A version in: its row, not yet pickable, before the original's; the status goes.
        _ = c.receive(ConversionResult(versions: [CandidateLine("```drafts\nHi", isComplete: false)]), isFinal: false, id: 1)
        let writing = zh.model(for: c)
        #expect(writing.rows.suffix(2).map(\.text) == ["Hi", "你好"] && writing.rows.suffix(2).map(\.pickable) == [false, true])
        #expect(writing.pending == 0 && writing.status == .none)
    }

    // MARK: - One @

    @Test func oneAtsRowsSayWhatReturnDoesAndTheFooterHowToGiveTheKeysBack() throws {
        let c = composer(key: .enter)
        _ = c.handleKeyDown(at)
        type("nihao", c)
        try #require(c.engineState.isComposing)
        let composing = zh.model(for: c)
        // Composing, → is the engine's: Esc gives the keys back; Space picks a word, said at the candidates' end.
        #expect(composing.hints == hints([("Esc", "交还给 App"), ("⌥+数字", "直接选")]))
        #expect(composing.candidatesHint == PanelModel.Hint("空格", "选词"))
        #expect(en.model(for: c).candidatesHint == PanelModel.Hint("Space", "picks a word"))
        #expect(composing.rows.allSatisfy { $0.action != nil }, "\(composing.rows.map(\.text))")
        _ = c.handleKeyDown(spaceKey)
        try #require(!c.engineState.isComposing)
        let picked = en.model(for: c)
        // Esc too, with what it does here: the text goes in as typed (fixafter078 F4).
        #expect(picked.hints == hints([("→", "back to the app"), ("⌥+number", "pick"), ("Esc", "as typed")]) && picked.candidatesHint == nil)
        #expect(picked.rows.contains { $0.action == "do it" }, "\(picked.rows.map(\.text))")
    }

    @Test func aBuiltInCommandsSummaryIsMarkedAsOnlyDescribingIt() throws {
        let c = composer()
        _ = c.handleKeyDown(at)
        let model = en.model(for: c)
        let improve = try #require(model.rows.first { $0.text == "improve" })
        #expect(improve.commentDescribes && improve.comment == "Polish: a few ways to say it in the same language")
        #expect(improve.action == "choose")
        // Esc too, with what it does here: the magic key alone is given up (fixafter078 F4).
        #expect(model.hints == hints([("→", "back to the app"), ("⌥+number", "pick"), ("Esc", "cancel")]))
    }

    @Test func aSumsResultHasItsSumBeforeIt() throws {
        let c = composer(key: .enter)
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type("3*7", c)
        try #require(c.oneAtRows.first == .value("21"))
        let row = try #require(en.model(for: c).rows.first)
        #expect(row.text == "= 21" && row.comment == "insert")
        #expect(row.lead == "3*7" && row.action == "insert")
    }
}
