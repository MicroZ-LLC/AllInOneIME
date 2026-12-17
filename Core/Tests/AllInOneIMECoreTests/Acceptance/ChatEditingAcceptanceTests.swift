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
        ask(name, in: composer)
        return composer
    }

    /// `@name made up source` asked in `composer`, and answered.
    private func ask(_ name: String = "question", in composer: Composer) {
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
        // The next conversation in the same field: nothing of the closed one's line comes back with ⌘Z or ⌘⇧Z. (Was: a
        // new composer, whose history is empty whatever closing does.)
        ask(in: closed)
        #expect(closed.refineText.isEmpty)
        #expect(closed.handleKeyDown(shortcut("z")).handled && closed.refineText.isEmpty, "\(closed.refineText)")
        #expect(closed.handleKeyDown(shortcut("z", [.command, .shift])).handled && closed.refineText.isEmpty, "\(closed.refineText)")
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
        for key in [upKey, downKey, k("1"), enterKey, commandReturn] {
            let composer = chat()
            _ = selectedRow(composer)
            #expect(composer.handleKeyDown(key).handled, "\(key)")
            #expect(composer.chatSelection == nil, "\(key)")
        }
        // ⌘R removes the selection and then acts as it does today: compare with no selection.
        let plain = chat()
        let plainResponse = plain.handleKeyDown(shortcut("r"))
        let selected = chat()
        _ = selectedRow(selected)
        let selectedResponse = selected.handleKeyDown(shortcut("r"))
        #expect(selected.chatSelection == nil)
        #expect(selectedResponse.handled == plainResponse.handled)
        #expect(String(describing: selectedResponse.effects) == String(describing: plainResponse.effects))
        #expect(selected.isQuestionChat == plain.isQuestionChat && selected.phase == plain.phase)
    }

    // MARK: R12 and R13 (added 2026-12-12)

    private func deleteKey(_ modifiers: KeyModifiers) -> KeyEvent {
        KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}", modifiers: modifiers)
    }

    private func paste(_ text: String, in composer: Composer) {
        let response = composer.handleKeyDown(shortcut("v"))
        if let id = clipboardID(response) { _ = composer.pasted(text, id: id) }
        else { Issue.record("⌘V did not request the clipboard") }
    }

    private func caretIsValid(_ composer: Composer) -> Bool {
        let count = composer.refineText.count
        guard (0...count).contains(composer.refineCaret) else { return false }
        guard let selection = composer.refineSelection else { return true }
        return selection.lowerBound >= 0 && selection.upperBound <= count && !selection.isEmpty
    }

    private func moveCaretLeft(_ times: Int, in composer: Composer) {
        for _ in 0..<times { _ = composer.handleKeyDown(arrow(VirtualKey.left)) }
    }

    @Test func r12_optionBackspaceDeletesWordBeforeCaret() {
        for name in ["question", "improve", "translate"] {
            let composer = chat(name)
            type("one two three", in: composer)
            moveCaretLeft(6, in: composer)
            #expect(composer.refineCaret == 7, "\(name)")
            let response = composer.handleKeyDown(deleteKey(.option))
            #expect(response.handled && composer.isQuestionChat, "\(name)")
            #expect(composer.refineText == "one  three" && composer.refineCaret == 4, "\(name)")
            #expect(panel(composer).input?.caret == 4)
            _ = composer.handleKeyDown(deleteKey(.option))
            #expect(composer.refineText == " three" && composer.refineCaret == 0, "\(name)")
        }
        let end = chat()
        type("hello world", in: end)
        _ = end.handleKeyDown(deleteKey(.option))
        #expect(end.refineText == "hello " && end.refineCaret == 6)
    }

    @Test func r12_commandBackspaceDeletesToLineStart() {
        for name in ["question", "improve", "translate"] {
            let composer = chat(name)
            type("one two three", in: composer)
            moveCaretLeft(6, in: composer)
            let response = composer.handleKeyDown(deleteKey(.command))
            #expect(response.handled && composer.isQuestionChat, "\(name)")
            #expect(composer.refineText == " three" && composer.refineCaret == 0, "\(name)")
        }
        let end = chat()
        type("everything", in: end)
        #expect(end.handleKeyDown(deleteKey(.command)).handled)
        #expect(end.refineText.isEmpty && end.refineCaret == 0 && end.isQuestionChat)
    }

    @Test func r12_withSelectionBothDeleteOnlyTheSelection() {
        for modifier in [KeyModifiers.option, .command] {
            let composer = chat()
            type("one two three", in: composer)
            _ = composer.handleKeyDown(arrow(VirtualKey.left, [.option, .shift]))
            #expect(composer.refineSelection == 8..<13)
            #expect(composer.handleKeyDown(deleteKey(modifier)).handled && composer.isQuestionChat)
            #expect(composer.refineText == "one two " && composer.refineCaret == 8 && composer.refineSelection == nil)
        }
    }

    @Test func r12_eachDeletionIsItsOwnUndoStep() {
        let composer = chat()
        type("abc def ghi", in: composer)
        _ = composer.handleKeyDown(deleteKey(.option))
        _ = composer.handleKeyDown(deleteKey(.option))
        #expect(composer.refineText == "abc ")
        _ = composer.handleKeyDown(shortcut("z"))
        #expect(composer.refineText == "abc def " && composer.refineCaret == 8)
        _ = composer.handleKeyDown(shortcut("z"))
        #expect(composer.refineText == "abc def ghi" && composer.refineCaret == 11)
        _ = composer.handleKeyDown(shortcut("z", [.command, .shift]))
        #expect(composer.refineText == "abc def ")
        _ = composer.handleKeyDown(deleteKey(.command))
        #expect(composer.refineText.isEmpty)
        _ = composer.handleKeyDown(shortcut("z"))
        #expect(composer.refineText == "abc def " && composer.refineCaret == 8)
        // A plain ⌫ run is not merged with a ⌥⌫ before it.
        _ = composer.handleKeyDown(deleteKey(.option))
        _ = composer.handleKeyDown(backspaceKey)
        _ = composer.handleKeyDown(backspaceKey)
        #expect(composer.refineText == "ab")
        _ = composer.handleKeyDown(shortcut("z"))
        #expect(composer.refineText == "abc ")
    }

    @Test func r12_emptyLineCommandBackspaceDoesNothingButStaysInPanel() {
        for name in ["question", "improve", "translate"] {
            let composer = chat(name)
            let response = composer.handleKeyDown(deleteKey(.command))
            #expect(response.handled && composer.isQuestionChat && composer.refineText.isEmpty, "\(name)")
            #expect(response.effects.isEmpty, "\(name)")
            // Nothing was deleted, so there is nothing to undo.
            #expect(composer.handleKeyDown(shortcut("z")).handled && composer.refineText.isEmpty, "\(name)")
        }
    }

    @Test func r13_pastedJoiningTextLeavesCaretValidAndKeysWork() {
        let cases: [(name: String, base: String, pasted: String)] = [
            ("combining accent", "e", "\u{301}"),
            ("keycap", "1", "\u{FE0F}\u{20E3}"),
            ("skin tone", "👍", "\u{1F3FD}"),
            ("regional indicator", "\u{1F1E8}", "\u{1F1E6}"),
        ]
        for item in cases {
            let label = item.name
            let composer = chat()
            type("x", in: composer)
            type(item.base, in: composer)
            let beforeCount = composer.refineText.count
            paste(item.pasted, in: composer)
            let joined = "x" + item.base + item.pasted
            #expect(composer.refineText == joined, "\(label)")
            #expect(composer.refineText.count == 2, "\(label)")
            #expect(composer.refineText.count <= beforeCount + 1, "\(label)")
            #expect(caretIsValid(composer) && composer.refineCaret == composer.refineText.count, "\(label)")
            #expect(panel(composer).input?.caret == composer.refineCaret, "\(label)")

            // ⇧← selects the joined character, ⌘C copies it.
            _ = composer.handleKeyDown(arrow(VirtualKey.left, .shift))
            #expect(caretIsValid(composer) && composer.refineSelection == 1..<2, "\(label)")
            let copy = composer.handleKeyDown(shortcut("c"))
            #expect(copy.handled && copied(copy.effects) == item.base + item.pasted, "\(label)")
            _ = composer.handleKeyDown(arrow(VirtualKey.right))
            #expect(caretIsValid(composer) && composer.refineCaret == 2, "\(label)")

            // Typing continues after the joined character.
            _ = composer.handleKeyDown(k("Z"))
            #expect(composer.refineText.hasSuffix("Z") && composer.refineText.count == 3, "\(label)")
            #expect(caretIsValid(composer) && composer.refineCaret == 3, "\(label)")
            _ = composer.handleKeyDown(backspaceKey)
            #expect(composer.refineText == joined && composer.refineCaret == 2, "\(label)")

            // ⌫ removes the joined character as one.
            _ = composer.handleKeyDown(backspaceKey)
            #expect(composer.refineText == "x" && caretIsValid(composer) && composer.refineCaret == 1, "\(label)")

            // The two ⌫ are one undo step (R9): ⌘Z brings both back, the next ⌘Z removes the typed Z.
            _ = composer.handleKeyDown(shortcut("z"))
            #expect(composer.refineText == joined + "Z" && caretIsValid(composer), "\(label)")
            _ = composer.handleKeyDown(shortcut("z"))
            #expect(composer.refineText == joined && caretIsValid(composer), "\(label)")
            _ = composer.handleKeyDown(shortcut("z", [.command, .shift]))
            #expect(composer.refineText == joined + "Z" && caretIsValid(composer), "\(label)")
            _ = composer.handleKeyDown(shortcut("z"))
            _ = composer.handleKeyDown(shortcut("z"))
            #expect(caretIsValid(composer) && composer.isQuestionChat, "\(label)")
        }
    }

    @Test func r13_undoOfJoiningPasteRestoresTextAndCaret() {
        let composer = chat()
        type("e", in: composer)
        paste("\u{301}", in: composer)
        #expect(composer.refineText.count == 1)
        _ = composer.handleKeyDown(shortcut("z"))
        #expect(composer.refineText == "e" && composer.refineCaret == 1 && caretIsValid(composer))
        _ = composer.handleKeyDown(shortcut("z", [.command, .shift]))
        #expect(composer.refineText == "e\u{301}" && composer.refineCaret == 1 && caretIsValid(composer))
    }

    @Test func r13_loneCombiningAccentPastedOnEmptyOrBeforeBase() {
        let composer = chat()
        paste("\u{301}", in: composer)
        #expect(caretIsValid(composer) && composer.refineCaret == composer.refineText.count)
        _ = composer.handleKeyDown(k("e"))
        #expect(caretIsValid(composer))
        _ = composer.handleKeyDown(arrow(VirtualKey.left, .shift))
        #expect(caretIsValid(composer))
        _ = composer.handleKeyDown(shortcut("c"))
        _ = composer.handleKeyDown(backspaceKey)
        #expect(caretIsValid(composer))
        _ = composer.handleKeyDown(shortcut("z"))
        #expect(caretIsValid(composer) && composer.isQuestionChat)
    }

    @Test func r13_pasteJoiningTheCharacterAfterTheCaret() {
        let composer = chat()
        // The line already has text, so the regional indicator is typed into it.
        type("x\u{1F1E6}", in: composer)
        _ = composer.handleKeyDown(arrow(VirtualKey.left))
        #expect(composer.refineCaret == 1)
        paste("\u{1F1E8}", in: composer)
        #expect(composer.refineText == "x\u{1F1E8}\u{1F1E6}" && composer.refineText.count == 2 && caretIsValid(composer))
        _ = composer.handleKeyDown(k("Z"))
        #expect(caretIsValid(composer) && composer.refineText.contains("Z"))
        _ = composer.handleKeyDown(arrow(VirtualKey.left, .shift))
        #expect(caretIsValid(composer))
        _ = composer.handleKeyDown(shortcut("c"))
        _ = composer.handleKeyDown(backspaceKey)
        #expect(caretIsValid(composer))
        _ = composer.handleKeyDown(shortcut("z"))
        #expect(caretIsValid(composer))
    }

    @Test func r13_typedScalarsJoinThePreviousCharacter() {
        let composer = chat()
        for scalar in "e\u{301}".unicodeScalars { _ = composer.handleKeyDown(k(String(scalar))) }
        #expect(caretIsValid(composer))
        #expect(composer.refineCaret == composer.refineText.count)
        _ = composer.handleKeyDown(arrow(VirtualKey.left, .shift))
        #expect(caretIsValid(composer))
        _ = composer.handleKeyDown(shortcut("c"))
        _ = composer.handleKeyDown(shortcut("z"))
        #expect(caretIsValid(composer) && composer.isQuestionChat)
    }
}
