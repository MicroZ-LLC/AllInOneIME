import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Independent acceptance tests for "AI conversation panel: copy and paste like a normal text box (0.7.8)".
// The provider is represented by Composer.receive; clipboard reads are answered with Composer.pasted.
// The selection and caret API below is the agreed test seam and is expected to be absent before implementation.
struct ChatEditingAcceptanceTests {
    private let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    private let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")
    private let shiftReturn = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .shift)
    private let commandReturn = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .command)

    private func shortcut(_ letter: String, _ modifiers: KeyModifiers = .command) -> KeyEvent {
        let codes: [String: UInt16] = ["a": 0x00, "c": 0x08, "x": 0x07, "v": 0x09, "z": 0x06, "r": 0x0F]
        return KeyEvent(keyCode: codes[letter] ?? 0, characters: letter,
                        charactersIgnoringModifiers: letter, modifiers: modifiers)
    }

    private func arrow(_ code: UInt16, _ modifiers: KeyModifiers = []) -> KeyEvent {
        KeyEvent(keyCode: code, characters: code == VirtualKey.left ? "\u{F702}" : "\u{F703}", modifiers: modifiers)
    }

    private func type(_ text: String, in composer: Composer) {
        for character in text { _ = composer.handleKeyDown(character == " " ? spaceKey : k(String(character))) }
    }

    private func panel(_ composer: Composer) -> PanelModel {
        PanelPresenter(config: .default, language: "en", terms: .mac).model(for: composer)
    }

    private func chat(_ name: String = "question", engine: FakeEngine = FakeEngine()) -> Composer {
        let composer = Composer(engine: engine, actionKey: .enter)
        composer.setInputMode(.english)
        _ = composer.handleKeyDown(at)
        type(name, in: composer)
        _ = composer.handleKeyDown(tab)
        type("made up source", in: composer)
        let started = composer.handleKeyDown(enterKey).effects
        let id = started.compactMap { effect -> Int? in
            if case let .startCommand(_, _, id) = effect { return id }
            if case let .startConversion(_, id) = effect { return id }
            return nil
        }.first
        #expect(id != nil)
        let answer = name == "question" ? "First line\nSecond line" : "```drafts\nFirst version\n---\nSecond version\n```"
        _ = composer.receive(ConversionResult(versions: [CandidateLine(answer, isComplete: true)]),
                             isFinal: true, id: id ?? 1)
        #expect(composer.isQuestionChat && composer.phase == .choosing)
        return composer
    }

    private func selectedRow(_ composer: Composer, text: String = "First line\nSecond line") -> Int {
        let rows = panel(composer).rows
        let row = rows.firstIndex { $0.text.contains("First line") || $0.text.contains("First version") }
        #expect(row != nil)
        if let row { _ = composer.selectChatText(row: row, range: 0..<text.count, text: text) }
        return row ?? 0
    }

    private func clipboardID(_ response: Composer.Response) -> Int? {
        response.effects.compactMap { effect -> Int? in
            if case let .readClipboard(id) = effect { return id }
            return nil
        }.first
    }

    private func copied(_ effects: [Composer.Effect]) -> String? {
        effects.compactMap { effect -> String? in
            if case let .copy(text) = effect { return text }
            return nil
        }.first
    }

    @Test func r1r2_caretInsertionDeletionAndMovement() {
        let composer = chat()
        type("hello world", in: composer)
        #expect(composer.refineCaret == 11 && panel(composer).input?.caret == 11)
        _ = composer.handleKeyDown(arrow(VirtualKey.left))
        _ = composer.handleKeyDown(arrow(VirtualKey.left, .option))
        #expect(composer.refineCaret == 6)
        _ = composer.handleKeyDown(k("X"))
        #expect(composer.refineText == "hello Xworld" && composer.refineCaret == 7)
        _ = composer.handleKeyDown(backspaceKey)
        #expect(composer.refineText == "hello world" && composer.refineCaret == 6)
        _ = composer.handleKeyDown(arrow(VirtualKey.left, .command))
        #expect(composer.refineCaret == 0)
        _ = composer.handleKeyDown(arrow(VirtualKey.right, .command))
        #expect(composer.refineCaret == 11)
        _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.home, characters: "\u{F729}"))
        #expect(composer.refineCaret == 0)
        _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.end, characters: "\u{F72B}"))
        #expect(composer.refineCaret == 11)
    }

    @Test func r1_pinyinPickGoesAtCaret() {
        let engine = FakeEngine()
        let composer = chat(engine: engine)
        type("AB", in: composer)
        _ = composer.handleKeyDown(arrow(VirtualKey.left))
        composer.setInputMode(.chinese)
        type("nihao", in: composer)
        #expect(engine.input == "nihao" && panel(composer).input?.text.contains("nihao") == true)
        _ = composer.handleKeyDown(spaceKey)
        #expect(composer.refineText == "A你好B" && composer.refineCaret == 3 && engine.input.isEmpty)
    }

    @Test func r3_graphemesSelectionAnchorAndCollapse() {
        let composer = chat()
        type("A👩🏽‍💻🇨🇦B", in: composer)
        #expect(composer.refineText.count == 4 && composer.refineCaret == 4)
        _ = composer.handleKeyDown(arrow(VirtualKey.left, .shift))
        #expect(composer.refineSelection == 3..<4 && panel(composer).input?.selection == 3..<4)
        _ = composer.handleKeyDown(arrow(VirtualKey.left, .shift))
        #expect(composer.refineSelection == 2..<4)
        _ = composer.handleKeyDown(arrow(VirtualKey.right, .shift))
        #expect(composer.refineSelection == 3..<4)
        _ = composer.handleKeyDown(arrow(VirtualKey.left))
        #expect(composer.refineSelection == nil && composer.refineCaret == 3)
        _ = composer.handleKeyDown(arrow(VirtualKey.left, .shift))
        #expect(composer.refineSelection == 2..<3)
        _ = composer.handleKeyDown(arrow(VirtualKey.right))
        #expect(composer.refineSelection == nil && composer.refineCaret == 3)
    }

    @Test func r3_wordAndDocumentSelections() {
        let composer = chat()
        type("one two three", in: composer)
        _ = composer.handleKeyDown(arrow(VirtualKey.left, [.option, .shift]))
        #expect(composer.refineSelection == 8..<13)
        _ = composer.handleKeyDown(arrow(VirtualKey.left, [.command, .shift]))
        #expect(composer.refineSelection == 0..<13)
        _ = composer.handleKeyDown(arrow(VirtualKey.right, [.command, .shift]))
        #expect(composer.refineSelection == nil && composer.refineCaret == 13)
        _ = composer.handleKeyDown(arrow(VirtualKey.left, .option))
        #expect(composer.refineCaret == 8)
        _ = composer.handleKeyDown(arrow(VirtualKey.right, .option))
        #expect(composer.refineCaret == 13)
    }

    @Test func r4_commandAStaysInConversationButOldDraftBehaviorRemains() {
        for name in ["question", "improve", "translate"] {
            let composer = chat(name)
            type("draft", in: composer)
            let select = composer.handleKeyDown(shortcut("a"))
            #expect(select.handled && composer.isQuestionChat && composer.refineText == "draft", "\(name)")
            #expect(composer.refineSelection == 0..<5 && panel(composer).input?.selection == 0..<5)
            _ = composer.handleKeyDown(shortcut("x"))
            let empty = composer.handleKeyDown(shortcut("a"))
            #expect(empty.handled && composer.isQuestionChat && composer.refineSelection == nil, "\(name)")
        }
        let outside = Composer(engine: FakeEngine(), actionKey: .enter)
        outside.setInputMode(.english)
        _ = outside.handleKeyDown(at)
        type("improve", in: outside)
        _ = outside.handleKeyDown(tab)
        type("draft", in: outside)
        #expect(!outside.handleKeyDown(shortcut("a")).handled && outside.phase == .idle && outside.draft.isEmpty)
    }

    @Test func r5r6_copyAndCutLineSelection() {
        let composer = chat()
        type("made up", in: composer)
        _ = composer.handleKeyDown(arrow(VirtualKey.left, [.option, .shift]))
        let range = composer.refineSelection
        let copy = composer.handleKeyDown(shortcut("c"))
        #expect(copy.handled && copied(copy.effects) == "up")
        #expect(copy.effects.contains(.notice("已复制")) && composer.refineSelection == range)
        let cut = composer.handleKeyDown(shortcut("x"))
        #expect(cut.handled && copied(cut.effects) == "up" && composer.refineText == "made ")
        #expect(composer.refineSelection == nil)
        #expect(composer.handleKeyDown(shortcut("x")).handled && composer.refineText == "made ")
    }

    @Test func r7r8_pasteAndTypingReplaceSelectionAtCaret() {
        let composer = chat()
        type("abc", in: composer)
        _ = composer.handleKeyDown(arrow(VirtualKey.left, .shift))
        let paste = composer.handleKeyDown(shortcut("v"))
        #expect(paste.handled)
        if let id = clipboardID(paste) { _ = composer.pasted("XY", id: id) }
        else { Issue.record("⌘V did not request the clipboard") }
        #expect(composer.refineText == "abXY" && composer.refineCaret == 4 && composer.refineSelection == nil)
        _ = composer.handleKeyDown(arrow(VirtualKey.left, .shift))
        _ = composer.handleKeyDown(k("Z"))
        #expect(composer.refineText == "abXZ")
        _ = composer.handleKeyDown(arrow(VirtualKey.left, .shift))
        _ = composer.handleKeyDown(backspaceKey)
        #expect(composer.refineText == "abX" && composer.refineSelection == nil)
        let controlPaste = composer.handleKeyDown(shortcut("v", .control))
        #expect(controlPaste.handled)
        if let id = clipboardID(controlPaste) { _ = composer.pasted("!", id: id) }
        else { Issue.record("⌃V did not request the clipboard") }
        #expect(composer.refineText == "abX!")
    }

    @Test func r9_typingAndBackspaceRunsAreSingleUndoSteps() {
        let composer = chat()
        type("abc", in: composer)
        _ = composer.handleKeyDown(shortcut("z"))
        #expect(composer.refineText.isEmpty && composer.refineCaret == 0)
        _ = composer.handleKeyDown(shortcut("z", [.command, .shift]))
        #expect(composer.refineText == "abc" && composer.refineCaret == 3)
        _ = composer.handleKeyDown(backspaceKey)
        _ = composer.handleKeyDown(backspaceKey)
        #expect(composer.refineText == "a")
        _ = composer.handleKeyDown(shortcut("z"))
        #expect(composer.refineText == "abc" && composer.refineCaret == 3)
        _ = composer.handleKeyDown(shortcut("z", [.command, .shift]))
        #expect(composer.refineText == "a" && composer.refineCaret == 1)
        _ = composer.handleKeyDown(shortcut("z"))
        type("q", in: composer)
        #expect(composer.refineText == "abcq")
        #expect(composer.handleKeyDown(shortcut("z", [.command, .shift])).handled && composer.refineText == "abcq")
    }

    @Test func r9_selectionEditAndPasteRestoreCaretAndSelection() {
        let composer = chat()
        type("abcd", in: composer)
        _ = composer.handleKeyDown(arrow(VirtualKey.left, .shift))
        let before = (composer.refineText, composer.refineCaret, composer.refineSelection)
        _ = composer.handleKeyDown(shortcut("x"))
        _ = composer.handleKeyDown(shortcut("z"))
        #expect(composer.refineText == before.0 && composer.refineCaret == before.1 && composer.refineSelection == before.2)
        _ = composer.handleKeyDown(shortcut("z", [.command, .shift]))
        #expect(composer.refineText == "abc")
        let paste = composer.handleKeyDown(shortcut("v"))
        if let id = clipboardID(paste) { _ = composer.pasted("XY", id: id) }
        #expect(composer.refineText == "abcXY")
        _ = composer.handleKeyDown(shortcut("z"))
        #expect(composer.refineText == "abc")
        _ = composer.handleKeyDown(shortcut("z", [.command, .shift]))
        #expect(composer.refineText == "abcXY")
    }

    @Test func r9_historyEndsWhenSentOrClosed() {
        let sent = chat()
        type("next round", in: sent)
        #expect(sent.handleKeyDown(enterKey).handled)
        #expect(sent.handleKeyDown(shortcut("z")).handled && sent.refineText.isEmpty)
        let closed = chat()
        type("private draft", in: closed)
        _ = closed.handleKeyDown(escKey)
        #expect(!closed.isQuestionChat)
        let fresh = chat()
        #expect(fresh.handleKeyDown(shortcut("z")).handled && fresh.refineText.isEmpty)
        #expect(fresh.handleKeyDown(shortcut("z", [.command, .shift])).handled && fresh.refineText.isEmpty)
    }

    @Test func r10_pinyinCandidatesAndEditingShortcuts() {
        let engine = FakeEngine()
        let composer = chat(engine: engine)
        composer.setInputMode(.chinese)
        type("nihao", in: composer)
        #expect(engine.input == "nihao" && panel(composer).candidates?.isEmpty == false)
        #expect(panel(composer).input?.text.contains("nihao") == true)
        let oldCaret = composer.refineCaret
        _ = composer.handleKeyDown(arrow(VirtualKey.right))
        #expect(engine.input == "nihao" && composer.refineCaret == oldCaret)
        // R2: → moved along the candidates; R10 converts the highlighted one, as Space does.
        let highlightedWord = engine.candidates()[engine.highlighted]
        let select = composer.handleKeyDown(shortcut("a"))
        #expect(select.handled && engine.input.isEmpty && composer.refineText == highlightedWord)
        #expect(composer.refineSelection == 0..<highlightedWord.count)
        let copy = composer.handleKeyDown(shortcut("c"))
        #expect(copied(copy.effects) == highlightedWord)
        type("wo", in: composer)
        let undo = composer.handleKeyDown(shortcut("z"))
        #expect(undo.handled && engine.input.isEmpty && composer.refineText == highlightedWord)
    }

    @Test func r10_eachSelectionShortcutConvertsPinyinBeforeActing() {
        let keys = [shortcut("c"), shortcut("x"), shortcut("z", [.command, .shift]),
                    arrow(VirtualKey.left, .shift), arrow(VirtualKey.right, .shift)]
        for key in keys {
            let engine = FakeEngine()
            let composer = chat(engine: engine)
            composer.setInputMode(.chinese)
            type("nihao", in: composer)
            #expect(composer.handleKeyDown(key).handled, "\(key)")
            #expect(engine.input.isEmpty && composer.refineText == "你好", "\(key)")
        }
    }

    @Test func r11_escapeSelectionThenCloseAndReturnSendsWholeLine() {
        let composer = chat()
        type("whole line", in: composer)
        _ = composer.handleKeyDown(shortcut("a"))
        #expect(composer.handleKeyDown(escKey).handled && composer.isQuestionChat)
        #expect(composer.refineSelection == nil && composer.refineText == "whole line")
        let sent = composer.handleKeyDown(enterKey)
        let refine = sent.effects.compactMap { effect -> Refinement? in
            if case let .startRefine(value, _) = effect { return value }
            return nil
        }.first
        #expect(sent.handled && refine?.turns.last?.instruction == "whole line")
        let another = chat()
        type("line", in: another)
        _ = another.handleKeyDown(shortcut("a"))
        _ = another.handleKeyDown(escKey)
        _ = another.handleKeyDown(escKey)
        #expect(!another.isQuestionChat)
    }

    @Test func r11g1_panelKeysAreConsumedAcrossCommands() {
        let keys = [shortcut("a"), shortcut("c"), shortcut("x"), shortcut("z"),
                    shortcut("z", [.command, .shift]), arrow(VirtualKey.left), arrow(VirtualKey.right),
                    arrow(VirtualKey.left, .shift), arrow(VirtualKey.right, .shift),
                    upKey, downKey, tab, k("1"), enterKey, shiftReturn, commandReturn]
        for name in ["question", "improve", "translate"] {
            for key in keys {
                let composer = chat(name)
                #expect(composer.handleKeyDown(key).handled, "\(name), \(key)")
            }
        }
    }

    @Test func m2m3_mouseSelectionCopiesAndClearsWithoutPicking() {
        let composer = chat()
        let before = panel(composer).highlighted
        _ = selectedRow(composer, text: "First line")
        #expect(composer.chatSelection == "First line" && panel(composer).highlighted == before)
        let copy = composer.handleKeyDown(shortcut("c"))
        #expect(copy.handled && copied(copy.effects) == "First line")
        #expect(copy.effects.contains(.notice("已复制")) && composer.chatSelection != nil && composer.isQuestionChat)
        _ = composer.clearChatSelection()
        #expect(composer.chatSelection == nil && panel(composer).highlighted == before)
        let whole = composer.handleKeyDown(shortcut("c"))
        #expect(whole.handled && copied(whole.effects) == "First line\nSecond line")
    }

    @Test func m4m5_mouseSelectionInsertsAndEscapeOnlyClearsIt() {
        let composer = chat()
        _ = selectedRow(composer)
        #expect(composer.handleKeyDown(escKey).handled && composer.chatSelection == nil && composer.isQuestionChat)
        _ = selectedRow(composer)
        let insert = composer.handleKeyDown(shiftReturn)
        #expect(insert.handled && insert.effects.contains(.commit("First line\nSecond line")))
        let another = chat()
        _ = selectedRow(another)
        _ = another.handleKeyDown(escKey)
        _ = another.handleKeyDown(escKey)
        #expect(!another.isQuestionChat)
    }

    @Test func m6m7_mouseAndLineSelectionsYieldToTheNextAction() {
        let composer = chat()
        type("line", in: composer)
        _ = composer.handleKeyDown(shortcut("a"))
        _ = selectedRow(composer)
        #expect(composer.refineSelection == nil && composer.chatSelection != nil)
        #expect(composer.handleKeyDown(shortcut("x")).handled && composer.chatSelection != nil)
        _ = composer.handleKeyDown(k("Z"))
        #expect(composer.chatSelection == nil && composer.refineText == "lineZ")
        _ = selectedRow(composer)
        _ = composer.handleKeyDown(shortcut("a"))
        #expect(composer.chatSelection == nil && composer.refineSelection == 0..<5)
        _ = selectedRow(composer)
        _ = composer.handleKeyDown(backspaceKey)
        #expect(composer.chatSelection == nil && composer.refineText == "lineZ")
        _ = selectedRow(composer)
        _ = composer.handleKeyDown(arrow(VirtualKey.left, .shift))
        #expect(composer.chatSelection == nil && composer.refineSelection != nil)
        _ = selectedRow(composer)
        let paste = composer.handleKeyDown(shortcut("v"))
        if let id = clipboardID(paste) { _ = composer.pasted("!", id: id) }
        #expect(composer.chatSelection == nil && composer.refineText.contains("!"))
    }

    @Test func m6_navigationAndCommandKeysClearMouseSelection() {
        for key in [upKey, downKey, k("1"), enterKey, commandReturn, shortcut("r")] {
            let composer = chat()
            _ = selectedRow(composer)
            #expect(composer.handleKeyDown(key).handled, "\(key)")
            #expect(composer.chatSelection == nil, "\(key)")
        }
    }
}
