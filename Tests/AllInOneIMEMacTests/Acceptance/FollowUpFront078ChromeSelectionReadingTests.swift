import AllInOneIMECore
import AllInOneIMEMac
import AllInOneIMETestSupport
import AppKit
import InputMethodKit
import Testing

@MainActor
struct FollowUpFront078ChromeSelectionReadingTests {
    static let chrome = "com.google.Chrome"
    static let editor = "com.example.editor"
    static let selected = "The board meets on Thursday."
    static let all = NSRange(location: 0, length: (selected as NSString).length)
    static let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)

    @Test func chromeWithItsCheckUnknownReadsTheSelectionAfterTheKeyNotThroughIMK() throws {
        let field = Field(app: Self.chrome, selected: Self.all)
        try field.focus(passwordField: nil)
        field.press(Self.at)
        let context = try #require(field.context)
        let reads = field.client.textReads, told = context.selection?.text

        #expect(reads.isEmpty, "the field's text was read through IMK with the key: \(reads)")
        #expect(told == nil, "the key's context has the selected text: \(String(describing: told))")

        let afterKey = field.now, asked = field.selectionReads, put = field.putInField(field.keyOutputs)
        #expect(field.handled, "\"@\" was left to Chrome, which types it over the selection")
        #expect(afterKey.draft == "@", "the draft: \(afterKey.draft.debugDescription)")
        #expect(asked.count == 1, "the selection wasn't asked for after the key; the key's outputs: \(field.keyOutputNames)")
        #expect(afterKey.pending, "the draft doesn't wait for the selection read after the key (selectionPending)")
        #expect(afterKey.inPanel,
                "the draft isn't kept in the panel (draftInPanel): the input method marks it at the caret, over or after the selection")
        #expect(put.isEmpty, "the key put text in the field: \(put)")

        let id = try #require(asked.first, "no selection read after the key to answer")
        let answered = field.session.handle(.selection(Composer.Selection(text: Self.selected), id: id)).outputs
        let afterRead = field.now, putByRead = field.putInField(answered), readsAfter = field.client.textReads
        #expect(afterRead.selection == Self.selected, "the selection read after the key wasn't taken: \(String(describing: afterRead.selection))")
        #expect(!afterRead.pending, "the draft still waits for the selection")
        #expect(afterRead.inPanel, "the draft left the panel")
        #expect(putByRead.isEmpty, "the answer put text in the field: \(putByRead)")
        #expect(readsAfter.isEmpty, "the field's text was read through IMK: \(readsAfter)")
    }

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

extension FollowUpFront078ChromeSelectionReadingTests {
    @MainActor
    final class Field {
        let client: Textarea
        let session: InputSession
        let secureInput: Locked<Bool>
        var blocksComposing = false
        private(set) var context: FieldContext?
        private(set) var handled = false
        private(set) var keyOutputs: [SessionOutput] = []

        init(app: String, selected: NSRange) {
            client = Textarea(app: app, text: FollowUpFront078ChromeSelectionReadingTests.selected, selected: selected)
            var config = Config.default
            config.uiLanguage = "en"
            config.setOrder([Language.english, .chinese])
            config.useSelection = true
            let settings = config
            var services = SessionServices(loadSettings: { settings })
            let engine = FakeEngine()
            services.levelOne = { .engine(engine) }
            let secure = Locked(initialState: false)
            secureInput = secure
            services.secureInputActive = { secure.withLock { $0 } }
            session = InputSession(services: services, deliver: { _ in })
        }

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

        func focus(passwordField told: Bool?) throws {
            let outputs = session.handle(.focus(FieldInfo(app: client.bundleIdentifier(), terminal: false))).outputs
            let asked = outputs.compactMap { output -> Int? in
                if case let .readPasswordField(focus) = output { return focus }
                return nil
            }
            let focus = try #require(asked.first, "the password check wasn't asked as the field took the focus: \(outputs)")
            _ = session.handle(.passwordField(told, focus: focus))
        }

        func press(_ key: KeyEvent) {
            client.textReads = []
            let read = reading.context(in: client) { session.fieldWants(for: key, given: $0) }
            let response = session.handle(.key(key, read))
            (context, handled, keyOutputs) = (read, response.handled, response.outputs)
        }

        struct Now: Equatable {
            var draft: String
            var pending: Bool
            var inPanel: Bool
            var selection: String?
        }

        var now: Now {
            let composer = session.composer
            return Now(draft: composer.draft, pending: composer.selectionPending, inPanel: composer.draftInPanel,
                       selection: composer.selection?.text)
        }

        var keyOutputNames: [String] { keyOutputs.map { String("\($0)".prefix { $0 != "(" }) } }

        var selectionReads: [Int] {
            keyOutputs.compactMap { output -> Int? in
                if case let .readSelection(id) = output { return id }
                return nil
            }
        }

        func putInField(_ outputs: [SessionOutput]) -> [SessionOutput] {
            outputs.filter { output in
                switch output {
                case .commit, .commitAfterKey, .replace, .typeOut: return true
                default: return false
                }
            }
        }
    }

    final class Textarea: NSObject, IMKTextInput {
        let app: String
        let text: String
        let selected: NSRange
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
