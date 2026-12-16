import AllInOneIMECore
import AllInOneIMEMac
import AllInOneIMETestSupport
import AppKit
import InputMethodKit
import Testing

// The 0.7.8 Chrome selection bug (seen on a real Mac), written from the bug's text by a separate agent (AGENTS.md rules
// 11 and 20). The bug: in Chrome, the caret in a textarea and its text selected (⌘A), the command trigger key ("@",
// `Config.commandTrigger`) doesn't take the selection: the panel opens as with nothing selected, or the draft is marked
// over or after the selection and collapses it, and the selected text is lost or replaced when the panel closes.
// FollowUpFront078ChromeSelectionAcceptanceTests covers it only with the key's context filled in by hand
// (`FieldContext.selectionFollows`), which is why it passed while the bug was real. Here the key goes through the path
// the Mac input method takes (`AllInOneIMEInputController.handleNewKeyDown`): what the session wants of the field
// (`InputSession.fieldWants(for:given:)`) read by the Mac library's own reading (`FieldReading.context(in:wants:)`, as
// the controller's `fieldReading` builds it; its Accessibility closure, `SelectedText.mayBeUntold`, stood in for as it
// answers with Accessibility trusted) from a fake IMK client, then the session handling the key with that context.
//
// The situation: Chrome's password check answers unknown (its page's tree asleep: the shell answers
// `SessionEvent.passwordField(nil, focus:)`), secure input is off, and Chrome's field reports a non-empty
// `selectedRange()` through IMK. Wanted: "@" opens the panel with the selection as what the command works on, nothing
// marked or typed over it meanwhile. The field isn't told to be no password field, so with the key the input method may
// learn only where the selection is, never its text through IMK (the owner's privacy rule): the text is read after the
// key by the shell (`SessionOutput.readSelection`, answered with `SessionEvent.selection`; on the Mac
// `SelectedText.readInBrowser`, which wakes the page and checks the focused element is no password field first, not
// tested here), and the draft waits for it in the panel (`Composer.selectionPending`, `Composer.draftInPanel`).
// Unchanged (guards, passing before the fix): a field told to be a password field, secure input on, a caret with nothing
// selected, and an app that isn't Chromium's read no selection, after the key or with it.

@MainActor
struct FollowUpFront078ChromeSelectionReadingTests {
    static let chrome = "com.google.Chrome"
    static let editor = "com.example.editor"
    static let selected = "The board meets on Thursday."
    /// All of the field's text, selected (⌘A).
    static let all = NSRange(location: 0, length: (selected as NSString).length)
    /// "@", Shift and 2 on a U.S. keyboard.
    static let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)

    // MARK: - The bug: Chrome, its password check unknown, text selected

    @Test func chromeWithItsCheckUnknownReadsTheSelectionAfterTheKeyNotThroughIMK() throws {
        let field = Field(app: Self.chrome, selected: Self.all)
        try field.focus(passwordField: nil)
        field.press(Self.at)
        let context = try #require(field.context)
        let reads = field.client.textReads, told = context.selection?.text

        // (a) Nothing of the field's text read through IMK with the key: it isn't told to be no password field.
        #expect(reads.isEmpty, "the field's text was read through IMK with the key: \(reads)")
        #expect(told == nil, "the key's context has the selected text: \(String(describing: told))")

        // (b) The selection asked for after the key, the draft waiting for it in the panel, nothing put in the field.
        let afterKey = field.now, asked = field.selectionReads, put = field.putInField(field.keyOutputs)
        #expect(field.handled, "\"@\" was left to Chrome, which types it over the selection")
        #expect(afterKey.draft == "@", "the draft: \(afterKey.draft.debugDescription)")
        #expect(asked.count == 1, "the selection wasn't asked for after the key; the key's outputs: \(field.keyOutputNames)")
        #expect(afterKey.pending, "the draft doesn't wait for the selection read after the key (selectionPending)")
        #expect(afterKey.inPanel,
                "the draft isn't kept in the panel (draftInPanel): the input method marks it at the caret, over or after the selection")
        #expect(put.isEmpty, "the key put text in the field: \(put)")

        // (c) The shell's answer is the selection the command works on.
        let id = try #require(asked.first, "no selection read after the key to answer")
        let answered = field.session.handle(.selection(Composer.Selection(text: Self.selected), id: id)).outputs
        let afterRead = field.now, putByRead = field.putInField(answered), readsAfter = field.client.textReads
        #expect(afterRead.selection == Self.selected, "the selection read after the key wasn't taken: \(String(describing: afterRead.selection))")
        #expect(!afterRead.pending, "the draft still waits for the selection")
        #expect(afterRead.inPanel, "the draft left the panel")
        #expect(putByRead.isEmpty, "the answer put text in the field: \(putByRead)")
        #expect(readsAfter.isEmpty, "the field's text was read through IMK: \(readsAfter)")
    }

    // MARK: - Unchanged: no selection read

    @Test func chromeFieldToldAPasswordFieldIsNeverRead() throws {
        let field = Field(app: Self.chrome, selected: Self.all)
        try field.focus(passwordField: true)
        field.press(Self.at)
        try Self.notRead(field, "a field told to be a password field")
    }

    enum SecureInput: String, CaseIterable, Sendable, CustomTestStringConvertible {
        case elsewhere = "secure input on (another app's)"
        case inTheField = "secure input on for Chrome's field"
        var testDescription: String { rawValue }
    }

    @Test(arguments: SecureInput.allCases)
    func chromeWithItsCheckUnknownAndSecureInputOnIsNotRead(secure: SecureInput) throws {
        let field = Field(app: Self.chrome, selected: Self.all)
        try field.focus(passwordField: nil)
        field.secureInput.withLock { $0 = true }
        field.blocksComposing = secure == .inTheField
        field.press(Self.at)
        try Self.notRead(field, secure.rawValue)
    }

    @Test func chromeWithItsCheckUnknownAndACaretOpensAsWithNoSelection() throws {
        // The caret at the field's start, nothing selected: "@" opens the list there.
        let field = Field(app: Self.chrome, selected: NSRange(location: 0, length: 0))
        try field.focus(passwordField: nil)
        field.press(Self.at)
        let now = field.now, asked = field.selectionReads
        #expect(field.handled, "\"@\" was left to Chrome")
        #expect(now.draft == "@", "the draft: \(now.draft.debugDescription)")
        #expect(asked.isEmpty, "the selection was asked for after the key: \(field.keyOutputNames)")
        #expect(!now.pending, "the draft waits for a selection")
        #expect(now.selection == nil, "the draft took a selection: \(String(describing: now.selection))")
        #expect(!now.inPanel, "the draft is kept in the panel as for a selection")
    }

    @Test func anEditorWithItsCheckUnknownIsNotRead() throws {
        let field = Field(app: Self.editor, selected: Self.all)
        try field.focus(passwordField: nil)
        field.press(Self.at)
        try Self.notRead(field, "an editor (not Chromium), its check unknown")
    }

    /// Nothing of the selection read for the "@" key just pressed in `field` (`why`: where): not through IMK with the
    /// key, not asked for after it, and the draft takes none.
    static func notRead(_ field: Field, _ why: String) throws {
        let context = try #require(field.context)
        let reads = field.client.textReads, told = context.selection?.text, asked = field.selectionReads, now = field.now
        #expect(asked.isEmpty, "\(why): the selection was asked for after the key: \(field.keyOutputNames)")
        #expect(reads.isEmpty, "\(why): the field's text was read through IMK: \(reads)")
        #expect(told == nil, "\(why): the key's context has the selected text: \(String(describing: told))")
        #expect(!now.pending, "\(why): the draft waits for a selection")
        #expect(now.selection == nil, "\(why): the draft took a selection: \(String(describing: now.selection))")
    }
}

// MARK: - The field and the input method

extension FollowUpFront078ChromeSelectionReadingTests {
    /// A field's session as the Mac input method runs it: the core's session (`InputSession`, a stand-in engine:
    /// `FakeEngine`), a key read through the controller's `fieldReading` and handed over as `handleNewKeyDown` does.
    @MainActor
    final class Field {
        let client: Textarea
        let session: InputSession
        /// Secure input is on (whoever has it): the session's services and the reading both tell it.
        let secureInput: Locked<Bool>
        /// Secure input is on for the field's own app (`SecureInput.blocksComposing`).
        var blocksComposing = false
        /// What the last key's reading built, whether the session took the key, and what it answered.
        private(set) var context: FieldContext?
        private(set) var handled = false
        private(set) var keyOutputs: [SessionOutput] = []

        init(app: String, selected: NSRange) {
            client = Textarea(app: app, text: FollowUpFront078ChromeSelectionReadingTests.selected, selected: selected)
            var config = Config.default
            config.uiLanguage = "en"
            config.setOrder([Language.english, .chinese])
            config.useSelection = true  // the default: commands work on the selection
            let settings = config
            var services = SessionServices(loadSettings: { settings })
            let engine = FakeEngine()
            services.levelOne = { .engine(engine) }
            let secure = Locked(initialState: false)
            secureInput = secure
            services.secureInputActive = { secure.withLock { $0 } }
            session = InputSession(services: services, deliver: { _ in })
        }

        /// The controller's `fieldReading`: secure input as the session's services tell it, the password field told only
        /// after the key (`passwordField` nil here), Chromium told by `ChromiumApps.Known` (no bundle looked up), and
        /// `SelectedText.mayBeUntold` as it answers with Accessibility trusted (no real Accessibility).
        var reading: FieldReading {
            let secure = secureInput, blocks = blocksComposing
            let apps = ChromiumApps.Known { _ in nil }
            return FieldReading(isTerminal: { _ in false }, secureInputActive: { secure.withLock { $0 } },
                                blocksComposing: { _ in blocks }, passwordField: { nil },
                                selectionMayBeUntold: { client, chromium in
                                    guard let client, !chromium else { return true }
                                    let range = client.selectedRange()
                                    return range.location == NSNotFound || range.length == NSNotFound
                                },
                                chromiumApp: { apps.isChromium($0) })
        }

        /// `activateServer`: the session told of the field, and its password check (`SessionOutput.readPasswordField`)
        /// answered as the shell does: `told` (nil: it couldn't tell, as in Chrome with its page's tree asleep).
        func focus(passwordField told: Bool?) throws {
            let outputs = session.handle(.focus(FieldInfo(app: client.bundleIdentifier(), terminal: false))).outputs
            let asked = outputs.compactMap { output -> Int? in
                if case let .readPasswordField(focus) = output { return focus }
                return nil
            }
            let focus = try #require(asked.first, "the password check wasn't asked as the field took the focus: \(outputs)")
            _ = session.handle(.passwordField(told, focus: focus))
        }

        /// The controller's `handleNewKeyDown`: the field read as the session wants it, the key handed over with that.
        func press(_ key: KeyEvent) {
            client.textReads = []
            let read = reading.context(in: client) { session.fieldWants(for: key, given: $0) }
            let response = session.handle(.key(key, read))
            (context, handled, keyOutputs) = (read, response.handled, response.outputs)
        }

        /// What the session's draft is now: kept small, so a failed expectation says only this.
        struct Now: Equatable {
            var draft: String
            /// `Composer.selectionPending`, `Composer.draftInPanel`, the text of `Composer.selection`.
            var pending: Bool
            var inPanel: Bool
            var selection: String?
        }

        var now: Now {
            let composer = session.composer
            return Now(draft: composer.draft, pending: composer.selectionPending, inPanel: composer.draftInPanel,
                       selection: composer.selection?.text)
        }

        /// What the last key answered, by kind (`panel`, `readSelection` …).
        var keyOutputNames: [String] { keyOutputs.map { String("\($0)".prefix { $0 != "(" }) } }

        /// The selection reads the last key asked for (`SessionOutput.readSelection`), by id.
        var selectionReads: [Int] {
            keyOutputs.compactMap { output -> Int? in
                if case let .readSelection(id) = output { return id }
                return nil
            }
        }

        /// What of `outputs` puts text in the field (over its selection).
        func putInField(_ outputs: [SessionOutput]) -> [SessionOutput] {
            outputs.filter { output in
                switch output {
                case .commit, .commitAfterKey, .replace, .typeOut: return true
                default: return false
                }
            }
        }
    }

    /// Chrome's textarea (or another app's field) as IMK tells it: its app, its text, what is selected, no marked text.
    /// It reads its text back for a range in it, as Chromium's view does, and counts each such read (`textReads`): the
    /// field's text, which the input method may not read through IMK in a field not told to be no password field.
    final class Textarea: NSObject, IMKTextInput {
        let app: String
        let text: String
        let selected: NSRange
        /// The ranges whose text was asked for (`attributedSubstring(from:)`, `string(from:actualRange:)`).
        var textReads: [NSRange] = []

        init(app: String, text: String, selected: NSRange) {
            (self.app, self.text, self.selected) = (app, text, selected)
        }

        private func read(_ range: NSRange) -> String? {
            textReads.append(range)
            let total = (text as NSString).length
            guard range.location != NSNotFound, range.location >= 0, range.length >= 0, range.location <= total,
                  range.length <= total - range.location else { return nil }
            return (text as NSString).substring(with: range)
        }

        func selectedRange() -> NSRange { selected }
        func markedRange() -> NSRange { NSRange(location: NSNotFound, length: 0) }
        func length() -> Int { (text as NSString).length }
        func attributedSubstring(from range: NSRange) -> NSAttributedString! { read(range).map { NSAttributedString(string: $0) } }
        func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { read(range) }
        func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect {
            NSRect(x: 100 + CGFloat(aRange.location) * 8, y: 500, width: 1, height: 18)
        }
        func attributes(forCharacterIndex index: Int, lineHeightRectangle lineRect: UnsafeMutablePointer<NSRect>!) -> [AnyHashable: Any]! {
            [:]
        }
        func characterIndex(for point: NSPoint, tracking mappingMode: IMKLocationToOffsetMappingMode,
                            inMarkedRange: UnsafeMutablePointer<ObjCBool>!) -> Int { NSNotFound }
        func insertText(_ string: Any!, replacementRange: NSRange) {}
        func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {}
        func validAttributesForMarkedText() -> [Any]! { [] }
        func overrideKeyboard(withKeyboardNamed keyboardUniqueName: String!) {}
        func selectMode(_ modeIdentifier: String!) {}
        func supportsUnicode() -> Bool { true }
        func bundleIdentifier() -> String! { app }
        func windowLevel() -> CGWindowLevel { CGWindowLevelForKey(.normalWindow) }
        func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool { false }
        func uniqueClientIdentifierString() -> String! { "followup-front078-chrome-selection" }
    }
}
