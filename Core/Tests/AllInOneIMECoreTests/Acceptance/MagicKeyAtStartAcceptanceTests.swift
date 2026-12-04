import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// The magic key only at the start (owner's decisions, 2026-12-03, 0.7.7; AGENTS.md rule 1): "只有开始能触发 magic key，
// 打字的时候都是还给原来字符" (only the start opens the command list; while typing, the key gives back its own character).
// The acceptance tests, written from the owner's words by an author other than the implementation's (whose changes don't
// edit them: AGENTS.md rule 11). They replace those written for the earlier wording ("the magic key after a word").
//
// The spec:
//   - One rule for every choosable magic key (`Config.commandTrigger`: the default @, and ~ ! # $ % ^ & * +).
//   - The command list opens ONLY when the caret is at the start: an empty field, or nothing before the caret on its line
//     (the field's start, or right after a newline).
//   - Anywhere else while typing (after a word, a digit, a space, punctuation, Chinese) the key gives its normal
//     character: in Chinese input the Chinese punctuation where it has one (! ！, $ ¥, ^ ……, as #244/#247), else the
//     symbol itself (`hello@`, `谢谢@`). A space before the caret is not the start (`hi @`).
//   - A selection in the field: the command works on it, as today.
//   - What is before the caret: what the field reports (`FieldContext.beforeCaret`); where it reports nothing, the input
//     method's own memory: the key typed straight in and the last text it put in (`LastTyped.character`,
//     `LastTyped.insertedCharacter`, #247). A candidate picked WITH THE MOUSE counts as text the input method put in,
//     exactly as one picked with Space or a digit (it cleared that memory, so the key opened the list). Where NOTHING is
//     known (a terminal after a click, a new field that tells nothing) the list keeps opening.
//   - Unchanged: password fields, secure input, the magic key inside a draft or a command's text, one @'s text.
//   - The session asks the field for the character before the caret for every magic key (`InputSession.fieldWants`),
//     where the field's text doesn't stay here (a terminal's is never read, as today).
//
// A field's session (`FakeHost`), typed as the user types; the stand-in engine punctuates as the deployed rime-ice does
// (`TriggerPunctuationAcceptanceTests.RimeIcePunctuationEngine`: ! ！, $ ¥, ^ ……, `,` ，; nihao 你好 拟好) and lets every
// other key through while idle; the app types what the session lets through. What the user sees: the field's text
// afterwards, whether the command list is open, and what a command works on.
//
// Assumptions where the spec leaves room:
//   - "Its normal character" is what the same key types where it isn't the magic key (another symbol is): checked side
//     by side (`theKeyTypesWhatItTypesWhereAnotherSymbolIsTheMagicKey`). So in Chinese input ! $ ^ are ！ ¥ …… after a
//     word or a digit too (`hello！`, `3！`), as pinyin types them there: the spec lists "after a word, a digit" among the
//     places the key is its Chinese punctuation (#244 had kept it ASCII there, `abc!`). English input types the symbol.
//   - "The field reports" is a field that tells the character before the caret with each key (TextEdit's,
//     `FakeHost.context`) or one read as the Mac reads it (`FakeHost.readsWhatIsWanted`); a selection makes it report
//     nothing before the caret, as the Mac's `FieldReading.beforeCaret` does. "A field that tells nothing" is #247's
//     kinds: WeChat's (no text, no caret), a terminal's (its text stays here), the same read as the Mac reads it, and one
//     that tells where its caret is but not what is before it. An ideographic space (U+3000) is a space: not the start.
//   - A click on a candidate's row as the Mac makes it: the button goes down, the panel picks then (`SessionEvent.pick`,
//     sent from `CandidateView.mouseDown`), the button comes up; the system tells when a button was last used
//     (`SessionServices.buttonUsedWithin`). A click in the field: the button down (`SessionEvent.pointerDown`) and up.
//   - "A new field" is another app's field taking the focus, with text of its own the input method never saw.
@Suite(.serialized)
struct MagicKeyAtStartAcceptanceTests {
    typealias Base = TriggerPunctuationAcceptanceTests

    // MARK: - The keys and the text before the caret

    /// The magic keys pinyin types as themselves (no Chinese punctuation): the default @ and the other choosable symbols.
    static let plainTriggers = ["@"] + Base.otherTriggers
    /// The magic keys pinyin types as Chinese punctuation (! ！, $ ¥, ^ ……).
    static let punctuationTriggers = Base.punctuationTriggers
    /// Every choosable magic key.
    static let allTriggers = plainTriggers + punctuationTriggers
    static let inputs: [Language] = [.chinese, .english]

    /// What `trigger` types away from the start in `input`: in Chinese input the Chinese punctuation pinyin types for it
    /// (! ！, $ ¥, ^ ……), else the symbol itself.
    static func character(_ trigger: String, in input: Language) -> String {
        input == .chinese ? Base.punctuation[trigger] ?? trigger : trigger
    }

    /// The caret at the start, already in the field: the field's text and where the caret is (nil: at its end). Empty;
    /// right after a newline (`hello⏎|`, `你好⏎|`); the field's start with text after it (`|hello`); a line's start within
    /// the text (`hello⏎|world`).
    static let starts: [(document: String, caret: Int?)] = [("", nil), ("hello\n", nil), ("你好\n", nil), ("hello", 0),
                                                             ("hello\nworld", 6)]
    /// Not the start, already in the field, the caret at its end: after a word, a digit, `.` `_`, a space (an ideographic
    /// one too), ASCII punctuation, Chinese (a character, punctuation, quotes, an ellipsis, kana, the yen sign), and the
    /// second line of a text.
    static let elsewhere = ["hello", "Bob", "v2", "3", "x_", "e.g.", "hi ", "你好 ", "你好\u{3000}", "hi,", "hi?", "(",
                            "你好", "好，", "“你好”", "好……", "すし", "价格¥", "hello\nworld"]

    // MARK: - The rig

    /// The settings as loaded, and when a mouse button was last used as the system tells it.
    final class World: @unchecked Sendable {
        var config: Config
        /// `ProcessInfo.systemUptime` when a mouse button last went down or up; nil: not since the field was made.
        var lastButton: TimeInterval?
        init(_ config: Config) { self.config = config }

        /// `SessionServices.buttonUsedWithin`, as the Mac's (`CGEventSource.secondsSinceLastEventType`) tells it.
        func buttonUsed(within seconds: TimeInterval) -> Bool {
            lastButton.map { ProcessInfo.processInfo.systemUptime - $0 < seconds } ?? false
        }

        /// A mouse button goes down or up, now.
        func button() { lastButton = ProcessInfo.processInfo.systemUptime }
    }

    /// How the field tells its text.
    enum Field: String, CaseIterable, Sendable, CustomTestStringConvertible {
        /// Everything with each key (TextEdit's): the character before the caret told.
        case readable
        /// What the session asks for with each key, as the Mac reads it (`FakeHost.readsWhatIsWanted`).
        case macReads
        /// Nothing of its text (WeChat's): the character before the caret unknown.
        case unreadable
        /// A terminal: its text stays here (`FieldInfo.textStaysHere`), no text, no caret.
        case terminal
        /// A terminal read as the Mac reads a field: what the session asks for.
        case terminalMacReads
        /// Where the caret is, but no text: the character before it unknown.
        case caretOnly
        var testDescription: String { rawValue }

        /// Fields that report the character before the caret.
        static let telling: [Field] = [.readable, .macReads]
        /// Fields that tell nothing of it.
        static let silent: [Field] = [.unreadable, .terminal, .terminalMacReads, .caretOnly]
        var isTerminal: Bool { self == .terminal || self == .terminalMacReads }
    }

    /// A text field with the focus, typed in as the user types; the app types what the session lets through.
    struct Rig {
        let host: FakeHost
        let world: World
        let field: Field
        let trigger: String

        /// `trigger` the magic key; `input` the input the field starts in (Chinese pinyin or English); `document` already
        /// in the field, the caret at `caret` (nil: its end) or `selection` selected; `secure`: secure input on in the
        /// field's app. Autocomplete off: nothing asked of any AI.
        init(_ field: Field, trigger: String, input: Language = .chinese, document: String = "", caret: Int? = nil,
             selection: Range<Int>? = nil, secure: Bool = false) {
            var config = Config.default
            config.inputLanguages = [.chinese, .english]
            config.defaultInput = input
            config.autocomplete = false
            config.commandTrigger = trigger
            let world = World(config)
            var services = SessionServices(loadSettings: { world.config })
            let engine = Base.RimeIcePunctuationEngine()
            services.levelOne = { .engine(engine) }
            services.buttonUsedWithin = { world.buttonUsed(within: $0) }
            services.pointerUsedWithin = { world.buttonUsed(within: $0) }
            let host = FakeHost(services: services)
            host.app = "com.example.editor"
            host.terminal = field.isTerminal
            host.tellsNoText = Field.silent.contains(field)
            host.readsWhatIsWanted = field == .macReads || field == .terminalMacReads
            host.appTypesKeys = true
            host.secure = secure
            host.document = document
            host.caretOffset = caret
            host.selection = selection
            host.focus()
            (self.host, self.world, self.field, self.trigger) = (host, world, field, trigger)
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

        /// What the field tells with a key, as this kind of field does.
        var told: FieldContext {
            switch field {
            case .readable, .macReads: return host.context
            case .terminal, .terminalMacReads, .unreadable:
                return FieldContext(read: [.secure], secure: host.secure, beforeCaret: .unknown, text: nil)
            case .caretOnly:
                return FieldContext(read: [.secure, .selectedRange, .beforeCaret], secure: host.secure,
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
                } else if MagicKeyAtStartAcceptanceTests.allTriggers.contains(symbol) {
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

        /// A click on the panel's row showing `text`, as the Mac makes it: the button goes down, the panel picks the row
        /// then (`CandidateView.mouseDown`), the button comes up.
        func clickRow(showing text: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
            let rows = host.panel?.rows ?? []
            let row = try #require(rows.firstIndex { $0.text == text }, "no row \(text): \(rows.map(\.text))",
                                   sourceLocation: sourceLocation)
            world.button()
            host.send(.pick(row))
            world.button()
        }

        /// A click in the field (the caret may be anywhere now): the button down, which the session hears of
        /// (`SessionEvent.pointerDown`), and up.
        func clickInTheField() {
            world.button()
            host.send(.pointerDown)
            world.button()
        }

        /// Another app's field takes the focus, with text of its own (`own`) the input method never saw.
        func newField(_ own: String) {
            host.send(.blur)
            host.app = "com.example.other"
            host.document = own
            host.caretOffset = nil
            host.focus()
        }
    }

    /// The input `rig` types in is `input` (the premise of a test).
    static func check(_ rig: Rig, types input: Language, sourceLocation: SourceLocation = #_sourceLocation) throws {
        try #require(rig.input == .language(input), "the field starts in \(input) input (\(rig.input))", sourceLocation: sourceLocation)
    }

    // MARK: 1. At the start: the list opens

    /// An empty field, the caret right after a newline (`hello⏎|`, `你好⏎|`), at the start of a field with text (`|hello`)
    /// or of a line within it (`hello⏎|world`), in a field that reports it: any magic key opens the list, the field's
    /// text as it was, in Chinese and English input.
    @Test(arguments: Field.telling, allTriggers)
    func atTheStartTheListOpens(field: Field, trigger: String) throws {
        for input in Self.inputs {
            for start in Self.starts {
                let rig = Rig(field, trigger: trigger, input: input, document: start.document, caret: start.caret)
                try Self.check(rig, types: input)
                rig.magicKey()
                #expect(rig.listOpen && rig.document == start.document,
                        "\(field), \(input): \(String(reflecting: start.document)) caret \(String(describing: start.caret)), then \(trigger): \(rig.state)")
            }
        }
    }

    /// A newline typed straight in (Return, English input: `hello⏎`), then the magic key: the start of a line, the list
    /// opens.
    @Test(arguments: Field.allCases, allTriggers)
    func afterReturnTypedTheListOpens(field: Field, trigger: String) throws {
        let rig = Rig(field, trigger: trigger, input: .english)
        try Self.check(rig, types: .english)
        rig.type("hello")
        rig.press(FakeHost.enter)
        rig.host.document += "\n"  // the app's new line (a key that types no printable text isn't typed by `FakeHost`)
        rig.magicKey()
        #expect(rig.listOpen && rig.document == "hello\n", "\(field): hello⏎\(trigger): \(rig.state)")
    }

    // MARK: 2. Anywhere else, as the field reports it: the key's own character

    /// Text already in a field that reports it, the caret not at a line's start (a word, a digit, a space, punctuation,
    /// Chinese; `elsewhere`), then any magic key: the key's own character goes in (Chinese input: ！ ¥ …… for ! $ ^, the
    /// symbol for the others; English input: the symbol), no list, nothing pending.
    @Test(arguments: Field.telling, allTriggers)
    func elsewhereTheKeyTypesItsOwnCharacter(field: Field, trigger: String) throws {
        for input in Self.inputs {
            for document in Self.elsewhere {
                let rig = Rig(field, trigger: trigger, input: input, document: document)
                try Self.check(rig, types: input)
                rig.magicKey()
                let typed = Self.character(trigger, in: input)
                #expect(rig.document == document + typed && rig.idle,
                        "\(field), \(input): \(String(reflecting: document)) then \(trigger), \(String(reflecting: typed)) wanted: \(rig.state)")
            }
        }
    }

    /// "还给原来字符", side by side in a field that reports what is before the caret: away from the start the magic key
    /// types exactly what the same key types where another symbol is the magic key, in Chinese and English input.
    @Test(arguments: allTriggers)
    func theKeyTypesWhatItTypesWhereAnotherSymbolIsTheMagicKey(trigger: String) throws {
        let other = trigger == "~" ? "@" : "~"
        for input in Self.inputs {
            for document in Self.elsewhere {
                let plain = Rig(.readable, trigger: other, input: input, document: document)
                plain.press(Base.key(trigger))
                let magic = Rig(.readable, trigger: trigger, input: input, document: document)
                magic.magicKey()
                #expect(plain.idle && plain.document == document + Self.character(trigger, in: input),
                        "the premise, \(input): \(String(reflecting: document)) then \(trigger), \(other) the magic key: \(plain.state)")
                #expect(magic.document == plain.document && magic.idle,
                        "\(input): \(String(reflecting: document)) then \(trigger) as the magic key: \(magic.state); not the magic key: \(plain.state)")
            }
        }
    }

    /// Typed in a field that reports it, then the magic key: after a word (`hello@`, English input), after a space
    /// (`hi @`), after Chinese picked with Space (`谢谢@`, `谢谢！`), after a space typed after it (`你好 @`, `你好 ！`),
    /// after pinyin put in as typed with Return (`nihao@`, `nihao！`): the key's own character, no list.
    @Test(arguments: Field.telling, allTriggers)
    func typedBeforeTheCaretTheKeyTypesItsOwnCharacter(field: Field, trigger: String) throws {
        let chinese = Self.character(trigger, in: .chinese)
        for (words, input) in [("hello", Language.english), ("hi ", .english)] {
            let rig = Rig(field, trigger: trigger, input: input)
            try Self.check(rig, types: input)
            rig.type(words)
            try #require(rig.document == words, "\(field): \(rig.state)")
            rig.magicKey()
            #expect(rig.document == words + trigger && rig.idle, "\(field), \(input): \(words)\(trigger): \(rig.state)")
        }

        let picked = Rig(field, trigger: trigger)
        try Self.check(picked, types: .chinese)
        picked.pinyin("xiexie")
        try #require(picked.document == "谢谢", "\(field): \(picked.state)")
        picked.magicKey()
        #expect(picked.document == "谢谢" + chinese && picked.idle, "\(field): 谢谢\(trigger): \(picked.state)")

        let spaced = Rig(field, trigger: trigger)
        spaced.pinyin("nihao")
        spaced.type(" ")
        try #require(spaced.document == "你好 ", "\(field): \(spaced.state)")
        spaced.magicKey()
        #expect(spaced.document == "你好 " + chinese && spaced.idle, "\(field): 你好 \(trigger): \(spaced.state)")

        let asTyped = Rig(field, trigger: trigger)
        asTyped.pinyin("nihao", pick: FakeHost.enter)
        try #require(asTyped.document == "nihao", "\(field): \(asTyped.state)")
        asTyped.magicKey()
        #expect(asTyped.document == "nihao" + chinese && asTyped.idle, "\(field): nihao\(trigger): \(asTyped.state)")
    }

    /// The magic key twice after Chinese in a field that reports it: both its own character (`你好！！`, `你好@@`).
    @Test(arguments: Field.telling, allTriggers)
    func theKeyTwiceAfterChineseIsItsCharacterTwice(field: Field, trigger: String) {
        let rig = Rig(field, trigger: trigger)
        rig.pinyin("nihao")
        rig.magicKey()
        rig.magicKey()
        let typed = Self.character(trigger, in: .chinese)
        #expect(rig.document == "你好" + typed + typed && rig.idle, "\(field): 你好\(trigger)\(trigger): \(rig.state)")
    }

    /// `Bob` already in the field, then the magic key and `example.com` typed in English: `Bob@example.com`, nothing else.
    @Test(arguments: Field.telling, allTriggers)
    func anAddressGoesInAsTyped(field: Field, trigger: String) throws {
        let rig = Rig(field, trigger: trigger, input: .english, document: "Bob")
        try Self.check(rig, types: .english)
        rig.magicKey()
        rig.type("example.com")
        #expect(rig.document == "Bob" + trigger + "example.com" && rig.idle, "\(field): \(rig.state)")
    }

    // MARK: 3. A selection: the command works on it, as today

    /// `world` selected in the field (after a space, right after a word, and on a line of its own), then any magic key: the
    /// list opens on the selection, the field as it was, in Chinese and English input.
    @Test(arguments: Field.telling, allTriggers)
    func aSelectionIsWhatTheCommandWorksOn(field: Field, trigger: String) throws {
        for input in Self.inputs {
            for (document, selected) in [("hello world", 6..<11), ("helloworld", 5..<10), ("hello\nworld", 6..<11)] {
                let rig = Rig(field, trigger: trigger, input: input, document: document, selection: selected)
                try Self.check(rig, types: input)
                rig.magicKey()
                #expect(rig.listOpen && rig.document == document && rig.host.composer.selection?.text == "world",
                        "\(field), \(input): \(String(reflecting: document)) with world selected, then \(trigger): \(rig.state)")
            }
        }
    }

    // MARK: 4. A field that tells nothing: what the input method knows

    /// Where the field tells nothing of its text: typed straight in, then any magic key: `hello` (English input) →
    /// `hello@`, `hi ` → `hi @`, a digit (Chinese input) → `3！` / `3@`, a space after 你好 → `你好 ！` / `你好 @`.
    @Test(arguments: Field.silent, allTriggers)
    func whereTheFieldTellsNothingWhatWasTypedStraightInCounts(field: Field, trigger: String) throws {
        for words in ["hello", "hi "] {
            let rig = Rig(field, trigger: trigger, input: .english)
            try Self.check(rig, types: .english)
            rig.type(words)
            try #require(rig.document == words, "\(field): \(rig.state)")
            rig.magicKey()
            #expect(rig.document == words + trigger && rig.idle, "\(field), English: \(words)\(trigger): \(rig.state)")
        }

        let chinese = Self.character(trigger, in: .chinese)
        let digit = Rig(field, trigger: trigger)
        try Self.check(digit, types: .chinese)
        digit.type("3")
        try #require(digit.document == "3", "\(field): \(digit.state)")
        digit.magicKey()
        #expect(digit.document == "3" + chinese && digit.idle, "\(field), Chinese: 3\(trigger): \(digit.state)")

        let spaced = Rig(field, trigger: trigger)
        spaced.pinyin("nihao")
        spaced.type(" ")
        try #require(spaced.document == "你好 ", "\(field): \(spaced.state)")
        spaced.magicKey()
        #expect(spaced.document == "你好 " + chinese && spaced.idle, "\(field), Chinese: 你好 \(trigger): \(spaced.state)")
    }

    /// Where the field tells nothing of its text: what the input method put in last, then any magic key: Chinese picked
    /// with Space (你好), with a digit (拟好), pinyin put in as typed with Return (nihao), Chinese punctuation (，, 好，):
    /// the key's own character after it (`你好！`, `你好@`, `nihao！`, `，@`), no list.
    @Test(arguments: Field.silent, allTriggers)
    func whereTheFieldTellsNothingWhatTheInputMethodPutInCounts(field: Field, trigger: String) throws {
        let typed = Self.character(trigger, in: .chinese)
        let picks: [(letters: String, pick: KeyEvent, put: String)] = [
            ("nihao", FakeHost.space, "你好"), ("nihao", KeyEvent(keyCode: 0x13, characters: "2"), "拟好"),
            ("nihao", FakeHost.enter, "nihao"),
        ]
        for (letters, pick, put) in picks {
            let rig = Rig(field, trigger: trigger)
            try Self.check(rig, types: .chinese)
            rig.pinyin(letters, pick: pick)
            try #require(rig.document == put, "\(field): \(rig.state)")
            rig.magicKey()
            #expect(rig.document == put + typed && rig.idle, "\(field): \(put) put in, then \(trigger): \(rig.state)")
        }

        for (before, put) in [("", "，"), ("hao", "好，")] {
            let rig = Rig(field, trigger: trigger)
            if !before.isEmpty { rig.pinyin(before) }
            rig.type(",")
            try #require(rig.document == put, "\(field): \(rig.state)")
            rig.magicKey()
            #expect(rig.document == put + typed && rig.idle, "\(field): \(put) put in, then \(trigger): \(rig.state)")
        }
    }

    /// Where the field tells nothing of its text: nihao, then a candidate picked WITH THE MOUSE (拟好, then 你好 in another
    /// field), then any magic key: the key's own character after it (`拟好！`, `拟好@`), exactly as after the same
    /// candidate picked with a digit or Space; no list.
    @Test(arguments: Field.silent, allTriggers)
    func aCandidatePickedWithTheMouseCountsAsOnePickedWithAKey(field: Field, trigger: String) throws {
        let typed = Self.character(trigger, in: .chinese)
        for (word, key) in [("拟好", KeyEvent(keyCode: 0x13, characters: "2")), ("你好", FakeHost.space)] {
            let byKey = Rig(field, trigger: trigger)
            byKey.pinyin("nihao", pick: key)
            try #require(byKey.document == word, "\(field): \(byKey.state)")
            byKey.magicKey()

            let clicked = Rig(field, trigger: trigger)
            try Self.check(clicked, types: .chinese)
            clicked.type("nihao")
            try clicked.clickRow(showing: word)
            try #require(clicked.document == word && clicked.idle, "\(field): \(word) clicked: \(clicked.state)")
            clicked.magicKey()
            #expect(clicked.document == word + typed && clicked.idle, "\(field): \(word) clicked, then \(trigger): \(clicked.state)")
            #expect(clicked.document == byKey.document, "\(field): clicked \(clicked.state); picked with a key \(byKey.state)")
        }
    }

    /// Where the field tells nothing of its text and nothing is known of what is before the caret, the list opens, as
    /// today: text already there that the input method never saw (`hello`, `你好`, Chinese and English input); `hello`
    /// typed, then a click in the field (a terminal after a click); 你好 put in, then a click; `hello` typed, then another
    /// app's field (a new field, its own `你好` there).
    @Test(arguments: Field.silent, allTriggers)
    func whereNothingIsKnownTheListOpens(field: Field, trigger: String) throws {
        for input in Self.inputs {
            for document in ["hello", "你好"] {
                let rig = Rig(field, trigger: trigger, input: input, document: document)
                try Self.check(rig, types: input)
                rig.magicKey()
                #expect(rig.listOpen && rig.document == document, "\(field), \(input): \(document) there, then \(trigger): \(rig.state)")
            }
        }

        let typedThenClick = Rig(field, trigger: trigger, input: .english)
        typedThenClick.type("hello")
        typedThenClick.clickInTheField()
        typedThenClick.magicKey()
        #expect(typedThenClick.listOpen && typedThenClick.document == "hello",
                "\(field): hello, a click, then \(trigger): \(typedThenClick.state)")

        let putThenClick = Rig(field, trigger: trigger)
        putThenClick.pinyin("nihao")
        putThenClick.clickInTheField()
        try Self.check(putThenClick, types: .chinese)
        putThenClick.magicKey()
        #expect(putThenClick.listOpen && putThenClick.document == "你好",
                "\(field): 你好, a click, then \(trigger): \(putThenClick.state)")

        let newField = Rig(field, trigger: trigger, input: .english)
        newField.type("hello")
        newField.newField("你好")
        newField.magicKey()
        #expect(newField.listOpen && newField.document == "你好", "\(field): hello, then a new field, then \(trigger): \(newField.state)")
    }

    // MARK: 5. Unchanged: secure input

    /// Secure input on in the field's app, at the start: the key goes in as typed (no list, nothing composed), as today.
    @Test(arguments: allTriggers)
    func underSecureInputTheKeyGoesInAsTyped(trigger: String) throws {
        for input in Self.inputs {
            let rig = Rig(.readable, trigger: trigger, input: input, secure: true)
            rig.magicKey()
            #expect(rig.document == trigger && rig.idle, "\(input): \(trigger) under secure input: \(rig.state)")
        }
    }

    // MARK: 6. What the session reads of the field for the magic key

    /// A field whose text doesn't stay here, told no password field: the magic key, any of them, in Chinese or English
    /// input, asks for the character before the caret (`.beforeCaret`), whatever came before: nothing typed yet, a key
    /// typed straight in, text the input method put in.
    @Test(arguments: allTriggers)
    func theMagicKeyAsksForTheCharacterBeforeTheCaret(trigger: String) throws {
        for input in Self.inputs {
            let rig = Rig(.readable, trigger: trigger, input: input)
            try Self.check(rig, types: input)
            rig.host.send(.passwordField(false, focus: rig.host.session.fieldSession))
            func wants(_ what: String) {
                let wants = rig.host.session.fieldWants(for: Base.key(trigger), given: FieldContext(read: .secure))
                #expect(wants.contains(.beforeCaret), "\(input), \(trigger) \(what): \(wants)")
            }
            wants("with nothing typed")
            rig.type("3")
            wants("after 3 typed")
            if input == .chinese {
                rig.pinyin("nihao")
                wants("after 你好 put in")
            } else {
                rig.press(FakeHost.enter)
                wants("after Return")
            }
        }
    }

    /// A terminal (its text stays here): the magic key reads neither the character before the caret nor the selection,
    /// as today.
    @Test(arguments: allTriggers)
    func aTerminalReadsNothingForTheMagicKey(trigger: String) throws {
        for input in Self.inputs {
            let rig = Rig(.terminal, trigger: trigger, input: input)
            try Self.check(rig, types: input)
            let wants = rig.host.session.fieldWants(for: Base.key(trigger), given: FieldContext(read: .secure))
            #expect(!wants.contains(.beforeCaret) && !wants.contains(.selection), "\(input), \(trigger) in a terminal: \(wants)")
        }
    }
}
