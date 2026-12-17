import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// What the session remembers of the last character typed follows backspace (0.7.9, SPEC "Addendum", R7 a to f). The
// acceptance tests, written from the spec by an author other than the implementation's (AGENTS.md rule 11).
//
// The spec (R7):
//   a. ⌫ alone (no modifier but Caps Lock), passed on to the app, takes the last character typed straight in out of the
//      memory; the one typed before it is then the last typed ("a b ⌫" remembers "a"). Nothing typed left to take:
//      nothing is known. The memory keeps the newest 64 characters typed.
//   b. ⌥⌫, ⌘⌫, ⇧⌫, forward delete, arrows, Return, shortcuts: nothing is known after them, as before.
//   c. A ⌫ the input method takes itself and puts nothing in for (it edits pinyin) leaves the memory as it was.
//   d. The magic key's character before the caret: where the field tells a character a ⌫ took out since the last one
//      typed, and it is not the one the memory now ends with, the memory's last character decides (none: the list
//      opens). Any other character the field tells decides, as before. A mouse click since makes the memory unknown.
//   e. A field that still tells the caret before the ⌫: "1 ⌫ @" opens; "1 2 ⌫ @" is "@" after "1"; "1 2 ⌫ ⌫ @" opens
//      (and, measured, "1 2 3 ⌫ @" does not open). A field that tells the truth: "a b ⌫ @" and "a a ⌫ @" are "@" after
//      "a"; a field that tells nothing before the caret: the list opens.
//   f. Digit punctuation follows the same memory: after "1 2 ⌫" the last digit remembered is "1"; after "1 a ⌫" it is "1".
//
// The rig is MagicKeyAtStartAcceptanceTests' (a field's session, `FakeHost`, the app typing what the session lets
// through; the stand-in rime-ice engine). The app's ⌫ is the field's (`Field` below): `FakeHost` types no ⌫ itself.
//
// Assumptions where the spec leaves room:
//   - "A field that still tells the caret before the ⌫" (Microsoft Teams's web view): two kinds, both tested. `stale`
//     tells the text as it was before every ⌫ until a character is typed (then it has caught up); `lagging` is one ⌫
//     behind (each ⌫ shows once the next ⌫ comes or a character is typed). "A field that tells the truth": `truthful`,
//     each ⌫ shows at once. Each kind is read with each key (TextEdit's way) and as the Mac reads it.
//   - "Opens": the command list is open, the magic key held. "'@' after x": no list, the key's own character went in,
//     nothing pending (in English input the symbol itself; every choosable magic key is tried).
//   - "The field tells nothing before the caret" (e, last case) is the field telling nothing there: the caret at the
//     start (`FieldContext.BeforeCaret.nothing`).
//   - Where the field tells nothing of its text (WeChat's, a terminal), R7 a to c show through the memory alone: what
//     the magic key and digit punctuation do there is what `LastTyped` remembers.
//   - R7 d, clarified 2026-12-17: where a mouse button or a drag may have moved the caret since the ⌫
//     (`caretMayHaveMoved`), the field decides, the characters ⌫ took out not held against it. "A click" is tried two
//     ways: as the Mac makes one in the field (the system tells a button used, and the session hears
//     `SessionEvent.pointerDown`), and as the system alone tells it (`SessionServices.pointerUsedWithin` /
//     `buttonUsedWithin`: a click or drag the session wasn't told of as an event).
@Suite(.serialized)
struct WebViewApps079BackspaceAcceptanceTests {
    typealias Magic = MagicKeyAtStartAcceptanceTests
    typealias Base = TriggerPunctuationAcceptanceTests

    static let backspace = KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}")
    static let capsLockBackspace = KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}", modifiers: .capsLock)

    /// What ⌫ the field shows, and when.
    enum Shows: String, CaseIterable, Sendable, CustomTestStringConvertible {
        /// Each ⌫ at once.
        case truthful
        /// No ⌫ until a character is typed: the caret where it was before them.
        case stale
        /// One ⌫ behind: a ⌫ shows once the next one comes, or a character is typed.
        case lagging
        var testDescription: String { rawValue }
        static let behind: [Shows] = [.stale, .lagging]
    }

    /// How the field is read: with each key, or as the Mac reads it (what the session asks for).
    static let reads: [Magic.Field] = [.readable, .macReads]

    /// A field that tells its text, typed in as the user types; its ⌫ shown as `shows` says.
    final class Typist {
        let rig: Magic.Rig
        let shows: Shows
        /// ⌫s the app took that the field doesn't tell yet.
        private var unshown = 0

        init(_ field: Magic.Field, _ shows: Shows, trigger: String = "@", input: Language = .english) {
            rig = Magic.Rig(field, trigger: trigger, input: input)
            self.shows = shows
        }

        var host: FakeHost { rig.host }

        /// The field catches up with every ⌫ the app took.
        private func catchUp() {
            for _ in 0..<unshown where !host.document.isEmpty { host.document.removeLast() }
            unshown = 0
        }

        /// Characters typed straight in, each a key.
        func type(_ text: String) {
            for character in text {
                catchUp()
                rig.type(String(character))
            }
        }

        /// ⌫ alone, which the session lets through to the app.
        func backspace(_ key: KeyEvent = WebViewApps079BackspaceAcceptanceTests.backspace) {
            if shows == .lagging { catchUp() }
            rig.press(key)
            unshown += 1
            if shows == .truthful { catchUp() }
        }

        func magicKey() { rig.magicKey() }
        var listOpen: Bool { rig.listOpen }
        var state: String { rig.state }
        /// No list, nothing pending, the field's text ends with `character`.
        func typedItsOwn(_ character: String) -> Bool { !rig.listOpen && rig.idle && host.document.hasSuffix(character) }
    }

    /// `keys` typed into a fresh field: a character is typed, "⌫" is ⌫ alone.
    static func run(_ keys: [String], in typist: Typist) {
        for key in keys {
            if key == "⌫" { typist.backspace() } else { typist.type(key) }
        }
    }

    /// `keys` pressed in `rig`: "⌫" is ⌫ alone, anything else typed.
    static func press(_ keys: [String], in rig: Magic.Rig) {
        for key in keys {
            if key == "⌫" { rig.press(backspace) } else { rig.type(key) }
        }
    }

    // MARK: - R7 e: the examples, a field that still tells the caret before the ⌫

    /// "1 ⌫ @" and "1 2 ⌫ ⌫ @" open the list; "1 2 ⌫ @" and "1 2 3 ⌫ @" are the key's own character after the digit.
    @Test(arguments: reads, Shows.behind)
    func behindTheBackspaceTheMemoryDecides(field: Magic.Field, shows: Shows) {
        for trigger in Magic.allTriggers {
            for (keys, opens) in [(["1", "⌫"], true), (["1", "2", "⌫", "⌫"], true), (["1", "2", "⌫"], false),
                                  (["1", "2", "3", "⌫"], false)] {
                let typist = Typist(field, shows, trigger: trigger)
                Self.run(keys, in: typist)
                typist.magicKey()
                let said = "\(field), \(shows): \(keys.joined(separator: " ")) \(trigger): \(typist.state)"
                if opens {
                    #expect(typist.listOpen, "\(said)")
                } else {
                    #expect(typist.typedItsOwn(trigger), "\(said)")
                }
            }
        }
    }

    /// The same in Chinese input with @ (digits go straight to the app there too): "1 ⌫ @" opens, "1 2 ⌫ @" is "12@" as
    /// the field shows it, with the list closed.
    @Test(arguments: reads, Shows.behind)
    func behindTheBackspaceInChineseInput(field: Magic.Field, shows: Shows) throws {
        let opens = Typist(field, shows, input: .chinese)
        try Magic.check(opens.rig, types: .chinese)
        Self.run(["1", "⌫"], in: opens)
        opens.magicKey()
        #expect(opens.listOpen, "\(field), \(shows): 1 ⌫ @: \(opens.state)")

        let after = Typist(field, shows, input: .chinese)
        Self.run(["1", "2", "⌫"], in: after)
        after.magicKey()
        #expect(after.typedItsOwn("@"), "\(field), \(shows): 1 2 ⌫ @: \(after.state)")
    }

    // MARK: - R7 e: the examples, a field that tells the truth

    /// "a b ⌫ @" and "a a ⌫ @": the key's own character after "a"; "1 ⌫ @", "a ⌫ @" (nothing before the caret told):
    /// the list opens.
    @Test(arguments: reads)
    func aTruthfulFieldDecides(field: Magic.Field) {
        for trigger in Magic.allTriggers {
            for keys in [["a", "b", "⌫"], ["a", "a", "⌫"]] {
                let typist = Typist(field, .truthful, trigger: trigger)
                Self.run(keys, in: typist)
                typist.magicKey()
                #expect(typist.host.document == "a" + trigger && typist.typedItsOwn(trigger),
                        "\(field): \(keys.joined(separator: " ")) \(trigger): \(typist.state)")
            }
            for keys in [["1", "⌫"], ["a", "⌫"], ["a", "b", "⌫", "⌫"]] {
                let typist = Typist(field, .truthful, trigger: trigger)
                Self.run(keys, in: typist)
                typist.magicKey()
                #expect(typist.listOpen && typist.host.document.isEmpty,
                        "\(field): \(keys.joined(separator: " ")) \(trigger): \(typist.state)")
            }
        }
    }

    // MARK: - R7 d: which character the field tells

    /// After "1 2 ⌫" the field tells a character no ⌫ took out (the field decides): "x" or the memory's own "1" before
    /// the caret, the key's own character; a line's start (after a newline) or the field's start, the list opens.
    @Test(arguments: reads)
    func anyOtherCharacterTheFieldTellsDecides(field: Magic.Field) {
        for (shown, opens) in [("x", false), ("1", false), ("hello x", false), ("hello\n", true), ("", true)] {
            let typist = Typist(field, .stale)
            Self.run(["1", "2", "⌫"], in: typist)
            typist.host.document = shown
            typist.magicKey()
            let said = "\(field): 1 2 ⌫, the field tells \(String(reflecting: shown)), then @: \(typist.state)"
            if opens {
                #expect(typist.listOpen, "\(said)")
            } else {
                #expect(typist.typedItsOwn("@"), "\(said)")
            }
        }
    }

    /// A character a ⌫ took out longer ago, typed again since, is no longer one ⌫ took out since the last one typed:
    /// "2 ⌫ 2" then the field tells "2" truthfully, the key's own character; "1 2 ⌫ 3 ⌫" in a stale field (it tells
    /// "3"): after "1", the key's own character.
    @Test(arguments: reads)
    func onlyWhatTheBackspacesSinceTheLastCharacterTookOutIsDoubted(field: Magic.Field) {
        let retyped = Typist(field, .truthful)
        Self.run(["2", "⌫", "2"], in: retyped)
        retyped.magicKey()
        #expect(retyped.host.document == "2@" && retyped.typedItsOwn("@"), "\(field): 2 ⌫ 2 @: \(retyped.state)")

        let stale = Typist(field, .stale)
        Self.run(["1", "2", "⌫", "3", "⌫"], in: stale)
        stale.magicKey()
        #expect(stale.typedItsOwn("@"), "\(field): 1 2 ⌫ 3 ⌫ @: \(stale.state)")

        let none = Typist(field, .stale)
        Self.run(["1", "⌫", "2", "⌫"], in: none)
        none.magicKey()
        #expect(none.listOpen, "\(field): 1 ⌫ 2 ⌫ @ (nothing typed left): \(none.state)")
    }

    // MARK: - R7 d, clarified: after a click the field decides

    /// "1 ⌫", the field still telling "1": without a click the magic key opens the list; after a click in the field
    /// (button down told as an event, and by the system) it is the key's own character after "1".
    @Test(arguments: reads, Shows.behind)
    func afterAClickInTheFieldTheFieldDecides(field: Magic.Field, shows: Shows) {
        let noClick = Typist(field, shows)
        Self.run(["1", "⌫"], in: noClick)
        noClick.magicKey()
        #expect(noClick.listOpen, "\(field), \(shows): 1 ⌫ @, no click: \(noClick.state)")

        let clicked = Typist(field, shows)
        Self.run(["1", "⌫"], in: clicked)
        clicked.rig.clickInTheField()
        #expect(clicked.host.document == "1", "the premise: the field still tells 1")
        clicked.magicKey()
        #expect(clicked.typedItsOwn("@") && clicked.host.document == "1@",
                "\(field), \(shows): 1 ⌫, a click, @: \(clicked.state)")
    }

    /// The same where only the system tells of the button (a click or a drag the session heard no event of): "1 ⌫",
    /// a button used, then the magic key with the field telling "1": the key's own character after "1".
    @Test(arguments: reads, Shows.behind)
    func afterAButtonToldByTheSystemTheFieldDecides(field: Magic.Field, shows: Shows) {
        let clicked = Typist(field, shows)
        Self.run(["1", "⌫"], in: clicked)
        clicked.rig.world.button()
        clicked.magicKey()
        #expect(clicked.typedItsOwn("@") && clicked.host.document == "1@",
                "\(field), \(shows): 1 ⌫, a button used (told by the system), @: \(clicked.state)")

        let twoTyped = Typist(field, shows)
        Self.run(["1", "2", "⌫"], in: twoTyped)
        twoTyped.rig.world.button()
        twoTyped.magicKey()
        #expect(twoTyped.typedItsOwn("@"), "\(field), \(shows): 1 2 ⌫, a button used, @: \(twoTyped.state)")
    }

    // MARK: - R7 a: ⌫ takes the last one typed out, where the field tells nothing

    /// Where the field tells nothing of its text: "a b ⌫ @" is the key's own character after "a"; so is "hello ⌫ ⌫"
    /// (after "hel"); "a ⌫ @", "a b ⌫ ⌫ @", "a ⌫ ⌫ @" (nothing typed left to take): the list opens.
    @Test(arguments: Magic.Field.silent)
    func whereTheFieldTellsNothingBackspaceGoesBackThroughWhatWasTyped(field: Magic.Field) {
        for trigger in Magic.allTriggers {
            for keys in [["a", "b", "⌫"], ["h", "e", "l", "l", "o", "⌫", "⌫"], ["a", " ", "⌫"]] {
                let rig = Magic.Rig(field, trigger: trigger, input: .english)
                Self.press(keys, in: rig)
                rig.magicKey()
                #expect(!rig.listOpen && rig.idle && rig.document.hasSuffix(trigger),
                        "\(field): \(keys.joined(separator: " ")) \(trigger): \(rig.state)")
            }
            for keys in [["a", "⌫"], ["a", "b", "⌫", "⌫"], ["a", "⌫", "⌫"], ["⌫"]] {
                let rig = Magic.Rig(field, trigger: trigger, input: .english)
                Self.press(keys, in: rig)
                rig.magicKey()
                #expect(rig.listOpen, "\(field): \(keys.joined(separator: " ")) \(trigger): \(rig.state)")
            }
        }
    }

    /// "a b ⌫" where the one typed before it was a space ("a ␣ b ⌫"): the space is the last typed, the key's own
    /// character (a space is not the start).
    @Test(arguments: Magic.Field.silent)
    func theOneTypedBeforeIsTheLastWhateverItIs(field: Magic.Field) {
        let rig = Magic.Rig(field, trigger: "@", input: .english)
        rig.type("a b")
        rig.press(Self.backspace)
        rig.magicKey()
        #expect(!rig.listOpen && rig.idle && rig.document.hasSuffix("@"), "\(field): a ␣ b ⌫ @: \(rig.state)")
    }

    /// Caps Lock on: ⌫ is ⌫ alone ("a b ⇪⌫ @" after "a"; "a ⇪⌫ @" opens).
    @Test(arguments: Magic.Field.silent)
    func capsLockIsNoModifierForBackspace(field: Magic.Field) {
        let rig = Magic.Rig(field, trigger: "@", input: .english)
        rig.type("ab")
        rig.press(Self.capsLockBackspace)
        rig.magicKey()
        #expect(!rig.listOpen && rig.idle && rig.document.hasSuffix("@"), "\(field): a b ⇪⌫ @: \(rig.state)")

        let none = Magic.Rig(field, trigger: "@", input: .english)
        none.type("a")
        none.press(Self.capsLockBackspace)
        none.magicKey()
        #expect(none.listOpen, "\(field): a ⇪⌫ @: \(none.state)")
    }

    /// The newest 64 characters typed are kept: 64 typed, 63 ⌫, the first is still known (the key's own character);
    /// 65 typed, 64 ⌫, the first is not (the list opens).
    @Test(arguments: Magic.Field.silent)
    func theNewest64AreKept(field: Magic.Field) {
        let kept = Magic.Rig(field, trigger: "@", input: .english)
        kept.type(String(repeating: "a", count: 64))
        for _ in 0..<63 { kept.press(Self.backspace) }
        kept.magicKey()
        #expect(!kept.listOpen && kept.idle && kept.document.hasSuffix("@"), "\(field): 64 typed, 63 ⌫: \(kept.state)")

        let gone = Magic.Rig(field, trigger: "@", input: .english)
        gone.type(String(repeating: "a", count: 65))
        for _ in 0..<64 { gone.press(Self.backspace) }
        gone.magicKey()
        #expect(gone.listOpen, "\(field): 65 typed, 64 ⌫: \(gone.state)")
    }

    /// Where the field tells nothing: "a b ⌫", then a click in the field, then the magic key: nothing is known, the list
    /// opens.
    @Test(arguments: Magic.Field.silent)
    func aClickSinceMakesTheMemoryUnknown(field: Magic.Field) {
        let rig = Magic.Rig(field, trigger: "@", input: .english)
        rig.type("ab")
        rig.press(Self.backspace)
        rig.clickInTheField()
        rig.magicKey()
        #expect(rig.listOpen, "\(field): a b ⌫, a click, @: \(rig.state)")
    }

    // MARK: - R7 b: other deleting and moving keys, nothing known

    /// Keys after which nothing is known: ⌥⌫, ⌘⌫, ⇧⌫, ⌃⌫, forward delete, ← →, Return, ⌃A.
    static let forgetting: [(name: String, key: KeyEvent)] = [
        ("⌥⌫", KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}", modifiers: .option)),
        ("⌘⌫", KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}", modifiers: .command)),
        ("⇧⌫", KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}", modifiers: .shift)),
        ("⌃⌫", KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}", modifiers: .control)),
        ("⌦", KeyEvent(keyCode: VirtualKey.forwardDelete, characters: "\u{F728}")),
        ("←", KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}")),
        ("→", KeyEvent(keyCode: VirtualKey.right, characters: "\u{F703}")),
        ("⏎", FakeHost.enter),
        ("⌃A", KeyEvent(keyCode: 0x00, characters: "\u{01}", charactersIgnoringModifiers: "a", modifiers: .control)),
    ]

    /// Where the field tells nothing: "a b", then any of `forgetting`, then the magic key: the list opens. "a b ⌫" then
    /// one of them: the list opens too (the ⌫'s memory is gone with it).
    @Test(arguments: Magic.Field.silent)
    func afterOtherKeysNothingIsKnown(field: Magic.Field) {
        for (name, key) in Self.forgetting {
            for backspaceFirst in [false, true] {
                let rig = Magic.Rig(field, trigger: "@", input: .english)
                rig.type("ab")
                if backspaceFirst { rig.press(Self.backspace) }
                rig.press(key)
                rig.magicKey()
                #expect(rig.listOpen, "\(field): a b\(backspaceFirst ? " ⌫" : "") \(name) @: \(rig.state)")
            }
        }
    }

    // MARK: - R7 c: a ⌫ the input method takes itself

    /// Chinese input, where the field tells nothing: "3", pinyin "ni", ⌫ ⌫ (the pinyin, gone; nothing put in), then @:
    /// "3" is still the last typed, the key's own character. "1 2", pinyin "ni", ⌫ ⌫, then ⌫ to the app: "1" is.
    @Test(arguments: Magic.Field.silent)
    func aBackspaceOnPinyinLeavesTheMemory(field: Magic.Field) throws {
        let rig = Magic.Rig(field, trigger: "@")
        try Magic.check(rig, types: .chinese)
        rig.type("3ni")
        rig.press(Self.backspace)
        rig.press(Self.backspace)
        try #require(!rig.host.composer.isComposing && rig.document == "3", "\(field): \(rig.state)")
        rig.magicKey()
        #expect(!rig.listOpen && rig.idle && rig.document == "3@", "\(field): 3 ni ⌫ ⌫ @: \(rig.state)")

        let after = Magic.Rig(field, trigger: "@")
        after.type("12ni")
        after.press(Self.backspace)
        after.press(Self.backspace)
        after.press(Self.backspace)  // to the app: takes "2" out
        after.magicKey()
        #expect(!after.listOpen && after.idle && after.document.hasSuffix("@"), "\(field): 1 2 ni ⌫ ⌫ ⌫ @: \(after.state)")

        let none = Magic.Rig(field, trigger: "@")
        none.type("1ni")
        for _ in 0..<3 { none.press(Self.backspace) }  // ni, then "1"
        none.magicKey()
        #expect(none.listOpen, "\(field): 1 ni ⌫ ⌫ ⌫ @: \(none.state)")
    }

    // MARK: - R7 f: digit punctuation

    /// Chinese input, where the field tells nothing: "1 2 ⌫ ." keeps "." ASCII (after "1"); "1 a ⌫ ." (a, pinyin,
    /// taken back) too; "1 2 ⌫ ⌫ ." and "1 ⌫ ." (no digit left) put in 。.
    @Test(arguments: Magic.Field.silent)
    func digitPunctuationFollowsTheMemory(field: Magic.Field) throws {
        for (keys, mark) in [(["1", "2", "⌫"], "."), (["1", "a", "⌫"], "."), (["1", "2", "⌫", "⌫"], "。"), (["1", "⌫"], "。")] {
            let rig = Magic.Rig(field, trigger: "@")
            try Magic.check(rig, types: .chinese)
            Self.press(keys, in: rig)
            try #require(!rig.host.composer.isComposing, "\(field): \(rig.state)")
            let before = rig.document
            rig.type(".")
            #expect(rig.document == before + mark, "\(field): \(keys.joined(separator: " ")) .: \(rig.state)")
        }
    }

    // MARK: - The memory itself (`LastTyped`)

    static func typed(_ text: String, into memory: inout LastTyped) {
        for character in text { memory.answered(k(String(character)), passedOn: true, inserted: nil, at: 1) }
    }

    /// R7 a: "a b ⌫" remembers "a"; another ⌫ leaves nothing typed (nil); one more: nothing known, nothing doubted.
    @Test func backspaceGoesBackThroughWhatWasTyped() {
        var memory = LastTyped()
        Self.typed("ab", into: &memory)
        memory.answered(Self.backspace, passedOn: true, inserted: nil, at: 2)
        #expect(memory.character == "a" && memory.deleted == ["b"], "\(memory)")
        memory.answered(Self.backspace, passedOn: true, inserted: nil, at: 3)
        #expect(memory.character == nil && memory.deleted == ["b", "a"], "\(memory)")
        memory.answered(Self.backspace, passedOn: true, inserted: nil, at: 4)
        #expect(memory.character == nil && memory.deleted.isEmpty && memory.fieldCharacter == nil, "\(memory)")
    }

    /// R7 a, d: a character typed after a ⌫ ends what is doubted; "a a ⌫" remembers "a", the taken "a" doubted.
    @Test func aCharacterTypedEndsWhatIsDoubted() {
        var memory = LastTyped()
        Self.typed("12", into: &memory)
        memory.answered(Self.backspace, passedOn: true, inserted: nil, at: 2)
        Self.typed("3", into: &memory)
        #expect(memory.character == "3" && memory.deleted.isEmpty, "\(memory)")

        var same = LastTyped()
        Self.typed("aa", into: &same)
        same.answered(Self.backspace, passedOn: true, inserted: nil, at: 2)
        #expect(same.character == "a" && same.deleted == ["a"], "\(same)")
    }

    /// R7 a: Caps Lock is no modifier; R7 b: ⌥⌫ ⌘⌫ ⇧⌫ ⌃⌫ ⌦ and the rest are not ⌫ alone, nothing known after them.
    @Test func onlyBackspaceAloneGoesBack() {
        #expect(LastTyped.deletesBackward(Self.backspace))
        #expect(LastTyped.deletesBackward(Self.capsLockBackspace))
        for (name, key) in Self.forgetting {
            #expect(!LastTyped.deletesBackward(key), "\(name)")
            var memory = LastTyped()
            Self.typed("ab", into: &memory)
            memory.answered(key, passedOn: true, inserted: nil, at: 2)
            #expect(memory.character == nil && memory.deleted.isEmpty && memory.fieldCharacter == nil, "\(name): \(memory)")
        }
        var caps = LastTyped()
        Self.typed("ab", into: &caps)
        caps.answered(Self.capsLockBackspace, passedOn: true, inserted: nil, at: 2)
        #expect(caps.character == "a", "\(caps)")
    }

    /// R7 c: a ⌫ taken with nothing put in leaves everything as it was.
    @Test func aBackspaceTakenLeavesTheMemory() {
        var memory = LastTyped()
        Self.typed("123", into: &memory)
        memory.answered(Self.backspace, passedOn: true, inserted: nil, at: 2)
        let before = memory
        memory.answered(Self.backspace, passedOn: false, inserted: nil, at: 3)
        #expect(memory == before, "\(memory) was \(before)")
        #expect(memory.character == "2" && memory.deleted == ["3"] && memory.time == 2)
    }

    /// R7 a: the newest 64 typed are kept (64 typed, 63 ⌫: the first known; 65 typed, 64 ⌫: nothing left), and what ⌫
    /// took out is kept to as many.
    @Test func theMemoryKeepsTheNewest64() {
        let letters = (0..<70).map { Character(Unicode.Scalar(UInt8(0x61 + $0 % 26))) }
        var kept = LastTyped()
        Self.typed(String(letters.prefix(64)), into: &kept)
        for _ in 0..<63 { kept.answered(Self.backspace, passedOn: true, inserted: nil, at: 2) }
        #expect(kept.character == letters[0] && kept.deleted.count == 63, "\(kept)")

        var gone = LastTyped()
        Self.typed(String(letters.prefix(65)), into: &gone)
        for _ in 0..<64 { gone.answered(Self.backspace, passedOn: true, inserted: nil, at: 2) }
        #expect(gone.character == nil && gone.deleted.count == 64, "\(gone)")
        #expect(gone.deleted.first == letters[64] && gone.deleted.last == letters[1], "\(gone.deleted)")
        #expect(LastTyped.runLimit == 64)
    }

    /// R7 f: the last digit follows ⌫: "1 2 ⌫" and "1 a ⌫" remember "1"; "a 1 ⌫" and "1 ⌫" no digit.
    @Test func theLastDigitFollowsBackspace() {
        for (text, digit) in [("12", Character("1")), ("1a", "1"), ("a1", nil), ("1", nil)] as [(String, Character?)] {
            var memory = LastTyped()
            Self.typed(text, into: &memory)
            memory.answered(Self.backspace, passedOn: true, inserted: nil, at: 2)
            #expect(memory.fieldCharacter == digit, "\(text) ⌫: \(String(describing: memory.fieldCharacter))")
        }
    }

    /// A click (or anything that forgets) leaves nothing known and nothing doubted.
    @Test func forgettingForgetsWhatIsDoubted() {
        var memory = LastTyped()
        Self.typed("12", into: &memory)
        memory.answered(Self.backspace, passedOn: true, inserted: nil, at: 2)
        memory.forget()
        #expect(memory.character == nil && memory.deleted.isEmpty && memory.fieldCharacter == nil, "\(memory)")
        memory.answered(Self.backspace, passedOn: true, inserted: nil, at: 3)
        #expect(memory.character == nil && memory.deleted.isEmpty, "a ⌫ after forgetting goes back through nothing: \(memory)")
    }
}
