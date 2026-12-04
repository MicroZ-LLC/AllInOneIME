import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// A magic key that is Chinese punctuation, right after Chinese the input method itself put in, where the field can't
// tell the character before the caret (owner's bug on #244, 2026-12-02). The acceptance tests, written from the owner's
// words by an author other than the implementation's (whose changes don't edit them).
//
// The owner's spec:
//   - #244: a magic key (`Config.commandTrigger`) of ! $ ^ (`Config.punctuationTriggers`) types ！ ¥ …… right after
//     Chinese text, not the command list. But where the field can't tell the character before the caret (a terminal:
//     its text stays here, no text, no caret), the list opens, even right after Chinese the input method itself put in.
//   - The rule now: where the field can't tell the character before the caret, the last character the input method put
//     in counts as the one there, if nothing happened since (no click, no arrow, no Return, no switch of app or field, no
//     ⌫, no shortcut: `LastTyped`'s rules). If that isn't known either, the list opens as before.
//   - One rule for ! $ ^. The default @ is unchanged.
//   - A field that tells the character before the caret: #244 as it is (what the field says decides).
//
// Cases (the owner's numbering): 1 nihao Space (你好) then ! → ！, no list; 2 the same for $ → ¥ and ^ → ……; 3 after
// a voice result; 4 after a candidate picked with a digit; 5 after Chinese punctuation the input method put in (，from
// ","); 6 not after an arrow, Return, ⌫, a click, a switch of field (or app), a shortcut since; 7 not at a session's
// start, nothing typed; 8 not after Latin text the input method put in, nor after a space ("你好 "); 9 the default @
// after 你好 as today (the list opens); 10 a field that tells the character before the caret as #244 has it, and one
// that tells its caret but no text.
//
// A field's session (`FakeHost`), typed as the user types; the stand-in engine punctuates as the deployed rime-ice does
// (`TriggerPunctuationAcceptanceTests.RimeIcePunctuationEngine`: ! ！, $ ¥, ^ ……, `,` ，) and lets every other key
// through while idle; the app types what the session lets through. What the user sees is the field's text afterwards
// and whether the command list is open.
//
// Assumptions where the spec leaves room: "a click" is each way the session hears of one (a mouse button down anywhere,
// `SessionEvent.pointerDown`; the app asking for what is pending, `SessionEvent.commit`; the system telling a button
// used since, `SessionServices.buttonUsedWithin`); "any other key" includes Tab, Esc and ↑ as `LastTyped` says; "Latin
// text the input method put in" is pinyin put in as typed with Return ("nihao"), after which, as the spec says, the list
// opens as today (not text, as after "nihao" a field tells: `Composer.continuesWord`); "a field that tells its caret but
// no text" tells where the caret is (`FieldContext.selectedRange`) and that the character before it is unknown, so the
// new rule applies there as in a terminal. A WeChat-like field (`tellsNoText`) can't tell the character either, so the
// rule is the same there (one behaviour everywhere).
//
// The owner's decision of 2026-12-03 (the magic key only at the start, MagicKeyAtStartAcceptanceTests) changed cases 8, 9
// and 10: the list opens only where nothing is before the caret on its line, or nothing is known of it. After any text
// the input method put in (Latin as typed too: nihao！) or a space typed (你好 ！), and after Chinese for the default @
// (你好@), the magic key gives its own character, as where it isn't the magic key; after a digit typed, ! is ！ (你好3！).
// Where nothing is known (6, 7) the list opens as before.
@Suite(.serialized)
struct TriggerPunctuationAfterOwnCommitAcceptanceTests {
    typealias Base = TriggerPunctuationAcceptanceTests

    static let punctuationTriggers = Base.punctuationTriggers
    static func mark(_ trigger: String) throws -> String { try #require(Base.punctuation[trigger]) }

    // MARK: - The rig

    /// The settings, and what the system tells: a button clicked anywhere since, fn held, the time.
    final class World: @unchecked Sendable {
        var config: Config
        var clicked = false
        var fnHeld = false
        var now: TimeInterval = 100
        init(_ config: Config) { self.config = config }
    }

    /// How the field tells its text.
    enum Field: String, CaseIterable, Sendable, CustomTestStringConvertible {
        /// A terminal, as the owner's bug has it: its text stays here (`FieldInfo.textStaysHere`), no text, no caret.
        case terminal
        /// A terminal read as the Mac reads a field (`FakeHost.readsWhatIsWanted`): what the session asks for.
        case terminalMacReads
        /// Nothing of its text (as WeChat's): the character before the caret unknown.
        case unreadable
        /// Where the caret is, but no text: the character before it unknown.
        case caretOnly
        /// Everything with each key (TextEdit's): the character before the caret told.
        case readable
        /// What the session asks for with each key, as the Mac reads it: the character before the caret told.
        case macReads
        var testDescription: String { rawValue }

        /// Fields that can't tell the character before the caret.
        static let silent: [Field] = [.terminal, .terminalMacReads, .unreadable, .caretOnly]
        /// Fields that tell it.
        static let telling: [Field] = [.readable, .macReads]
        var isTerminal: Bool { self == .terminal || self == .terminalMacReads }
    }

    /// A text field with the focus, Chinese pinyin input, typed in as the user types; the app types what the session lets
    /// through.
    struct Rig {
        let host: FakeHost
        let world: World
        let field: Field
        let trigger: String

        /// `trigger` the magic key; `document` already in the field, the caret at its end; `voice`: voice input on.
        /// Autocomplete off: nothing asked of any AI.
        init(_ field: Field, trigger: String, document: String = "", voice: Bool = false) {
            var config = Config.default
            config.inputLanguages = [.chinese, .english]
            config.defaultInput = .chinese
            config.autocomplete = false
            config.commandTrigger = trigger
            if voice { config.voiceInput = true }
            let world = World(config)
            var services = SessionServices(loadSettings: { world.config })
            let engine = Base.RimeIcePunctuationEngine()
            services.levelOne = { .engine(engine) }
            services.buttonUsedWithin = { _ in world.clicked }
            services.pointerUsedWithin = { _ in world.clicked }
            if voice {
                services.voiceSupported = { true }
                services.fnKeyAction = { .nothing }
                services.isVoiceKeyHeld = { world.fnHeld }
                services.uptime = { world.now }
            }
            let host = FakeHost(services: services)
            host.app = "com.example.editor"
            host.terminal = field.isTerminal
            host.tellsNoText = Field.silent.contains(field)
            host.readsWhatIsWanted = field == .macReads || field == .terminalMacReads
            host.appTypesKeys = true
            host.document = document
            host.focus()
            (self.host, self.world, self.field, self.trigger) = (host, world, field, trigger)
        }

        var document: String { host.document }
        /// The command list is open: the magic key held (not in the field), its rows showing.
        var listOpen: Bool { host.composer.draft == trigger && !(host.panel?.rows ?? []).isEmpty }
        /// Nothing pending: no draft, nothing composed, no rows.
        var idle: Bool { host.composer.draft.isEmpty && !host.composer.isComposing && (host.panel?.rows ?? []).isEmpty }
        var state: String {
            "document \(String(reflecting: document)), draft \(String(reflecting: host.composer.draft)), "
                + "rows \((host.panel?.rows ?? []).map(\.text))"
        }

        /// What the field tells with a key (or a change of the modifiers), as this kind of field does.
        var told: FieldContext {
            switch field {
            case .readable, .macReads: return host.context
            case .terminal, .terminalMacReads, .unreadable:
                return FieldContext(read: [.secure], secure: false, beforeCaret: .unknown, text: nil)
            case .caretOnly:
                return FieldContext(read: [.secure, .selectedRange, .beforeCaret], secure: false,
                                    selectedRange: host.caret..<host.caret, beforeCaret: .unknown, text: nil)
            }
        }

        @discardableResult
        func press(_ key: KeyEvent) -> Bool {
            switch field {
            case .macReads, .terminalMacReads: return host.press(key)
            default: return host.press(key, with: told)
            }
        }

        /// Types `text`, a key a character (" " the space bar, a magic-key symbol or @ with Shift).
        func type(_ text: String) {
            for character in text {
                let symbol = String(character)
                if character == " " {
                    press(FakeHost.space)
                } else if Base.punctuationTriggers.contains(symbol) || Base.otherTriggers.contains(symbol) || symbol == "@" {
                    press(Base.key(symbol))
                } else {
                    press(KeyEvent(keyCode: 0, characters: symbol))
                }
            }
        }

        /// Pinyin `letters`, then `pick` (Space by default): what it picks goes in.
        func pinyin(_ letters: String, pick: KeyEvent = FakeHost.space) {
            type(letters)
            press(pick)
        }

        /// The magic key.
        func magicKey() { press(Base.key(trigger)) }

        /// fn held until dictation listens, `words` heard, fn let go: the words go in (`VoiceFnAcceptanceTests`).
        func speak(_ words: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
            world.fnHeld = true
            host.send(.modifiers(ModifierChange(key: .function, modifiers: [.function], timestamp: world.now), told))
            world.now += 1
            host.fireTimers { (host.timerDelays[$0] ?? 0) <= 1 }
            let started = host.platformActions.compactMap { if case let .startVoice(id, _) = $0 { id } else { nil } }
            let id = try #require(started.last, "no dictation started: \(host.platformActions)", sourceLocation: sourceLocation)
            host.send(.voice(.text(words, id: id)))
            world.now += 0.5
            world.fnHeld = false
            host.send(.modifiers(ModifierChange(key: .function, modifiers: [], timestamp: world.now), told))
            host.send(.voice(.finished(words, id: id)))
        }
    }

    // MARK: 1, 2. nihao Space, then the magic key: the punctuation, no list

    /// 你好 put in by the input method, then ! $ ^: 你好！ 你好¥ 你好……, no list, where the field can't tell what is
    /// before the caret.
    @Test(arguments: Field.silent, punctuationTriggers)
    func afterChineseTheInputMethodPutInTheMagicKeyIsThePunctuation(field: Field, trigger: String) throws {
        let rig = Rig(field, trigger: trigger)
        rig.pinyin("nihao")
        #expect(rig.document == "你好", "\(field): \(rig.state)")
        rig.magicKey()
        let mark = try Self.mark(trigger)
        #expect(rig.document == "你好" + mark && rig.idle, "\(field) 你好\(trigger): \(rig.state)")
    }

    /// The magic key twice after 你好: 你好！！ (the first ！ is Chinese punctuation the input method put in).
    @Test(arguments: Field.silent, punctuationTriggers)
    func theMagicKeyTwiceAfterChineseIsThePunctuationTwice(field: Field, trigger: String) throws {
        let rig = Rig(field, trigger: trigger)
        rig.pinyin("nihao")
        rig.magicKey()
        rig.magicKey()
        let mark = try Self.mark(trigger)
        #expect(rig.document == "你好" + mark + mark && rig.idle, "\(field) 你好\(trigger)\(trigger): \(rig.state)")
    }

    // MARK: 3. After a voice result

    /// 你好 spoken (voice input put it in), then the magic key: the punctuation, no list.
    @Test(arguments: Field.silent, punctuationTriggers)
    func afterAVoiceResultTheMagicKeyIsThePunctuation(field: Field, trigger: String) throws {
        let rig = Rig(field, trigger: trigger, voice: true)
        try rig.speak("你好")
        #expect(rig.document == "你好", "\(field): \(rig.state)")
        rig.magicKey()
        let mark = try Self.mark(trigger)
        #expect(rig.document == "你好" + mark && rig.idle, "\(field) (spoken) 你好\(trigger): \(rig.state)")
    }

    // MARK: 4. After a candidate picked with a digit

    /// nihao, 2 (拟好, the second candidate), then the magic key: the punctuation, no list.
    @Test(arguments: Field.silent, punctuationTriggers)
    func afterACandidatePickedWithADigitTheMagicKeyIsThePunctuation(field: Field, trigger: String) throws {
        let rig = Rig(field, trigger: trigger)
        rig.pinyin("nihao", pick: KeyEvent(keyCode: 0x13, characters: "2"))
        #expect(rig.document == "拟好", "\(field): \(rig.state)")
        rig.magicKey()
        let mark = try Self.mark(trigger)
        #expect(rig.document == "拟好" + mark && rig.idle, "\(field) 拟好\(trigger): \(rig.state)")
    }

    // MARK: 5. After Chinese punctuation the input method put in

    /// hao, Space, `,` (好，), then the magic key: 好，！; and `,` alone (，) then the magic key: ，！. No list.
    @Test(arguments: Field.silent, punctuationTriggers)
    func afterChinesePunctuationTheInputMethodPutInTheMagicKeyIsThePunctuation(field: Field, trigger: String) throws {
        let mark = try Self.mark(trigger)
        let after = Rig(field, trigger: trigger)
        after.pinyin("hao")
        after.type(",")
        #expect(after.document == "好，", "\(field): \(after.state)")
        after.magicKey()
        #expect(after.document == "好，" + mark && after.idle, "\(field) 好，\(trigger): \(after.state)")

        let alone = Rig(field, trigger: trigger)
        alone.type(",")
        #expect(alone.document == "，", "\(field): \(alone.state)")
        alone.magicKey()
        #expect(alone.document == "，" + mark && alone.idle, "\(field) ，\(trigger): \(alone.state)")
    }

    // MARK: 6. Something happened since: the list, as before

    /// What happens between 你好 going in and the magic key, after which the caret may be anywhere.
    enum Since: String, CaseIterable, Sendable, CustomTestStringConvertible {
        case leftArrow, rightArrow, upArrow, returnKey, backspace, tab, escape
        /// ⌃A, a shortcut (a terminal's start of the line).
        case shortcut
        /// A mouse button down anywhere (`SessionEvent.pointerDown`).
        case pointerDown
        /// A click in the app, which asks for what is pending (`SessionEvent.commit`).
        case clickInTheApp
        /// A click the system tells of, nothing else told (`SessionServices.buttonUsedWithin`).
        case clickToldBySystem
        /// Another field took the focus, then this one again.
        case fieldSwitch
        /// Another app's field took the focus.
        case appSwitch
        var testDescription: String { rawValue }

        func happen(in rig: Rig) {
            switch self {
            case .leftArrow: rig.press(KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}"))
            case .rightArrow: rig.press(KeyEvent(keyCode: VirtualKey.right, characters: "\u{F703}"))
            case .upArrow: rig.press(FakeHost.up)
            case .returnKey: rig.press(FakeHost.enter)
            case .backspace: rig.press(KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}"))
            case .tab: rig.press(FakeHost.tab)
            case .escape: rig.press(FakeHost.escape)
            case .shortcut:
                rig.press(KeyEvent(keyCode: 0x00, characters: "\u{01}", charactersIgnoringModifiers: "a", modifiers: .control))
            case .pointerDown: rig.host.send(.pointerDown)
            case .clickInTheApp: rig.host.send(.commit)
            case .clickToldBySystem: rig.world.clicked = true
            case .fieldSwitch:
                rig.host.send(.blur)
                rig.host.focus()
            case .appSwitch:
                rig.host.send(.blur)
                rig.host.app = "com.example.other"
                rig.host.focus()
            }
        }
    }

    /// 你好 put in, then any of `Since`, then the magic key: the character before the caret isn't known, so the list
    /// opens, nothing put in.
    @Test(arguments: Field.silent, Since.allCases)
    func afterSomethingSinceTheListOpens(field: Field, since: Since) throws {
        for trigger in Self.punctuationTriggers {
            let rig = Rig(field, trigger: trigger)
            rig.pinyin("nihao")
            #expect(rig.document == "你好", "\(field): \(rig.state)")
            since.happen(in: rig)
            #expect(rig.host.composer.input == .language(.chinese), "\(field) \(since): not in Chinese input")
            let before = rig.document
            rig.magicKey()
            let mark = try Self.mark(trigger)
            #expect(rig.listOpen && rig.document == before && !rig.document.hasSuffix(mark),
                    "\(field) 你好, \(since), \(trigger): \(rig.state)")
        }
    }

    /// 你好 put in, then a digit typed straight in (你好3), then the magic key: what was typed last counts, after it the
    /// magic key gives its own character, as after any digit: pinyin's punctuation (你好3！; owner, 2026-12-03).
    @Test(arguments: Field.silent, punctuationTriggers)
    func whatWasTypedAfterTheChineseCounts(field: Field, trigger: String) throws {
        let rig = Rig(field, trigger: trigger)
        rig.pinyin("nihao")
        rig.type("3")
        #expect(rig.document == "你好3", "\(field): \(rig.state)")
        rig.magicKey()
        let mark = try Self.mark(trigger)
        #expect(rig.document == "你好3" + mark && rig.idle, "\(field) 你好3\(trigger): \(rig.state)")
    }

    // MARK: 7. A session's start, nothing typed: the list

    /// Nothing typed in the field yet (an empty field, or 你好 the app's own): the list opens, as before.
    @Test(arguments: Field.silent, punctuationTriggers)
    func atASessionsStartTheListOpens(field: Field, trigger: String) {
        for document in ["", "你好"] {
            let rig = Rig(field, trigger: trigger, document: document)
            rig.magicKey()
            #expect(rig.listOpen && rig.document == document, "\(field) \(String(reflecting: document)) \(trigger): \(rig.state)")
        }
    }

    // MARK: 8. After Latin text the input method put in, or a space: the key's own character

    /// nihao, Return (the pinyin put in as typed), then the magic key: text the input method put in is before the caret,
    /// so the key gives its own character (nihao！), no list (owner, 2026-12-03; it opened the list before).
    @Test(arguments: Field.silent, punctuationTriggers)
    func afterLatinTextTheInputMethodPutInTheMagicKeyIsThePunctuation(field: Field, trigger: String) throws {
        let rig = Rig(field, trigger: trigger)
        rig.pinyin("nihao", pick: FakeHost.enter)
        #expect(rig.document == "nihao", "\(field): \(rig.state)")
        rig.magicKey()
        let mark = try Self.mark(trigger)
        #expect(rig.document == "nihao" + mark && rig.idle, "\(field) nihao\(trigger): \(rig.state)")
    }

    /// 你好, then a space (你好 ), then the magic key: a space is not the start, the key gives its own character (你好 ！),
    /// no list (owner, 2026-12-03; it opened the list before).
    @Test(arguments: Field.silent, punctuationTriggers)
    func afterASpaceTheMagicKeyIsThePunctuation(field: Field, trigger: String) throws {
        let rig = Rig(field, trigger: trigger)
        rig.pinyin("nihao")
        rig.type(" ")
        #expect(rig.document == "你好 ", "\(field): \(rig.state)")
        rig.magicKey()
        let mark = try Self.mark(trigger)
        #expect(rig.document == "你好 " + mark && rig.idle, "\(field) 你好 \(trigger): \(rig.state)")
    }

    // MARK: 9. The default @: text after what the input method put in

    /// 你好 (or 好，, or nihao as typed) put in by the input method, then @: text (你好@; owner, 2026-12-03: only the start
    /// opens the list, "谢谢@张三" goes in as typed); ! there, not the magic key, is ！ as pinyin types it.
    @Test(arguments: Field.silent)
    func theDefaultAtAfterWhatTheInputMethodPutInIsText(field: Field) {
        let chinese = Rig(field, trigger: "@")
        chinese.pinyin("nihao")
        chinese.magicKey()
        #expect(chinese.idle && chinese.document == "你好@", "\(field) 你好@: \(chinese.state)")

        let punctuated = Rig(field, trigger: "@")
        punctuated.pinyin("hao")
        punctuated.type(",")
        punctuated.magicKey()
        #expect(punctuated.idle && punctuated.document == "好，@", "\(field) 好，@: \(punctuated.state)")

        let latin = Rig(field, trigger: "@")
        latin.pinyin("nihao", pick: FakeHost.enter)
        #expect(latin.document == "nihao", "\(field): \(latin.state)")
        latin.magicKey()
        #expect(latin.idle && latin.document == "nihao@", "\(field) nihao@: \(latin.state)")

        let bang = Rig(field, trigger: "@")
        bang.pinyin("nihao")
        bang.type("!")
        #expect(bang.document == "你好！" && bang.idle, "\(field) 你好! with @: \(bang.state)")
    }

    // MARK: 10. A field that tells the character before the caret: as #244 has it

    /// TextEdit-like: 你好 put in, then the magic key: the punctuation; an empty field: the list; a space before the caret:
    /// the punctuation too (owner, 2026-12-03: a space is not the start).
    @Test(arguments: Field.telling, punctuationTriggers)
    func whereTheFieldTellsTheCharacter244IsAsItWas(field: Field, trigger: String) throws {
        let mark = try Self.mark(trigger)
        let typed = Rig(field, trigger: trigger)
        typed.pinyin("nihao")
        typed.magicKey()
        #expect(typed.document == "你好" + mark && typed.idle, "\(field) 你好\(trigger): \(typed.state)")

        let there = Rig(field, trigger: trigger, document: "你好")
        there.magicKey()
        #expect(there.document == "你好" + mark && there.idle, "\(field) 你好\(trigger) (already there): \(there.state)")

        let empty = Rig(field, trigger: trigger)
        empty.magicKey()
        #expect(empty.listOpen && empty.document.isEmpty, "\(field) \(trigger) in an empty field: \(empty.state)")

        let spaced = Rig(field, trigger: trigger, document: "你好 ")
        spaced.magicKey()
        #expect(spaced.document == "你好 " + mark && spaced.idle, "\(field) 你好 \(trigger): \(spaced.state)")
    }

    /// Where the field tells the character before the caret, it decides over what the input method put in: 你好 put in,
    /// then the caret at the field's start (not seen by the input method): the list; then the app's own newline after it:
    /// the list (owner, 2026-12-03: the start of a line); then the app's own space after it: the punctuation (a space is
    /// not the start).
    @Test(arguments: Field.telling, punctuationTriggers)
    func whatTheFieldTellsDecidesOverWhatTheInputMethodPutIn(field: Field, trigger: String) throws {
        let mark = try Self.mark(trigger)
        let spaced = Rig(field, trigger: trigger)
        spaced.pinyin("nihao")
        spaced.host.document = "你好 "
        spaced.magicKey()
        #expect(spaced.document == "你好 " + mark && spaced.idle, "\(field) 你好 (the app's space) \(trigger): \(spaced.state)")

        let newline = Rig(field, trigger: trigger)
        newline.pinyin("nihao")
        newline.host.document = "你好\n"
        newline.magicKey()
        #expect(newline.listOpen && newline.document == "你好\n", "\(field) 你好⏎ (the app's newline) \(trigger): \(newline.state)")

        let atStart = Rig(field, trigger: trigger)
        atStart.pinyin("nihao")
        atStart.host.caretOffset = 0
        atStart.magicKey()
        #expect(atStart.listOpen && atStart.document == "你好", "\(field) |你好 \(trigger): \(atStart.state)")
    }
}
