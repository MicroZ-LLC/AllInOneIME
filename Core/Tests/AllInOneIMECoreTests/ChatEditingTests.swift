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
        // ⌘R on an answer just given is the app's (QuestionHistoryTests), but with text selected it only takes it away.
        #expect(!composer.handleKeyDown(shortcut("r")).handled)
        _ = composer.selectChatText(row: 1, range: 0..<5, text: "First")
        #expect(composer.handleKeyDown(shortcut("r")).handled && composer.chatSelection == nil && composer.isQuestionChat)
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

    // MARK: - The session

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
