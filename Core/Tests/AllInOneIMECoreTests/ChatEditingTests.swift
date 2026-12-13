import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// The conversation's line as a text field and text selected in its messages with the mouse (0.7.8), beyond the
/// acceptance tests: pinyin over a selection, keys that never reach the app, the panel's line and footer, what a row on
/// one line copies, and the session's part (a drag's event, a selection an answer changed).
@Suite(.serialized)
struct ChatEditingTests {
    private let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    private let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")

    private func shortcut(_ letter: String, _ modifiers: KeyModifiers = .command) -> KeyEvent {
        let codes: [String: UInt16] = ["a": 0x00, "c": 0x08, "x": 0x07, "v": 0x09, "z": 0x06, "r": 0x0F, "s": 0x01]
        return KeyEvent(keyCode: codes[letter] ?? 0, characters: letter, charactersIgnoringModifiers: letter, modifiers: modifiers)
    }

    private func arrow(_ code: UInt16, _ modifiers: KeyModifiers = []) -> KeyEvent {
        KeyEvent(keyCode: code, characters: code == VirtualKey.left ? "\u{F702}" : "\u{F703}", modifiers: modifiers)
    }

    private func type(_ text: String, in composer: Composer) {
        for character in text { _ = composer.handleKeyDown(character == " " ? spaceKey : k(String(character))) }
    }

    private func panel(_ composer: Composer, language: String = "zh-Hans") -> PanelModel {
        PanelPresenter(config: .default, language: language, terms: .mac).model(for: composer)
    }

    /// An `@question` answered "First line\nSecond line", the line empty.
    private func chat(engine: FakeEngine = FakeEngine()) -> Composer {
        let composer = Composer(engine: engine, actionKey: .enter)
        composer.setInputMode(.english)
        _ = composer.handleKeyDown(at)
        type("question", in: composer)
        _ = composer.handleKeyDown(tab)
        type("made up", in: composer)
        let id = composer.handleKeyDown(enterKey).effects.compactMap { effect -> Int? in
            if case let .startCommand(_, _, id) = effect { return id }
            return nil
        }.first ?? 0
        _ = composer.receive(ConversionResult(versions: [CandidateLine("First line\nSecond line", isComplete: true)]), isFinal: true, id: id)
        return composer
    }

    @Test func pinyinTypedOverASelectionReplacesItOnceConvertedAndUndoTakesOnlyThePinyin() {
        let engine = FakeEngine()
        let composer = chat(engine: engine)
        type("abc", in: composer)
        _ = composer.handleKeyDown(arrow(VirtualKey.left, .shift))
        composer.setInputMode(.chinese)
        type("nihao", in: composer)
        #expect(panel(composer).input?.text == "abnihao" && panel(composer).input?.selection == nil, "shown in the selection's place")
        #expect(composer.refineText == "abc" && composer.refineSelection == 2..<3)
        _ = composer.handleKeyDown(shortcut("z"))
        #expect(engine.input.isEmpty && composer.refineText == "abc" && composer.refineSelection == 2..<3, "⌘Z: only the pinyin")
        type("nihao", in: composer)
        _ = composer.handleKeyDown(shortcut("a"))
        #expect(composer.refineText == "ab你好" && composer.refineSelection == 0..<4, "⌘A converts first, then selects all")
        let copy = composer.handleKeyDown(shortcut("c"))
        #expect(copy.effects.contains(.copy("ab你好")) && copy.effects.contains(.notice("已复制")))
    }

    @Test func escOnPinyinTypedOverASelectionOnlyTakesTheSelectionAway() {
        let engine = FakeEngine()
        let composer = chat(engine: engine)
        type("abc", in: composer)
        _ = composer.handleKeyDown(arrow(VirtualKey.left, .shift))
        composer.setInputMode(.chinese)
        type("ni", in: composer)
        #expect(panel(composer).input?.text == "abni")
        #expect(composer.handleKeyDown(escKey).handled && composer.isQuestionChat && engine.input == "ni")
        #expect(composer.refineSelection == nil && panel(composer).input?.text == "abnic", "the pinyin at the caret, c back")
        _ = composer.handleKeyDown(escKey)
        #expect(!composer.isQuestionChat, "the next Esc closes, as Esc on pinyin always did in a conversation")
    }

    @Test func modifiedArrowsAndUndoNeverReachTheAppOnAnEmptyLine() {
        let composer = chat()
        for key in [arrow(VirtualKey.left, .command), arrow(VirtualKey.right, .command), arrow(VirtualKey.left, .option),
                    arrow(VirtualKey.right, [.option, .shift]), arrow(VirtualKey.left, [.command, .shift]),
                    shortcut("z"), shortcut("z", [.command, .shift]), shortcut("x"), shortcut("a")] {
            #expect(composer.handleKeyDown(key).handled && composer.isQuestionChat, "\(key)")
        }
        #expect(!composer.handleKeyDown(shortcut("s")).handled && composer.isQuestionChat, "⌘S is still the app's")
    }

    /// M6 (review of 0.7.8): ⌘R with text selected with the mouse takes the selection away and does what it does without
    /// one, with the same effects: on an answer just given it is the app's (QuestionHistoryTests). The session draws
    /// the selection gone (`sessionDrawsAMouseSelectionAKeyTookAway`).
    @Test func commandRWithAMouseSelectionDoesWhatItDoesWithout() {
        let composer = chat()
        let without = composer.handleKeyDown(shortcut("r"))
        #expect(!without.handled && without.effects.isEmpty)
        _ = composer.selectChatText(row: 1, range: 0..<5, text: "First")
        let with = composer.handleKeyDown(shortcut("r"))
        #expect(!with.handled && with.effects.isEmpty, "\(with)")
        #expect(composer.chatSelection == nil && composer.isQuestionChat)
        // ⌘⇧R the same.
        _ = composer.selectChatText(row: 1, range: 0..<5, text: "First")
        #expect(!composer.handleKeyDown(shortcut("r", [.command, .shift])).handled && composer.chatSelection == nil)
    }

    /// R12 with text selected with the mouse: ⌥⌫ and ⌘⌫ only take it away, as ⌫ does; the line stays.
    @Test func wordAndLineDeletionWithAMouseSelectionOnlyTakeItAway() {
        for modifiers in [KeyModifiers.option, .command] {
            let composer = chat()
            type("one two", in: composer)
            _ = composer.selectChatText(row: 1, range: 0..<5, text: "First")
            let response = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}", modifiers: modifiers))
            #expect(response.handled && composer.chatSelection == nil && composer.refineText == "one two" && composer.isQuestionChat)
        }
    }

    private func delete(_ modifiers: KeyModifiers) -> KeyEvent {
        KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}", modifiers: modifiers)
    }

    /// Every ⌫ chord with a modifier but ⌥⌫ and ⌘⌫ (the acceptance tests'), and what each leaves of "one two three".
    private let backspaceChords: [(modifiers: KeyModifiers, left: String)] = [
        (.shift, "one two thre"), ([.option, .shift], "one two "), ([.command, .shift], ""), ([.command, .option], ""),
        ([.command, .option, .shift], ""), (.control, "one two three"), ([.control, .shift], "one two three"),
        ([.control, .option], "one two three"), ([.control, .command], "one two three"),
        ([.control, .option, .command, .shift], "one two three"),
    ]

    /// R12 (2026-12-12): on a line with text no ⌫ chord leaves the conversation or reaches the app. ⇧ adds nothing (⇧⌫
    /// is ⌫, ⌥⇧⌫ ⌥⌫, ⌘⇧⌫ ⌘⌫), ⌘ with ⌥ is ⌘⌫, and ⌃ with any of them is taken and does nothing; each deletion its own
    /// undo step.
    @Test func everyBackspaceChordOnALineWithTextStaysInTheConversation() {
        for (modifiers, left) in backspaceChords {
            let composer = chat()
            type("one two three", in: composer)
            let response = composer.handleKeyDown(delete(modifiers))
            #expect(response.handled && composer.isQuestionChat && composer.refineText == left, "\(modifiers): \(response)")
            #expect(composer.refineCaret == left.count && composer.refineSelection == nil, "\(modifiers)")
            guard left != "one two three" else {
                #expect(response.effects.isEmpty, "\(modifiers): nothing changed, nothing drawn")
                continue
            }
            _ = composer.handleKeyDown(shortcut("z"))
            #expect(composer.refineText == "one two three" && composer.isQuestionChat, "\(modifiers): ⌘Z brings it back")
        }
    }

    /// The same chords with the line's own selection: those that delete take the selection, ⌃'s leave it as it is.
    @Test func backspaceChordsWithTheLinesSelection() {
        for (modifiers, left) in backspaceChords {
            let composer = chat()
            type("one two three", in: composer)
            _ = composer.handleKeyDown(arrow(VirtualKey.left, [.option, .shift]))
            let response = composer.handleKeyDown(delete(modifiers))
            #expect(response.handled && composer.isQuestionChat, "\(modifiers)")
            let taken = left == "one two three"
            #expect(composer.refineText == (taken ? left : "one two ") && composer.refineSelection == (taken ? 8..<13 : nil),
                    "\(modifiers)")
        }
    }

    /// G1 for ⌫'s chords, a mouse selection or not: with one every chord only takes it away (M6), so none may reach the
    /// app without one either, the line's text kept.
    @Test func noBackspaceChordReachesTheAppWithAMouseSelectionOrWithout() {
        for modifiers in backspaceChords.map(\.modifiers) + [.option, .command] {
            let selected = chat()
            type("one two three", in: selected)
            _ = selected.selectChatText(row: 1, range: 0..<5, text: "First")
            #expect(selected.handleKeyDown(delete(modifiers)).handled && selected.chatSelection == nil, "\(modifiers)")
            #expect(selected.refineText == "one two three" && selected.isQuestionChat, "\(modifiers)")
            let plain = chat()
            type("one two three", in: plain)
            #expect(plain.handleKeyDown(delete(modifiers)).handled && plain.isQuestionChat, "\(modifiers)")
        }
    }

    /// R12 on an empty line: ⌘⇧⌫ and ⌘⌥⌫ are ⌘⌫ there too (nothing, not the app's); ⌥⇧⌫ is ⌥⌫ (what it did).
    @Test func backspaceChordsOnAnEmptyLineAreTheirPlainChords() {
        let lineChords: [KeyModifiers] = [[.command, .shift], [.command, .option], [.command, .option, .shift]]
        for modifiers in lineChords {
            let composer = chat()
            let response = composer.handleKeyDown(delete(modifiers))
            #expect(response.handled && response.effects.isEmpty && composer.isQuestionChat, "\(modifiers)")
        }
        let plain = chat(), shifted = chat()
        let word = plain.handleKeyDown(delete(.option)), shiftedWord = shifted.handleKeyDown(delete([.option, .shift]))
        #expect(word.handled == shiftedWord.handled && String(describing: word.effects) == String(describing: shiftedWord.effects))
        #expect(plain.isQuestionChat == shifted.isQuestionChat && plain.phase == shifted.phase)
    }

    /// R12 while pinyin is composed on the line: ⌥⌫ and ⌘⌫ take only the pinyin away (as ⌘Z does there), never the
    /// line's text nor the conversation.
    @Test func wordAndLineDeletionWhilePinyinIsComposedTakeOnlyThePinyin() {
        for modifiers in [KeyModifiers.option, .command] {
            let engine = FakeEngine()
            let composer = chat(engine: engine)
            type("ab ", in: composer)
            composer.setInputMode(.chinese)
            type("nihao", in: composer)
            let response = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}", modifiers: modifiers))
            #expect(response.handled && engine.input.isEmpty && composer.refineText == "ab " && composer.isQuestionChat, "\(modifiers)")
        }
    }

    /// G1 for dictation (review of 0.7.8): it never runs inside a conversation, so the line's keys are never left to the
    /// app for it. Holding the voice key there goes back to the draft first (`startVoice`), and a conversation starts only
    /// once dictation is over (the action key during it waits for the final transcript).
    @Test func dictationNeverRunsInsideAConversation() {
        Features.$voiceInputInTests.withValue(true) {
            let composer = chat()
            composer.voiceEnabled = true
            type("ab", in: composer)
            _ = composer.handleFlagsChanged(key: .function, modifiers: .function, timestamp: 100)
            let started = composer.voiceHoldElapsed(now: 101)
            #expect(started.contains { if case .startVoice = $0 { true } else { false } }, "\(started)")
            #expect(composer.voice.isListening && !composer.isQuestionChat, "dictating: no conversation (\(composer.phase))")
        }
    }

    @Test func homeAndEndAndAClickPlaceTheCaret() {
        let composer = chat()
        type("hello", in: composer)
        _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.home, characters: "\u{F729}", modifiers: .shift))
        #expect(composer.refineSelection == 0..<5)
        _ = composer.placeCaret(atIndex: 2)
        #expect(composer.refineCaret == 2 && composer.refineSelection == nil)
        type("X", in: composer)
        #expect(composer.refineText == "heXllo")
    }

    @Test func aPasteTooLongForTheLineCountsWhatTheSelectionFrees() {
        let composer = chat()
        type("abc", in: composer)
        _ = composer.handleKeyDown(shortcut("a"))
        let fill = String(repeating: "x", count: Composer.maxPasteLength)
        let paste = composer.handleKeyDown(shortcut("v"))
        let id = paste.effects.compactMap { effect -> Int? in
            if case let .readClipboard(id) = effect { return id }
            return nil
        }.first
        let effects = id.map { composer.pasted(fill, id: $0) } ?? []
        #expect(composer.refineText == fill && !effects.contains(.notice(composer.messages.pasteTooLong)))
        let again = composer.handleKeyDown(shortcut("v")).effects.compactMap { effect -> Int? in
            if case let .readClipboard(id) = effect { return id }
            return nil
        }.first
        let refused = again.map { composer.pasted("y", id: $0) } ?? []
        #expect(refused.contains(.notice(composer.messages.pasteTooLong)) && composer.refineText == fill)
    }

    @Test func thePanelDrawsTheLinesCaretSelectionAndWhatTheKeysDoWithIt() {
        let composer = chat()
        type("made up", in: composer)
        _ = composer.handleKeyDown(arrow(VirtualKey.left, [.option, .shift]))
        let model = panel(composer)
        #expect(model.input == PanelModel.Input(text: "made up", caret: 5, selection: 5..<7))
        #expect(model.footer.hasPrefix("⌘C 复制 · ⌘X 剪切 · ⌘Z 撤销"), "\(model.footer)")
        let row = model.rows.firstIndex { $0.said.hasPrefix("First") } ?? 0
        _ = composer.selectChatText(row: row, range: 0..<5, text: "First")
        let selected = panel(composer, language: "en")
        #expect(selected.chat?.selection == ChatTextSelection(row: row, range: 0..<5, text: "First") && selected.input?.selection == nil)
        #expect(selected.footer.hasPrefix("⌘C copy · ⇧⏎ insert the selection"), "\(selected.footer)")
        // Not what the row reads there (an answer that changed): not drawn.
        _ = composer.selectChatText(row: row, range: 0..<5, text: "Other")
        #expect(panel(composer).chat?.selection == nil && composer.chatSelection == "Other")
    }

    @Test func aRowOnOneLineCopiesItsLineBreaks() {
        let row = PanelModel.Row(label: "", text: "one ↵ two ↵ three", kind: .original, chatLine: .version, compact: true)
        #expect(row.copiedText(0..<9) == "one\ntwo")
        #expect(row.copiedText(2..<6) == "e\n")
        #expect(row.copiedText(0..<99) == nil)
        let full = PanelModel.Row(label: "", text: "one ↵ two", kind: .translation, chatLine: .version)
        #expect(full.copiedText(0..<9) == "one ↵ two", "a row in full draws what it says")
    }

    @Test func theSelectionGoesWithTheConversationAndOutsideOneNothingIsSelected() {
        let composer = chat()
        _ = composer.selectChatText(row: 1, range: 0..<5, text: "First")
        #expect(composer.chatSelection == "First")
        _ = composer.handleKeyDown(escKey)
        _ = composer.handleKeyDown(escKey)
        #expect(!composer.isQuestionChat && composer.chatSelection == nil)
        #expect(composer.selectChatText(row: 1, range: 0..<5, text: "First").isEmpty && composer.chatSelection == nil)
        type("abc", in: composer)
        _ = composer.handleKeyDown(shortcut("a"))
        #expect(composer.refineSelection == nil, "⌘A outside a conversation selects nothing of ours")
    }

    @Test func anAppShortcutLeavesTheMouseSelectionAndUndoClearsIt() {
        let composer = chat()
        type("ab", in: composer)
        _ = composer.selectChatText(row: 1, range: 0..<5, text: "First")
        #expect(!composer.handleKeyDown(shortcut("s")).handled && composer.chatSelection == "First")
        #expect(composer.handleKeyDown(shortcut("z")).handled && composer.chatSelection == nil && composer.refineText.isEmpty)
    }

    /// Esc closes a conversation with an edit on its line to undo and one to redo: at once, before another question is
    /// asked (asking one empties the line whatever closing did, so `ChatEditingAcceptanceTests`' r9 can't tell), the line
    /// is empty with nothing to undo or redo.
    @Test func closingAConversationLeavesNothingOnItsLineToUndoOrRedo() throws {
        let composer = chat()
        type("ab", in: composer)
        _ = composer.handleKeyDown(arrow(VirtualKey.left))
        type("c", in: composer)
        _ = composer.handleKeyDown(shortcut("z"))
        try #require(composer.refineText == "ab" && composer.refineEditor.canUndo && composer.refineEditor.canRedo)
        _ = composer.handleKeyDown(escKey)
        try #require(!composer.isQuestionChat, "Esc didn't close the conversation")
        #expect(composer.refineText.isEmpty, "the line: \(composer.refineText)")
        #expect(!composer.refineEditor.canUndo && !composer.refineEditor.canRedo, "the closed line's history is kept")
    }

    // MARK: - The session

    /// R12, G1: ⌥⌫ and ⌘⌫ in a conversation are the session's (what the Mac's key tap asks for every key while the panel
    /// shows, `keyAtTap`: taken, they never reach the app), with text on the line and ⌘⌫ on an empty one.
    @Test func wordAndLineDeletionAreTakenByTheSession() async {
        await withInterfaceLanguage("en") {
            let settings = Settings()
            settings.config.uiLanguage = "en"
            settings.config.provider = .apple
            let stub = StubAppleModel(answer: ["Canberra is the capital."])
            let converter = Converter(loadConfig: { settings.config }, loadCredentials: { _ in throw AWSConfigError.profileNotFound("none") },
                                      loadKey: { _, _ in nil }, loadJargon: { _ in [] }, appleModel: stub)
            var services = SessionServices(loadSettings: { settings.config })
            services.levelOne = { .engine(FakeEngine()) }
            services.converter = converter
            let host = FakeHost(services: services, composer: Composer())
            host.focus()
            host.composer.setInputMode(.english)
            host.press(FakeHost.at)
            host.type("que")
            host.press(FakeHost.tab)
            host.type("capital of australia")
            host.press(FakeHost.enter)
            #expect(host.settle { host.composer.phase == .choosing }, "\(host.composer.phase)")
            host.type("one two")
            let delete = { (modifiers: KeyModifiers) in KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}", modifiers: modifiers) }
            #expect(host.press(delete(.option)) && host.composer.refineText == "one " && host.composer.isQuestionChat)
            #expect(host.press(delete(.command)) && host.composer.refineText.isEmpty && host.composer.isQuestionChat)
            #expect(host.press(delete(.command)) && host.composer.isQuestionChat, "⌘⌫ on the empty line: nothing, not the app's")
            #expect(host.panel?.input?.text.isEmpty != false && host.document.isEmpty)
        }
    }

    /// M6 in the session: ⌘R on an answer just given is the app's, with a mouse selection too, and the panel is drawn
    /// with the selection gone (`InputSession.handleKeyDownDrawingChatSelection`); a ⌃⌫ on the line is taken, the
    /// selection gone too, and without one it is taken as well (R12).
    @Test func sessionDrawsAMouseSelectionAKeyTookAway() async {
        await withInterfaceLanguage("en") {
            let settings = Settings()
            settings.config.uiLanguage = "en"
            settings.config.provider = .apple
            let stub = StubAppleModel(answer: ["Canberra is the capital."])
            let converter = Converter(loadConfig: { settings.config }, loadCredentials: { _ in throw AWSConfigError.profileNotFound("none") },
                                      loadKey: { _, _ in nil }, loadJargon: { _ in [] }, appleModel: stub)
            var services = SessionServices(loadSettings: { settings.config })
            services.levelOne = { .engine(FakeEngine()) }
            services.converter = converter
            let host = FakeHost(services: services, composer: Composer())
            host.focus()
            host.composer.setInputMode(.english)
            host.press(FakeHost.at)
            host.type("que")
            host.press(FakeHost.tab)
            host.type("capital of australia")
            host.press(FakeHost.enter)
            #expect(host.settle { host.composer.phase == .choosing }, "\(host.composer.phase)")
            let row = host.panel?.rows.firstIndex { $0.said.hasPrefix("Canberra") } ?? 1
            host.send(.selectText(ChatTextSelection(row: row, range: 0..<8, text: "Canberra")))
            #expect(host.panel?.chat?.selection?.range == 0..<8)
            #expect(!host.press(shortcut("r")), "⌘R on an answer just given is the app's, as without a selection")
            #expect(host.composer.chatSelection == nil && host.panel?.chat != nil && host.panel?.chat?.selection == nil)
            host.type("one")
            host.send(.selectText(ChatTextSelection(row: row, range: 0..<8, text: "Canberra")))
            #expect(host.press(delete(.control)) && host.composer.isQuestionChat && host.composer.refineText == "one")
            #expect(host.panel?.chat?.selection == nil && host.document.isEmpty)
            #expect(host.press(delete(.control)) && host.composer.isQuestionChat && host.composer.refineText == "one",
                    "⌃⌫ without a selection: taken too")
            #expect(host.press(delete([.option, .shift])) && host.composer.isQuestionChat && host.composer.refineText.isEmpty)
            #expect(host.document.isEmpty)
        }
    }

    /// The settings the session reads: the on-device model's stand-in, the interface in English.
    final class Settings: @unchecked Sendable {
        var config: Config = .default
    }

    @Test func aDragSelectsThroughTheSessionAndADifferentTextIsDropped() async {
        await withInterfaceLanguage("en") {
            let settings = Settings()
            settings.config.uiLanguage = "en"
            settings.config.provider = .apple
            let stub = StubAppleModel(answer: ["Canberra is the capital."])
            let converter = Converter(loadConfig: { settings.config }, loadCredentials: { _ in throw AWSConfigError.profileNotFound("none") },
                                      loadKey: { _, _ in nil }, loadJargon: { _ in [] }, appleModel: stub)
            let engine = FakeEngine()
            var services = SessionServices(loadSettings: { settings.config })
            services.levelOne = { .engine(engine) }
            services.converter = converter
            let host = FakeHost(services: services, composer: Composer())
            host.focus()
            host.composer.setInputMode(.english)
            host.press(FakeHost.at)
            host.type("que")
            host.press(FakeHost.tab)
            host.type("capital of australia")
            host.press(FakeHost.enter)
            #expect(host.settle { host.composer.phase == .choosing }, "\(host.composer.phase)")
            let row = host.panel?.rows.firstIndex { $0.said.hasPrefix("Canberra") } ?? 1
            host.send(.selectText(ChatTextSelection(row: row, range: 0..<8, text: "Canberra")))
            #expect(host.composer.chatSelection == "Canberra" && host.panel?.chat?.selection?.range == 0..<8)
            host.press(shortcut("c"))
            #expect(host.copied.last == "Canberra" && host.composer.isQuestionChat)
            host.send(.selectText(nil))
            #expect(host.composer.chatSelection == nil && host.panel?.chat?.selection == nil)
            // What the row doesn't read there (an answer that came in since changed it): dropped as the panel shows again.
            host.send(.selectText(ChatTextSelection(row: row, range: 0..<8, text: "Sydney!!")))
            #expect(host.composer.chatSelection == nil, "a selection the row doesn't show is dropped")
        }
    }
}
