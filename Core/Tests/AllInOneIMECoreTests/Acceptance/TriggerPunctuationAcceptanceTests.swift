import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// A magic key that is Chinese punctuation (owner, 2026-12-02). The acceptance tests, written from the owner's words by an
// author other than the implementation's (whose changes don't edit them).
//
// The owner's spec:
//   - When the magic key (`Config.commandTrigger`) is a symbol Chinese pinyin input types as Chinese punctuation, it
//     types that punctuation right AFTER Chinese text (the character before the caret a CJK character or Chinese
//     punctuation), NOT the command list.
//   - Which symbols: those the deployed rime-ice punctuator (`punctuator/half_shape`, what pinyin types with nothing
//     composed) types as something else than the ASCII symbol. Checked against rime-ice 2026.06.30's `default.yaml`, as the
//     Chinese pack deploys it: ! → ！, $ → ¥ (U+00A5; ￥ U+FFE5 is only among full_shape's choices), ^ → ……;
//     ~ @ # % & * + are typed as themselves, so they don't count and work as today.
//   - At a sentence's start (an empty field), after a space or after a newline it still opens the command list.
//   - After an ASCII letter or digit, `.`, `_` or `-` it stays plain text, as today (`Composer.continuesWord`): no list,
//     the key goes to the app as typed.
//   - Where the character before the caret is unknown (the app doesn't tell: a terminal, a field that tells nothing,
//     nothing known), it works as today: the list opens.
//   - The default @ works exactly as today: after Chinese it still opens the list ("谢谢@张三" is a mention).
//   - Typed while pinyin is composed, the symbol is the punctuation, as before.
//
// Two levels: the composer told the character before the caret (`Composer.characterBeforeCaret`), and a field's session
// (`FakeHost`) typed as the user types it, where the session reads the field. The stand-in engine punctuates as the
// deployed rime-ice does (the table above, and `,` → ，) and lets every other key through while idle; the app types what
// the session lets through. What the user sees is the field's text afterwards and whether the command list is open.
//
// Not covered here (the spec doesn't say): the magic key typed in English input after Chinese; other characters before
// the caret (é, an emoji, ASCII symbols other than `.` `_` `-`, U+2026 … or U+00A5 ¥ themselves).
//
// The owner's decision of 2026-12-03 (the magic key only at the start, MagicKeyAtStartAcceptanceTests) changed part of
// this: the list opens only with nothing before the caret on its line (a sentence's start, an empty field, after a
// newline, or where nothing is known); after a space, a word or a digit, and after Chinese, every magic key gives its own
// character, as where it isn't the magic key: in Chinese input ！ ¥ …… for ! $ ^ (`abc！`, `3！`, `你好 ！`), the symbol
// for the others (`谢谢@张三` is text now). The cases below say so where they changed.
@Suite(.serialized)
struct TriggerPunctuationAcceptanceTests {
    typealias Suite = TriggerPunctuationAcceptanceTests

    // MARK: - The symbols

    /// The magic keys pinyin types as Chinese punctuation, with what the deployed rime-ice types for each.
    static let punctuation: [String: String] = ["!": "！", "$": "¥", "^": "……"]
    /// Those magic keys, in the number row's order.
    static let punctuationTriggers = ["!", "$", "^"]
    /// The other magic keys: rime-ice types each as itself, so they work as today.
    static let otherTriggers = ["~", "#", "%", "&", "*", "+"]

    /// Characters a Chinese text ends with: CJK characters.
    static let chineseCharacters: [String] = ["好", "你", "中", "们", "字"]
    /// Chinese punctuation.
    static let chinesePunctuation: [String] = ["，", "。", "！", "？", "、", "；", "：", "）", "》", "」", "】"]
    /// ASCII characters a word goes on with (`Composer.continuesWord`).
    static let wordCharacters: [String] = ["a", "z", "Q", "0", "7", ".", "_", "-"]

    /// The key as the Mac's US layout hands it over: the symbol typed with Shift.
    static func key(_ symbol: String) -> KeyEvent {
        let codes: [String: UInt16] = ["~": 0x32, "!": 0x12, "@": 0x13, "#": 0x14, "$": 0x15, "%": 0x17, "^": 0x16,
                                       "&": 0x1A, "*": 0x1C, "+": 0x18]
        return KeyEvent(keyCode: codes[symbol] ?? 0, characters: symbol, charactersIgnoringModifiers: symbol,
                        modifiers: .shift)
    }

    // MARK: - The stand-in engine

    /// The deployed rime-ice's half-width punctuation for the keys here, and a tiny dictionary: letters compose, Space or
    /// a digit picks a candidate, a punctuation key puts in the first candidate then its mark, every other key goes to the
    /// app while idle.
    final class RimeIcePunctuationEngine: PinyinEngine {
        static let marks: [Character: String] = [",": "，", ".": "。", "?": "？", "!": "！", "$": "¥", "^": "……"]
        var dictionary = ["hao": ["好", "号"], "nihao": ["你好", "拟好"], "xiexie": ["谢谢", "写写"]]
        /// Every key librime would have been given, as its character (nil: not a printable one).
        private(set) var given: [Character?] = []
        private var input = ""
        private var ascii = false
        private var pending: String?

        private var words: [String] { input.isEmpty ? [] : dictionary[input] ?? [input] }

        func processKey(_ keycode: Int32, mask: Int32) -> Bool {
            if ascii || mask & RimeKey.releaseMask != 0 { return false }
            given.append((0x20...0x7E).contains(keycode) ? Character(Unicode.Scalar(UInt8(keycode))) : nil)
            let composing = !input.isEmpty
            switch keycode {
            case 0x61...0x7A:
                input.append(Character(Unicode.Scalar(UInt8(keycode))))
                return true
            case RimeKey.space where composing:
                emit(words[0])
                input = ""
                return true
            case 0x31...0x39 where composing:
                let index = Int(keycode - 0x31)
                if words.indices.contains(index) {
                    emit(words[index])
                    input = ""
                }
                return true
            case RimeKey.returnKey where composing:
                emit(input)
                input = ""
                return true
            case RimeKey.backSpace where composing:
                input.removeLast()
                return true
            case RimeKey.escape where composing:
                input = ""
                return true
            default:
                if (0x20...0x7E).contains(keycode), let mark = Self.marks[Character(Unicode.Scalar(UInt8(keycode)))] {
                    if composing { emit(words[0]) }
                    input = ""
                    emit(mark)
                    return true
                }
                return composing
            }
        }

        private func emit(_ text: String) { pending = (pending ?? "") + text }

        func takeCommit() -> String? {
            defer { pending = nil }
            return pending
        }

        func snapshot() -> EngineSnapshot {
            EngineSnapshot(isComposing: !input.isEmpty, preedit: input, cursor: input.count,
                           candidates: words.enumerated().map { EngineCandidate(label: String($0.offset + 1), text: $0.element) },
                           highlighted: 0, isAsciiMode: ascii)
        }

        func selectCandidate(onPage index: Int) -> Bool {
            guard words.indices.contains(index) else { return false }
            emit(words[index])
            input = ""
            return true
        }

        func deleteCandidate(onPage index: Int) -> Bool { false }
        func setRemovedCandidates(_ texts: [String]) {}

        func commitComposition() -> String? {
            guard !input.isEmpty else { return nil }
            emit(words[0])
            input = ""
            return takeCommit()
        }

        var rawInput: String { input }
        func clearComposition() { input = "" }
        func setAsciiMode(_ on: Bool) { ascii = on }
        var language: Language { .chinese }
        func selectSchema(_ id: String) -> Bool { true }
    }

    // MARK: - The composer, told the character before the caret

    /// Chinese pinyin input, nothing composed, `trigger` the magic key, `before` the character before the caret (nil:
    /// none, or not known).
    static func composer(trigger: String, before: Character?) -> (Composer, RimeIcePunctuationEngine) {
        let engine = RimeIcePunctuationEngine()
        let composer = Composer(engine: engine, actionKey: .enter)
        composer.inputLanguages = [.chinese, .english]
        composer.setInputMode(.chinese)
        composer.commands = Command.builtins
        composer.commandTrigger = trigger
        composer.characterBeforeCaret = { before }
        return (composer, engine)
    }

    /// What one key did in the composer.
    struct Outcome: CustomStringConvertible {
        let handled: Bool
        let typed: String
        let draft: String
        let listOpen: Bool

        init(_ response: Composer.Response, _ composer: Composer) {
            handled = response.handled
            typed = commits(response).joined()
            draft = composer.draft
            listOpen = !composer.draft.isEmpty && !composer.paletteMatches.isEmpty
        }

        var description: String {
            "handled \(handled), typed \(String(reflecting: typed)), draft \(String(reflecting: draft)), list \(listOpen)"
        }

        /// The magic key opened the command list: taken, held as the draft, nothing typed.
        func opensTheList(_ trigger: String) -> Bool { handled && draft == trigger && listOpen && typed.isEmpty }

        /// The magic key `trigger` gave its own character in Chinese pinyin input (owner, 2026-12-03): the Chinese
        /// punctuation pinyin types for ! $ ^, put in; any other symbol let through to the app as typed. No list.
        func typesItsCharacter(_ trigger: String) -> Bool {
            guard draft.isEmpty, !listOpen else { return false }
            if let mark = TriggerPunctuationAcceptanceTests.punctuation[trigger] { return typed == mark }
            return !handled && typed.isEmpty
        }
    }

    static func press(_ symbol: String, trigger: String, before: Character?) -> Outcome {
        let (composer, _) = composer(trigger: trigger, before: before)
        return Outcome(composer.handleKeyDown(key(symbol)), composer)
    }

    // MARK: 1. After a Chinese character: the punctuation, no list

    /// 你好 then the magic key: ！ ¥ …… go in, as pinyin types them; no command list.
    @Test(arguments: punctuationTriggers, chineseCharacters)
    func afterAChineseCharacterTheMagicKeyIsThePunctuation(trigger: String, before: String) throws {
        let character = try #require(before.first)
        let outcome = Self.press(trigger, trigger: trigger, before: character)
        let mark = try #require(Self.punctuation[trigger])
        #expect(outcome.typed == mark && outcome.draft.isEmpty && !outcome.listOpen,
                "\(before)\(trigger): \(outcome); expected \(mark) and no list")
    }

    // MARK: 2. After Chinese punctuation: the punctuation, no list

    /// 好， then the magic key: the punctuation again (好，！), no list.
    @Test(arguments: punctuationTriggers, chinesePunctuation)
    func afterChinesePunctuationTheMagicKeyIsThePunctuation(trigger: String, before: String) throws {
        let character = try #require(before.first)
        let outcome = Self.press(trigger, trigger: trigger, before: character)
        let mark = try #require(Self.punctuation[trigger])
        #expect(outcome.typed == mark && outcome.draft.isEmpty && !outcome.listOpen,
                "\(before)\(trigger): \(outcome); expected \(mark) and no list")
    }

    // MARK: 3. A sentence's start, after a newline: the list; after a space: the key's own character

    /// A newline before the caret: the magic key opens the command list, @ too.
    @Test(arguments: punctuationTriggers + ["@"])
    func afterANewlineTheListOpens(trigger: String) throws {
        let outcome = Self.press(trigger, trigger: trigger, before: "\n")
        #expect(outcome.opensTheList(trigger), "\"\\n\" then \(trigger): \(outcome)")
    }

    /// A space before the caret (an ideographic one too) is not the start (owner, 2026-12-03): the magic key gives its own
    /// character (！ ¥ …… for ! $ ^ in pinyin, @ as typed), no list.
    @Test(arguments: punctuationTriggers + ["@"], [" ", "\u{3000}"])
    func afterASpaceTheMagicKeyIsItsCharacter(trigger: String, before: String) throws {
        let character = try #require(before.first)
        let outcome = Self.press(trigger, trigger: trigger, before: character)
        #expect(outcome.typesItsCharacter(trigger), "\(String(reflecting: before)) then \(trigger): \(outcome)")
    }

    /// Nothing before the caret, or not known (5): the composer is told nil for either, and either opens the list, as
    /// today; @ too.
    @Test(arguments: punctuationTriggers + ["@"])
    func atASentencesStartOrWhereUnknownTheListOpens(trigger: String) {
        let outcome = Self.press(trigger, trigger: trigger, before: nil)
        #expect(outcome.opensTheList(trigger), "\(trigger) with nothing before: \(outcome)")
    }

    // MARK: 4. After an ASCII letter or digit: the key's own character

    /// Right after a word, the magic key gives its own character, no list (owner, 2026-12-03: where it isn't at the start,
    /// what pinyin types for the key: "abc！", "3¥", "a_……", "abc@"; #244 had kept ! $ ^ ASCII here).
    @Test(arguments: punctuationTriggers + ["@"], wordCharacters)
    func afterAnASCIIWordCharacterTheMagicKeyIsItsCharacter(trigger: String, before: String) throws {
        let character = try #require(before.first)
        let outcome = Self.press(trigger, trigger: trigger, before: character)
        #expect(outcome.typesItsCharacter(trigger), "\(before)\(trigger): \(outcome); expected its own character, no list")
    }

    // MARK: 6. The default @, and the magic keys rime-ice types as themselves: text after Chinese

    /// @ after Chinese text or Chinese punctuation is text now (owner, 2026-12-03: only the start opens the list;
    /// "谢谢@张三" goes in as typed): let through, no list.
    @Test(arguments: chineseCharacters + chinesePunctuation)
    func theDefaultAtAfterChineseIsText(before: String) throws {
        let character = try #require(before.first)
        let outcome = Self.press("@", trigger: "@", before: character)
        #expect(outcome.typesItsCharacter("@"), "\(before)@: \(outcome)")
    }

    /// ~ # % & * + aren't Chinese punctuation in the deployed rime-ice (each typed as itself): after Chinese, as the magic
    /// key, each is text now (owner, 2026-12-03), let through as typed.
    @Test(arguments: otherTriggers, ["好", "，"])
    func magicKeysPinyinTypesAsThemselvesAreTextAfterChinese(trigger: String, before: String) throws {
        let character = try #require(before.first)
        let outcome = Self.press(trigger, trigger: trigger, before: character)
        #expect(outcome.typesItsCharacter(trigger), "\(before)\(trigger): \(outcome)")
    }

    /// With @ the magic key, ! $ ^ after Chinese are the punctuation (they aren't the magic key at all).
    @Test(arguments: punctuationTriggers)
    func notTheMagicKeyTheSymbolIsThePunctuationAfterChinese(symbol: String) throws {
        let outcome = Self.press(symbol, trigger: "@", before: "好")
        let mark = try #require(Self.punctuation[symbol])
        #expect(outcome.typed == mark && outcome.draft.isEmpty && !outcome.listOpen, "好\(symbol) with @: \(outcome)")
    }

    // MARK: While pinyin is composed: the punctuation, as before

    /// nihao then the magic key: 你好 goes in, then the punctuation; no list.
    @Test(arguments: punctuationTriggers)
    func whilePinyinIsComposedTheMagicKeyIsThePunctuation(trigger: String) throws {
        for before in [nil, Character("好"), Character(" ")] {
            let (composer, _) = Self.composer(trigger: trigger, before: before)
            for letter in "nihao" { _ = composer.handleKeyDown(k(String(letter))) }
            #expect(composer.isComposing, "nihao isn't composed")
            let outcome = Outcome(composer.handleKeyDown(Self.key(trigger)), composer)
            let mark = try #require(Self.punctuation[trigger])
            #expect(outcome.typed == "你好" + mark && outcome.draft.isEmpty && !outcome.listOpen && !composer.isComposing,
                    "nihao\(trigger) (before: \(String(describing: before))): \(outcome)")
        }
    }

    /// The magic keys pinyin types as Chinese punctuation, as the deployed rime-ice has them: exactly ! $ ^.
    @Test func theMagicKeysThatArePunctuationAreExactlyThoseRimeIceTypesAsChinese() {
        #expect(Config.punctuationTriggers == Set(Self.punctuationTriggers.compactMap(\.first)),
                "\(Config.punctuationTriggers.sorted())")
        for symbol in Self.punctuationTriggers + Self.otherTriggers + ["@"] {
            #expect(Config.commandTriggers.contains(symbol), "\(symbol) can't be the magic key")
        }
    }

    // MARK: - Through a field's session

    /// The settings as loaded.
    final class World: @unchecked Sendable {
        var config: Config
        init(_ config: Config) { self.config = config }
    }

    /// How the field tells its text.
    enum Field: String, CaseIterable, Sendable, CustomTestStringConvertible {
        /// Everything with each key: the text before the caret (`FieldText.before`), the character there.
        case readable
        /// What the session asks for with each key, as the Mac reads it (`FakeHost.readsWhatIsWanted`).
        case macReads
        /// Nothing of its text (as WeChat's): the character before the caret unknown.
        case unreadable
        /// A terminal: tells nothing of its text either.
        case terminal
        var testDescription: String { rawValue }

        /// Fields that tell the character before the caret.
        static let telling: [Field] = [.readable, .macReads]
        /// Fields that don't.
        static let silent: [Field] = [.unreadable, .terminal]
    }

    /// A text field with the focus, Chinese pinyin input, typed in as the user types; the app types what the session lets
    /// through.
    struct Rig {
        let host: FakeHost
        let engine: RimeIcePunctuationEngine
        let field: Field
        let trigger: String

        /// `trigger` the magic key; `document` already in the field, the caret at its end. Autocomplete off: nothing asked
        /// of any AI.
        init(_ field: Field, trigger: String, document: String = "") {
            var config = Config.default
            config.inputLanguages = [.chinese, .english]
            config.defaultInput = .chinese
            config.autocomplete = false
            config.commandTrigger = trigger
            let world = World(config)
            var services = SessionServices(loadSettings: { world.config })
            let engine = RimeIcePunctuationEngine()
            services.levelOne = { .engine(engine) }
            let host = FakeHost(services: services)
            host.app = "com.example.editor"
            host.terminal = field == .terminal
            host.tellsNoText = field == .unreadable || field == .terminal
            host.readsWhatIsWanted = field == .macReads
            host.appTypesKeys = true
            host.document = document
            host.focus()
            (self.host, self.engine, self.field, self.trigger) = (host, engine, field, trigger)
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

        @discardableResult
        func press(_ key: KeyEvent) -> Bool {
            switch field {
            case .readable: return host.press(key, with: host.context)
            case .macReads: return host.press(key)
            case .unreadable, .terminal:
                return host.press(key, with: FieldContext(read: [.secure], secure: false, beforeCaret: .unknown, text: nil))
            }
        }

        /// Types `text`, a key a character (" " the space bar, a magic-key symbol with Shift).
        func type(_ text: String) {
            for character in text {
                let symbol = String(character)
                if character == " " {
                    press(FakeHost.space)
                } else if Suite.punctuationTriggers.contains(symbol) || Suite.otherTriggers.contains(symbol) || symbol == "@" {
                    press(Suite.key(symbol))
                } else {
                    press(KeyEvent(keyCode: 0, characters: symbol))
                }
            }
        }

        /// Pinyin `letters`, then Space: its first candidate goes in.
        func pinyin(_ letters: String) {
            type(letters)
            press(FakeHost.space)
        }
    }

    // MARK: 1. After Chinese: the punctuation, no list

    /// nihao, Space (你好 goes in), then the magic key: 你好！ 你好¥ 你好……, no list.
    @Test(arguments: Field.telling, punctuationTriggers)
    func sessionAfterChineseTypedTheMagicKeyIsThePunctuation(field: Field, trigger: String) throws {
        let rig = Rig(field, trigger: trigger)
        rig.pinyin("nihao")
        #expect(rig.document == "你好")
        rig.press(Self.key(trigger))
        let mark = try #require(Self.punctuation[trigger])
        #expect(rig.document == "你好" + mark && rig.idle, "\(field) 你好\(trigger): \(rig.state)")
    }

    /// 你好 already in the field (the app's own text, or typed before the input method saw anything), then the magic key:
    /// the punctuation, no list.
    @Test(arguments: Field.telling, punctuationTriggers)
    func sessionAfterChineseAlreadyThereTheMagicKeyIsThePunctuation(field: Field, trigger: String) throws {
        let rig = Rig(field, trigger: trigger, document: "你好")
        rig.press(Self.key(trigger))
        let mark = try #require(Self.punctuation[trigger])
        #expect(rig.document == "你好" + mark && rig.idle, "\(field) 你好\(trigger): \(rig.state)")
    }

    // MARK: 2. After Chinese punctuation: the punctuation, no list

    /// hao, Space, `,` (好，), then the magic key: 好，！, no list.
    @Test(arguments: Field.telling, punctuationTriggers)
    func sessionAfterChinesePunctuationTheMagicKeyIsThePunctuation(field: Field, trigger: String) throws {
        let rig = Rig(field, trigger: trigger)
        rig.pinyin("hao")
        rig.type(",")
        #expect(rig.document == "好，")
        rig.press(Self.key(trigger))
        let mark = try #require(Self.punctuation[trigger])
        #expect(rig.document == "好，" + mark && rig.idle, "\(field) 好，\(trigger): \(rig.state)")
    }

    /// The magic key twice after Chinese: 你好！！ (the first ！ is Chinese punctuation before the caret).
    @Test(arguments: Field.telling, punctuationTriggers)
    func sessionTheMagicKeyTwiceAfterChineseIsThePunctuationTwice(field: Field, trigger: String) throws {
        let rig = Rig(field, trigger: trigger)
        rig.pinyin("nihao")
        rig.press(Self.key(trigger))
        rig.press(Self.key(trigger))
        let mark = try #require(Self.punctuation[trigger])
        #expect(rig.document == "你好" + mark + mark && rig.idle, "\(field) 你好\(trigger)\(trigger): \(rig.state)")
    }

    // MARK: 3. A sentence's start, after a newline: the list; after a space: the key's own character

    /// An empty field: the magic key opens the command list (@ too), in every kind of field.
    @Test(arguments: Field.allCases, punctuationTriggers + ["@"])
    func sessionInAnEmptyFieldTheListOpens(field: Field, trigger: String) {
        let rig = Rig(field, trigger: trigger)
        rig.press(Self.key(trigger))
        #expect(rig.listOpen && rig.document.isEmpty, "\(field) \(trigger): \(rig.state)")
    }

    /// 你好, then a space, then the magic key: its own character (你好 ！, 你好 @), no list, in every kind of field (owner,
    /// 2026-12-03: a space is not the start; where the field tells nothing, the space typed is known).
    @Test(arguments: Field.allCases, punctuationTriggers + ["@"])
    func sessionAfterASpaceTheMagicKeyIsItsCharacter(field: Field, trigger: String) {
        let rig = Rig(field, trigger: trigger)
        rig.pinyin("nihao")
        rig.type(" ")
        #expect(rig.document == "你好 ")
        rig.press(Self.key(trigger))
        let typed = Self.punctuation[trigger] ?? trigger
        #expect(rig.document == "你好 " + typed && rig.idle, "\(field) 你好 \(trigger): \(rig.state)")
    }

    /// A space already in the field after Chinese: its own character (你好 ！, 你好 @), no list (owner, 2026-12-03).
    @Test(arguments: Field.telling, punctuationTriggers + ["@"])
    func sessionAfterASpaceAlreadyThereTheMagicKeyIsItsCharacter(field: Field, trigger: String) {
        let rig = Rig(field, trigger: trigger, document: "你好 ")
        rig.press(Self.key(trigger))
        let typed = Self.punctuation[trigger] ?? trigger
        #expect(rig.document == "你好 " + typed && rig.idle, "\(field) 你好 \(trigger): \(rig.state)")
    }

    /// A new line after Chinese: the list opens (@ too).
    @Test(arguments: Field.telling, punctuationTriggers + ["@"])
    func sessionAfterANewlineTheListOpens(field: Field, trigger: String) {
        let rig = Rig(field, trigger: trigger, document: "你好\n")
        rig.press(Self.key(trigger))
        #expect(rig.listOpen && rig.document == "你好\n", "\(field) 你好⏎\(trigger): \(rig.state)")
    }

    // MARK: 4. After an ASCII letter or digit: the key's own character

    /// A digit typed, then the magic key: its own character (3！ 3¥ 3……, 3@), no list, in every kind of field (owner,
    /// 2026-12-03: what pinyin types for the key away from the start; #244 kept ! $ ^ ASCII after a digit).
    @Test(arguments: Field.allCases, punctuationTriggers + ["@"])
    func sessionAfterADigitTypedTheMagicKeyIsItsCharacter(field: Field, trigger: String) {
        let rig = Rig(field, trigger: trigger)
        rig.type("3")
        rig.press(Self.key(trigger))
        let typed = Self.punctuation[trigger] ?? trigger
        #expect(rig.document == "3" + typed && rig.idle, "\(field) 3\(trigger): \(rig.state)")
    }

    /// An ASCII word already in a field that tells it ("abc", "v2", "a.b"), then a magic key that is Chinese punctuation:
    /// its own character in pinyin (abc！), no list (owner, 2026-12-03; #244 kept it ASCII here). (The field tells the
    /// character before the caret, as it does for 你好 already there: what is known before the caret decides, whoever typed
    /// it.)
    @Test(arguments: Field.telling, punctuationTriggers)
    func sessionAfterAnASCIIWordAlreadyThereTheMagicKeyIsItsCharacter(field: Field, trigger: String) throws {
        let mark = try #require(Self.punctuation[trigger])
        for word in ["abc", "v2", "a.b", "x_", "x-"] {
            let rig = Rig(field, trigger: trigger, document: word)
            rig.press(Self.key(trigger))
            #expect(rig.document == word + mark && rig.idle, "\(field) \(word)\(trigger): \(rig.state)")
        }
    }

    // MARK: 5. The character before the caret unknown: as today, the list

    /// 你好 in a field that tells nothing of its text (as WeChat's) or a terminal, nothing typed there yet: the magic key
    /// opens the list, as today (@ too).
    @Test(arguments: Field.silent, punctuationTriggers + ["@"])
    func sessionWhereTheFieldTellsNothingTheListOpens(field: Field, trigger: String) {
        let rig = Rig(field, trigger: trigger, document: "你好")
        rig.press(Self.key(trigger))
        #expect(rig.listOpen && rig.document == "你好", "\(field) 你好\(trigger): \(rig.state)")
    }

    // MARK: 6. The default @: text after Chinese

    /// xiexie, Space (谢谢), then @: text, 谢谢@ (owner, 2026-12-03: only the start opens the list); after Chinese
    /// punctuation too, and after Chinese already there.
    @Test(arguments: Field.telling)
    func sessionTheDefaultAtAfterChineseIsText(field: Field) {
        let typed = Rig(field, trigger: "@")
        typed.pinyin("xiexie")
        typed.press(Self.key("@"))
        #expect(typed.idle && typed.document == "谢谢@", "\(field) 谢谢@: \(typed.state)")

        let punctuated = Rig(field, trigger: "@")
        punctuated.pinyin("hao")
        punctuated.type(",")
        punctuated.press(Self.key("@"))
        #expect(punctuated.idle && punctuated.document == "好，@", "\(field) 好，@: \(punctuated.state)")

        let already = Rig(field, trigger: "@", document: "谢谢")
        already.press(Self.key("@"))
        #expect(already.idle && already.document == "谢谢@", "\(field) 谢谢@ (already there): \(already.state)")
    }

    /// ~ # % & * + as the magic key (rime-ice types each as itself): after Chinese, text (你好~), no list (owner,
    /// 2026-12-03).
    @Test(arguments: Field.telling, otherTriggers)
    func sessionMagicKeysPinyinTypesAsThemselvesAreTextAfterChinese(field: Field, trigger: String) {
        let rig = Rig(field, trigger: trigger)
        rig.pinyin("nihao")
        rig.press(Self.key(trigger))
        #expect(rig.idle && rig.document == "你好" + trigger, "\(field) 你好\(trigger): \(rig.state)")
    }

    // MARK: While pinyin is composed: the punctuation, as before

    /// nihao (composed), then the magic key: 你好 then the punctuation, no list, in every kind of field.
    @Test(arguments: Field.allCases, punctuationTriggers)
    func sessionWhilePinyinIsComposedTheMagicKeyIsThePunctuation(field: Field, trigger: String) throws {
        let rig = Rig(field, trigger: trigger)
        rig.type("nihao")
        #expect(rig.host.composer.isComposing)
        rig.press(Self.key(trigger))
        let mark = try #require(Self.punctuation[trigger])
        #expect(rig.document == "你好" + mark && rig.idle, "\(field) nihao\(trigger): \(rig.state)")
    }
}
