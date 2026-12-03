import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// The magic key right after a word: one rule for every magic key (owner's decisions, 2026-12-03, 0.7.7; AGENTS.md rule 1).
// The acceptance tests, written from the owner's words by an author other than the implementation's (whose changes
// don't edit them: AGENTS.md rule 11).
//
// The owner's spec:
//   - Every magic key (`Config.commandTrigger`: the default @, any choosable symbol ~ # % & * + ! $ ^) follows the same
//     rule, whoever typed the character before the caret. That character an ASCII letter, digit, ".", "_" or "-"
//     (`Composer.continuesWord`), as the FIELD reports it (`FieldContext.beforeCaret`), or, where the field tells nothing
//     (a terminal, a password manager, a field not read), as the input method just typed it straight in
//     (`LastTyped.character`): the symbol is typed as text, no command list. `hello` + `@` → `hello@`; `bob@example.com`.
//   - A sentence's start, an empty field, after a space, a newline or an ideographic space (U+3000), or a selection in
//     the field (the command works on it): the list opens, as today.
//   - After Chinese (a CJK character, kana, CJK or full-width punctuation, “ ” ‘ ’ … — · ¥): ! $ ^ give ！ ¥ …… (#244,
//     #247). The other magic keys (@ ~ # % & * +) have no Chinese punctuation: unchanged, the list opens (`谢谢@张三`).
//   - #247 stays: where the field tells nothing, Chinese the input method put in counts for ! $ ^
//     (`LastTyped.insertedCharacter`); Latin it put in (pinyin as typed) doesn't, and the list opens.
//   - Everything else unchanged.
//   - The owner's decisions on the first run: in a field that reports characters, after `nihao` + Return (pinyin put in
//     as typed) the magic key is text; English input follows the same rule for ! $ ^ as for @; a word before the caret
//     means the selection isn't read (`InputSession.fieldWants`).
//
// A field's session (`FakeHost`), typed as the user types; the stand-in engine punctuates as the deployed rime-ice does
// (`TriggerPunctuationAcceptanceTests.RimeIcePunctuationEngine`: ! ！, $ ¥, ^ ……, `,` ，) and lets every other key through
// while idle; the app types what the session lets through. What the user sees: the field's text afterwards, whether
// the command list is open, and what the command works on. What the session reads of the field for the key
// (`InputSession.fieldWants`), as the Mac asks for it, is checked too: the Mac reads only what it is asked for.
//
// Assumptions where the spec leaves room: "the field reports" is a field that tells the character before the caret with
// each key (TextEdit's, `FakeHost.context`) and one read as the Mac reads it (`FakeHost.readsWhatIsWanted`); "a field that
// tells nothing" is WeChat's (no text, no caret) and a terminal's (its text stays here: nothing read); a selection makes
// the field report nothing before the caret (as the Mac's `FieldReading.beforeCaret` does), even when a word comes before
// the selection; English input is the engine in its ASCII mode, the letters typed straight into the field.
@Suite(.serialized)
struct AtWordMagicKeyAcceptanceTests {
    typealias Base = TriggerPunctuationAcceptanceTests

    // MARK: - The keys and the words

    /// The magic keys pinyin types as themselves (no Chinese punctuation): the default @ and the other choosable symbols.
    static let plainTriggers = ["@"] + Base.otherTriggers
    /// The magic keys pinyin types as Chinese punctuation (! ！, $ ¥, ^ ……).
    static let punctuationTriggers = Base.punctuationTriggers
    /// Every choosable magic key.
    static let allTriggers = plainTriggers + punctuationTriggers
    /// Text already in the field (not typed through the input method), ending in a character a word goes on with.
    static let words = ["hello", "v2", "e.g.", "x_", "x-", "Bob"]
    /// Text already in the field ending where a magic key opens the list: nothing, a space, a newline, an ideographic space.
    static let starts = ["", "hello ", "hello\n", "你好\u{3000}"]
    /// Text already in the field ending in Chinese: a character, punctuation, quotes, an ellipsis, kana, the yen sign.
    static let chinese = ["你好", "好，", "“你好”", "好……", "すし", "价格¥"]

    static func mark(_ trigger: String) throws -> String { try #require(Base.punctuation[trigger]) }

    // MARK: - The rig

    /// The settings as loaded.
    final class World: @unchecked Sendable {
        var config: Config
        init(_ config: Config) { self.config = config }
    }

    /// How the field tells its text.
    enum Field: String, CaseIterable, Sendable, CustomTestStringConvertible {
        /// Everything with each key (TextEdit's): the character before the caret told.
        case readable
        /// What the session asks for with each key, as the Mac reads it (`FakeHost.readsWhatIsWanted`).
        case macReads
        /// Nothing of its text (WeChat's): the character before the caret unknown.
        case unreadable
        /// A terminal: its text stays here, nothing of it read.
        case terminal
        var testDescription: String { rawValue }

        /// Fields that report the character before the caret.
        static let telling: [Field] = [.readable, .macReads]
        /// Fields that tell nothing of it.
        static let silent: [Field] = [.unreadable, .terminal]
    }

    /// A text field with the focus, typed in as the user types; the app types what the session lets through.
    struct Rig {
        let host: FakeHost
        let field: Field
        let trigger: String

        /// `trigger` the magic key; `input` the input the field starts in (Chinese pinyin or English); `document` already in
        /// the field, the caret at its end or `selection` selected. Autocomplete off: nothing asked of any AI.
        init(_ field: Field, trigger: String, input: Language = .chinese, document: String = "", selection: Range<Int>? = nil) {
            var config = Config.default
            config.inputLanguages = [.chinese, .english]
            config.defaultInput = input
            config.autocomplete = false
            config.commandTrigger = trigger
            let world = World(config)
            var services = SessionServices(loadSettings: { world.config })
            let engine = Base.RimeIcePunctuationEngine()
            services.levelOne = { .engine(engine) }
            let host = FakeHost(services: services)
            host.app = "com.example.editor"
            host.terminal = field == .terminal
            host.tellsNoText = Field.silent.contains(field)
            host.readsWhatIsWanted = field == .macReads
            host.appTypesKeys = true
            host.document = document
            host.selection = selection
            host.focus()
            (self.host, self.field, self.trigger) = (host, field, trigger)
        }

        var document: String { host.document }
        /// The input the composer types in now.
        var input: Input { host.composer.input }
        /// The command list is open: the magic key held (not in the field), its rows showing.
        var listOpen: Bool { host.composer.draft == trigger && !(host.panel?.rows ?? []).isEmpty }
        /// Nothing pending: no draft, nothing composed, no rows.
        var idle: Bool { host.composer.draft.isEmpty && !host.composer.isComposing && (host.panel?.rows ?? []).isEmpty }
        var state: String {
            "document \(String(reflecting: document)), draft \(String(reflecting: host.composer.draft)), "
                + "rows \((host.panel?.rows ?? []).map(\.text)), selection \(String(reflecting: host.composer.selection?.text))"
        }

        @discardableResult
        func press(_ key: KeyEvent) -> Bool {
            switch field {
            case .readable: return host.press(key, with: host.context)
            case .macReads: return host.press(key)
            case .unreadable, .terminal:
                return host.press(key, with: FieldContext(read: [.secure], secure: false, beforeCaret: .unknown, text: nil))
            }
        }

        /// Types `text`, a key a character (" " the space bar, a magic-key symbol or @ with Shift).
        func type(_ text: String) {
            for character in text {
                let symbol = String(character)
                if character == " " {
                    press(FakeHost.space)
                } else if AtWordMagicKeyAcceptanceTests.allTriggers.contains(symbol) {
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
    }

    /// The input `rig` types in is `input` (the premise of a test).
    static func check(_ rig: Rig, types input: Language, sourceLocation: SourceLocation = #_sourceLocation) throws {
        try #require(rig.input == .language(input), "the field starts in \(input) input (\(rig.input))", sourceLocation: sourceLocation)
    }

    // MARK: 1. A word before the caret, as the field reports it: text, no list

    /// `hello` (or `v2`, `e.g.`, `x_`, `x-`, `Bob`) already in a field that reports it, then any magic key, in Chinese or
    /// English input: the key goes in as typed (`hello@`, `hello~`, `hello!`), no list, nothing pending.
    @Test(arguments: Field.telling, allTriggers)
    func aWordTheFieldReportsMakesTheMagicKeyText(field: Field, trigger: String) throws {
        for input in [Language.chinese, .english] {
            for word in Self.words {
                let rig = Rig(field, trigger: trigger, input: input, document: word)
                try Self.check(rig, types: input)
                rig.magicKey()
                #expect(rig.document == word + trigger && rig.idle, "\(field), \(input): \(word)\(trigger): \(rig.state)")
            }
        }
    }

    /// `Bob` already in the field, then the magic key and `example.com` typed in English: `Bob@example.com`, nothing else.
    @Test(arguments: Field.telling, allTriggers)
    func anEmailAddressAfterAWordAlreadyThereGoesInAsTyped(field: Field, trigger: String) throws {
        let rig = Rig(field, trigger: trigger, input: .english, document: "Bob")
        try Self.check(rig, types: .english)
        rig.magicKey()
        rig.type("example.com")
        #expect(rig.document == "Bob" + trigger + "example.com" && rig.idle, "\(field): \(rig.state)")
    }

    /// `nihao` then Return in Chinese input (the pinyin put in as typed: Latin the input method put in), then the magic
    /// key, in a field that reports what is before the caret: the field says `o`, so the key is text (`nihao@`, `nihao!`).
    @Test(arguments: Field.telling, allTriggers)
    func latinTheInputMethodPutInIsAWordWhereTheFieldReportsIt(field: Field, trigger: String) throws {
        let rig = Rig(field, trigger: trigger)
        try Self.check(rig, types: .chinese)
        rig.pinyin("nihao", pick: FakeHost.enter)
        try #require(rig.document == "nihao", "\(field): \(rig.state)")
        rig.magicKey()
        #expect(rig.document == "nihao" + trigger && rig.idle, "\(field) nihao\(trigger): \(rig.state)")
    }

    // MARK: 2. A sentence's start, a space, a newline: the list, as today

    /// An empty field, or a space, a newline or an ideographic space before the caret, in a field that reports it: any
    /// magic key opens the list (the field's text as it was), in Chinese and English input.
    @Test(arguments: Field.telling, allTriggers)
    func atTheStartAndAfterASpaceOrANewlineTheListOpens(field: Field, trigger: String) throws {
        for input in [Language.chinese, .english] {
            for document in Self.starts {
                let rig = Rig(field, trigger: trigger, input: input, document: document)
                try Self.check(rig, types: input)
                rig.magicKey()
                #expect(rig.listOpen && rig.document == document,
                        "\(field), \(input): \(String(reflecting: document)) then \(trigger): \(rig.state)")
            }
        }
    }

    // MARK: 3. A selection: the command works on it

    /// `world` selected in the field (after a space, and right after a word: `hello|world|`), then any magic key: the list
    /// opens on the selection, the field as it was. A word before the selection doesn't make the key text.
    @Test(arguments: Field.telling, allTriggers)
    func aSelectionIsWhatTheCommandWorksOn(field: Field, trigger: String) throws {
        for input in [Language.chinese, .english] {
            for (document, selected) in [("hello world", 6..<11), ("helloworld", 5..<10)] {
                let rig = Rig(field, trigger: trigger, input: input, document: document, selection: selected)
                try Self.check(rig, types: input)
                rig.magicKey()
                #expect(rig.listOpen && rig.document == document && rig.host.composer.selection?.text == "world",
                        "\(field), \(input): \(document) with world selected, then \(trigger): \(rig.state)")
            }
        }
    }

    // MARK: 4. After Chinese: ! $ ^ the punctuation, the other keys the list (unchanged)

    /// Chinese already in a field that reports it (你好, 好，, “你好”, 好……, すし, 价格¥), Chinese input: ! $ ^ are ！ ¥ ……
    /// (#244); @ ~ # % & * + open the list (`谢谢@张三` is a mention).
    @Test(arguments: Field.telling, allTriggers)
    func afterChineseThePunctuationOrTheList(field: Field, trigger: String) throws {
        for document in Self.chinese {
            let rig = Rig(field, trigger: trigger, document: document)
            try Self.check(rig, types: .chinese)
            rig.magicKey()
            if Self.punctuationTriggers.contains(trigger) {
                let mark = try Self.mark(trigger)
                #expect(rig.document == document + mark && rig.idle, "\(field): \(document)\(trigger): \(rig.state)")
            } else {
                #expect(rig.listOpen && rig.document == document, "\(field): \(document)\(trigger): \(rig.state)")
            }
        }
    }

    /// xiexie, Space (谢谢 put in by the input method), then the magic key, in a field that reports it: ! $ ^ the
    /// punctuation, the others the list.
    @Test(arguments: Field.telling, allTriggers)
    func afterChineseTypedThePunctuationOrTheList(field: Field, trigger: String) throws {
        let rig = Rig(field, trigger: trigger)
        rig.pinyin("xiexie")
        try #require(rig.document == "谢谢", "\(field): \(rig.state)")
        rig.magicKey()
        if Self.punctuationTriggers.contains(trigger) {
            let mark = try Self.mark(trigger)
            #expect(rig.document == "谢谢" + mark && rig.idle, "\(field) 谢谢\(trigger): \(rig.state)")
        } else {
            #expect(rig.listOpen && rig.document == "谢谢", "\(field) 谢谢\(trigger): \(rig.state)")
        }
    }

    // MARK: 5. A field that tells nothing: what the input method typed straight in

    /// A field that tells nothing of its text (WeChat's, a terminal), `hello` typed straight in (English input), or a
    /// digit (Chinese input, `3`), then any magic key: what was typed last counts, the key is text (`hello@`, `3!`).
    @Test(arguments: Field.silent, allTriggers)
    func whereTheFieldTellsNothingWhatWasTypedStraightInCounts(field: Field, trigger: String) throws {
        let english = Rig(field, trigger: trigger, input: .english)
        try Self.check(english, types: .english)
        english.type("hello")
        try #require(english.document == "hello", "\(field): \(english.state)")
        english.magicKey()
        #expect(english.document == "hello" + trigger && english.idle, "\(field), English: hello\(trigger): \(english.state)")

        let digit = Rig(field, trigger: trigger)
        try Self.check(digit, types: .chinese)
        digit.type("3")
        try #require(digit.document == "3", "\(field): \(digit.state)")
        digit.magicKey()
        #expect(digit.document == "3" + trigger && digit.idle, "\(field), Chinese: 3\(trigger): \(digit.state)")
    }

    /// A field that tells nothing, `hello` already in it (nothing typed through the input method): the character before
    /// the caret isn't known, the list opens, as today, in Chinese and English input.
    @Test(arguments: Field.silent, allTriggers)
    func whereTheFieldTellsNothingAndNothingWasTypedTheListOpens(field: Field, trigger: String) throws {
        for input in [Language.chinese, .english] {
            let rig = Rig(field, trigger: trigger, input: input, document: "hello")
            try Self.check(rig, types: input)
            rig.magicKey()
            #expect(rig.listOpen && rig.document == "hello", "\(field), \(input): hello\(trigger): \(rig.state)")
        }
    }

    /// #247 as it is, where the field tells nothing: after Chinese the input method put in (nihao, Space: 你好) ! $ ^
    /// are the punctuation and the other keys open the list; after Latin it put in (nihao, Return: the pinyin as typed)
    /// every magic key opens the list.
    @Test(arguments: Field.silent, allTriggers)
    func whereTheFieldTellsNothingOnlyChineseTheInputMethodPutInCounts(field: Field, trigger: String) throws {
        let chinese = Rig(field, trigger: trigger)
        chinese.pinyin("nihao")
        try #require(chinese.document == "你好", "\(field): \(chinese.state)")
        chinese.magicKey()
        if Self.punctuationTriggers.contains(trigger) {
            let mark = try Self.mark(trigger)
            #expect(chinese.document == "你好" + mark && chinese.idle, "\(field) 你好\(trigger): \(chinese.state)")
        } else {
            #expect(chinese.listOpen && chinese.document == "你好", "\(field) 你好\(trigger): \(chinese.state)")
        }

        let latin = Rig(field, trigger: trigger)
        latin.pinyin("nihao", pick: FakeHost.enter)
        try #require(latin.document == "nihao", "\(field): \(latin.state)")
        latin.magicKey()
        #expect(latin.listOpen && latin.document == "nihao", "\(field) nihao (put in as typed)\(trigger): \(latin.state)")
    }

    // MARK: 6. What the session reads of the field for the magic key

    /// A field whose text doesn't stay here, nothing typed in it yet, told no password field: the magic key, any of them,
    /// in Chinese or English input, asks for the character before the caret (`.beforeCaret`), whoever typed it.
    @Test(arguments: allTriggers)
    func theMagicKeyAsksForTheCharacterBeforeTheCaret(trigger: String) throws {
        for input in [Language.chinese, .english] {
            let rig = Rig(.readable, trigger: trigger, input: input)
            try Self.check(rig, types: input)
            rig.host.send(.passwordField(false, focus: rig.host.session.fieldSession))
            let wants = rig.host.session.fieldWants(for: Base.key(trigger), given: FieldContext(read: .secure))
            #expect(wants.contains(.beforeCaret), "\(input), \(trigger) with nothing typed: \(wants)")
        }
    }

    /// As the Mac reads a field for the magic key (only what the session asks): with `hello` before the caret the
    /// character there is read and the selection isn't (the key is text); in an empty field the character there is read,
    /// and then the selection (a command may work on it).
    @Test(arguments: allTriggers)
    func aWordBeforeTheCaretMeansTheSelectionIsNotRead(trigger: String) throws {
        for input in [Language.chinese, .english] {
            let word = Rig(.macReads, trigger: trigger, input: input, document: "hello")
            try Self.check(word, types: input)
            let afterWord = word.host.context(wantedFor: Base.key(trigger)).read
            #expect(afterWord.contains(.beforeCaret) && !afterWord.contains(.selection),
                    "\(input), hello\(trigger): read \(afterWord)")

            let empty = Rig(.macReads, trigger: trigger, input: input)
            let atStart = empty.host.context(wantedFor: Base.key(trigger)).read
            #expect(atStart.contains(.beforeCaret) && atStart.contains(.selection), "\(input), \(trigger) in an empty field: read \(atStart)")
        }
    }

    /// A terminal (its text stays here): the magic key reads neither the character before the caret nor the selection,
    /// as today.
    @Test(arguments: allTriggers)
    func aTerminalReadsNothingForTheMagicKey(trigger: String) throws {
        for input in [Language.chinese, .english] {
            let rig = Rig(.terminal, trigger: trigger, input: input)
            try Self.check(rig, types: input)
            let wants = rig.host.session.fieldWants(for: Base.key(trigger), given: FieldContext(read: .secure))
            #expect(!wants.contains(.beforeCaret) && !wants.contains(.selection), "\(input), \(trigger) in a terminal: \(wants)")
        }
    }
}
