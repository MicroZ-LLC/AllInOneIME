import AllInOneIMECore
import Testing

@testable import AllInOneIMEMac

struct MagicKeyRecorderAcceptanceTests {
    typealias Chord = MagicChordRecorderAcceptanceTests

    struct Press: Sendable, CustomStringConvertible {
        var name: String
        var code: UInt16
        var modifiers: Modifiers = []
        var typed: String
        var characters: String

        init(_ name: String, _ code: UInt16, _ modifiers: Modifiers = [], typed: String, characters: String? = nil) {
            (self.name, self.code, self.modifiers, self.typed, self.characters) = (name, code, modifiers, typed, characters ?? typed)
        }

        var description: String { name }
    }

    static let escape = Press("Esc", 0x35, typed: "\u{1B}")
    static let tilde = Press("⇧`", 0x32, .shift, typed: "~")
    static let optionSpace = Press("⌥␣", 0x31, .option, typed: "\u{A0}", characters: " ")

    static func recording(hearsBelow: Bool = false) -> MagicKeyRecorder {
        var recorder = MagicKeyRecorder(hearsBelow: hearsBelow)
        recorder.start()
        return recorder
    }

    @discardableResult
    static func press(_ key: Press, on recorder: inout MagicKeyRecorder, isRepeat: Bool = false) -> Bool {
        recorder.keyDown(keyCode: key.code, usage: MacKeyCodes.usage(key.code), modifiers: key.modifiers, typed: key.typed,
                         characters: key.characters, isRepeat: isRepeat)
    }

    static func state(after key: Press) -> MagicKeyRecorder.State {
        var recorder = recording()
        let taken = press(key, on: &recorder)
        #expect(taken, "\(key.name) reaches the settings window")
        return recorder.state
    }

    static func chord(after key: Press) throws -> KeyShortcut {
        let state = state(after: key)
        guard case let .chord(chord) = state else { throw Unexpected(key: key.name, state: "\(state)") }
        return chord
    }

    struct Unexpected: Error { let key: String, state: String }

    @Test func aNewRecorderIsIdleAndIgnoresEveryKey() {
        var recorder = MagicKeyRecorder(hearsBelow: true)
        for key in [Self.tilde, Self.escape, Self.optionSpace] {
            let taken = Self.press(key, on: &recorder)
            #expect(!taken && recorder.state == .idle, "\(key)")
        }
        recorder.flagsChanged([.option])
        recorder.flagsChanged([])
        #expect(recorder.state == .idle)
    }

    @Test func startingMovesToRecording() {
        #expect(Self.recording().state == .recording)
    }

    static let offered = ["~", "!", "@", "#", "$", "%", "^", "&", "*", "+"]

    @Test(arguments: MagicKeyRecorderAcceptanceTests.offered)
    func anOfferedSymbolIsTheCharacterWithNoModifierWithShiftAndWithOption(_ symbol: String) {
        for modifiers in [[], .shift, .option, [.option, .shift], .capsLock, [.shift, .capsLock]] as [Modifiers] {
            let key = Press("\(symbol) \(modifiers.rawValue)", 0x14, modifiers, typed: symbol, characters: "3")
            #expect(Self.state(after: key) == .character(symbol), "\(key)")
        }
    }

    @Test(arguments: MagicKeyRecorderAcceptanceTests.offered)
    func anOfferedSymbolWithCommandOrControlIsACombination(_ symbol: String) throws {
        for modifiers in [.command, .control, [.command, .shift], [.control, .option]] as [Modifiers] {
            let chord = try Self.chord(after: Press("\(symbol) \(modifiers.rawValue)", 0x14, modifiers, typed: symbol, characters: "3"))
            #expect(chord.keyCode == 0x14 && chord.modifiers == modifiers, "\(chord)")
        }
    }

    @Test func theRefusedTextsHaveTheirReasons() {
        #expect(Self.state(after: Press("a", 0x00, typed: "a")) == .refused("a", .notASymbol))
        #expect(Self.state(after: Press("⇧A", 0x00, .shift, typed: "A")) == .refused("A", .notASymbol))
        #expect(Self.state(after: Press("5", 0x17, typed: "5")) == .refused("5", .notASymbol))
        #expect(Self.state(after: Press("⇧|", 0x2A, .shift, typed: "|")) == .refused("|", .notOffered("|")))
        #expect(Self.state(after: Press("-", 0x1B, typed: "-")) == .refused("-", .typingSymbol("-")))
        #expect(Self.state(after: Press("⇧?", 0x2C, .shift, typed: "?")) == .refused("?", .typingSymbol("?")))
    }

    @Test func everyOtherPrintableTextIsRefusedWithAndWithoutShift() {
        let ascii = (0x21...0x7E).compactMap { UnicodeScalar($0).map { String(Character($0)) } }
        let others = (ascii + ["é", "ß", "你", "！", "€"]).filter { !Self.offered.contains($0) }
        #expect(others.count == 94 - 10 + 5)
        for text in others {
            for modifiers in [[], .shift, .capsLock] as [Modifiers] {
                let state = Self.state(after: Press(text, 0x00, modifiers, typed: text))
                guard case let .refused(typed, _) = state, typed == text else {
                    Issue.record("\(text) with \(modifiers.rawValue): \(state)")
                    continue
                }
            }
        }
    }

    @Test func escCancelsAndOptionEscIsACombination() throws {
        #expect(Self.state(after: Self.escape) == .cancelled)
        let chord = try Self.chord(after: Press("⌥Esc", 0x35, .option, typed: "\u{1B}"))
        #expect(MagicChord.problem(chord, actionKey: nil) == .escape)
    }

    static let taken: [Press] = [
        optionSpace, Press("⌘␣", 0x31, .command, typed: " "), Press("⌃␣", 0x31, .control, typed: "\u{0}", characters: " "),
        Press("⌥F5", 0x60, .option, typed: "\u{F708}"), Press("⌘F5", 0x60, .command, typed: "\u{F708}"), Press("⇧F5", 0x60, .shift, typed: "\u{F708}"),
    ]

    @Test(arguments: MagicKeyRecorderAcceptanceTests.taken)
    func aModifierAndSpaceOrAnFKeyIsACombinationThatPasses(_ key: Press) throws {
        let chord = try Self.chord(after: key)
        #expect(chord.keyCode == key.code && chord.usage == MacKeyCodes.usage(key.code) && chord.modifiers == key.modifiers, "\(chord)")
        #expect(MagicChord.problem(chord, actionKey: nil) == nil, "\(key)")
    }

    @Test func theRecommendedCombinationIsRecordedAsItself() {
        #expect(Self.state(after: Self.optionSpace) == .chord(MagicChord.recommended))
    }

    static let refusedChords: [(key: Press, problem: MagicChordProblem)] = [
        (Press("Space", 0x31, typed: " "), .noModifier),
        (Press("F5", 0x60, typed: "\u{F708}"), .noModifier),
        (Press("←", 0x7B, typed: "\u{F702}"), .noModifier),
        (Press("⏎", 0x24, typed: "\r"), .noModifier),
        (Press("⇥", 0x30, typed: "\t"), .noModifier),
        (Press("⌫", 0x33, typed: "\u{7F}"), .noModifier),
        (Press("⇧␣", 0x31, .shift, typed: " "), .shiftTypes),
        (Press("⌥←", 0x7B, .option, typed: "\u{F702}"), .editingKey),
        (Press("⌘⇥", 0x30, .command, typed: "\t"), .switchesApps),
        (Press("⌘J", 0x26, .command, typed: "j"), .menuShortcut),
        (Press("⌃A", 0x00, .control, typed: "\u{1}", characters: "a"), .editingKey),
        (Press("⌥E", 0x0E, .option, typed: "´", characters: "e"), .optionTypes),
        (Press("⌥A", 0x00, .option, typed: "å", characters: "a"), .optionTypes),
        (Press("⌘⌥␣", 0x31, [.command, .option], typed: "\u{A0}", characters: " "), .twoModifiers),
    ]

    @Test func everythingElseIsACombinationWithTheRulesItHad() throws {
        for (key, problem) in Self.refusedChords {
            let chord = try Self.chord(after: key)
            #expect(MagicChord.problem(chord, actionKey: nil) == problem, "\(key): \(String(describing: MagicChord.problem(chord, actionKey: nil)))")
        }
    }

    @Test(arguments: [false, true])
    func pressingAndReleasingShiftAloneDoesNothing(_ hearsBelow: Bool) {
        var recorder = Self.recording(hearsBelow: hearsBelow)
        for _ in 0..<2 {
            recorder.flagsChanged([.shift])
            recorder.flagsChanged([])
        }
        #expect(recorder.state == .recording, "\(recorder.state)")
        Self.press(Self.tilde, on: &recorder)
        #expect(recorder.state == .character("~"))
    }

    @Test(arguments: [false, true])
    func pressingAndReleasingShiftAloneDoesNothingWithCapsLockOn(_ hearsBelow: Bool) {
        var recorder = Self.recording(hearsBelow: hearsBelow)
        recorder.flagsChanged([.shift, .capsLock])
        recorder.flagsChanged([.capsLock])
        #expect(recorder.state == .recording, "\(recorder.state)")
    }

    @Test func pressingCapsLockAloneDoesNothing() {
        var recorder = Self.recording()
        recorder.flagsChanged([.capsLock])
        recorder.flagsChanged([])
        #expect(recorder.state == .recording, "\(recorder.state)")
    }

    @Test(arguments: [Modifiers.command, .option, .control])
    func anotherModifierAloneKeepsTheRuleOfTheKeyThatDidNotArrive(_ modifier: Modifiers) {
        var blind = Self.recording(hearsBelow: false)
        blind.flagsChanged([modifier])
        #expect(blind.state == .recording)
        blind.flagsChanged([])
        #expect(blind.state == .unseen(nil), "\(blind.state)")

        var hearing = Self.recording(hearsBelow: true)
        hearing.flagsChanged([modifier])
        hearing.flagsChanged([])
        #expect(hearing.state == .recording, "\(hearing.state)")
    }

    @Test func aCombinationHeardBelowThatNeverCameIsNamed() {
        var recorder = Self.recording(hearsBelow: true)
        recorder.flagsChanged([.option])
        recorder.heardBelow(keyCode: 0x31, usage: 0x2C, modifiers: [.option], characters: " ")
        recorder.flagsChanged([])
        #expect(recorder.state == .unseen(MagicChord.recommended), "\(recorder.state)")
    }

    @Test func aRepeatIsSwallowedAndIgnored() {
        var recorder = Self.recording()
        for key in [Self.tilde, Self.escape, Self.optionSpace, Press("a", 0x00, typed: "a")] {
            let taken = Self.press(key, on: &recorder, isRepeat: true)
            #expect(taken && recorder.state == .recording, "\(key): \(recorder.state)")
        }
    }

    @Test func afterAnAnswerKeysAreIgnoredUntilStartedAgain() {
        let answers: [(Press, MagicKeyRecorder.State)] = [
            (Self.tilde, .character("~")), (Press("a", 0x00, typed: "a"), .refused("a", .notASymbol)), (Self.escape, .cancelled),
            (Self.optionSpace, .chord(MagicChord.recommended)),
        ]
        for (key, answer) in answers {
            var recorder = Self.recording()
            Self.press(key, on: &recorder)
            let taken = Self.press(Press("@", 0x13, .shift, typed: "@"), on: &recorder)
            #expect(!taken && recorder.state == answer, "\(key): \(recorder.state)")
            recorder.start()
            #expect(recorder.state == .recording)
            Self.press(Press("@", 0x13, .shift, typed: "@"), on: &recorder)
            #expect(recorder.state == .character("@"), "\(key): \(recorder.state)")
        }
    }
}
