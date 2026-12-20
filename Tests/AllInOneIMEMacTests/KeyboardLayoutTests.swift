import Foundation
import Testing
@testable import AllInOneIMECore

@MainActor
final class Typist {
    let layout: KeyboardLayout
    let composer: Composer
    var deadKeys = DeadKeyComposer()

    init(_ layoutID: String, english: Bool = true) throws {
        layout = try #require(KeyboardLayout(id: layoutID), "\(layoutID) is installed with macOS")
        composer = Composer(engine: FakeEngine(), actionKey: .enter)
        if english { composer.setInputMode(.english) }
    }

    func event(_ code: UInt16, _ modifiers: KeyModifiers) -> KeyEvent {
        var state: UInt32 = 0
        let characters = layout.translate(code, modifiers, state: &state, deadKeys: false)
        state = 0
        let ignoring = layout.translate(code, modifiers.intersection(.shift), state: &state, deadKeys: false)
        return KeyEvent(keyCode: code, characters: characters, charactersIgnoringModifiers: ignoring, modifiers: modifiers)
    }

    @discardableResult
    func press(_ code: UInt16, _ modifiers: KeyModifiers = []) -> Composer.Response {
        if composer.pendingAccent == nil { deadKeys.reset() }
        let response = composer.handleKeyDown(deadKeys.compose(event(code, modifiers), in: layout))
        if composer.pendingAccent == nil { deadKeys.reset() }
        return response
    }

    func type(_ text: String) {
        for ch in text {
            guard let (code, modifiers) = key(for: String(ch)) else {
                Issue.record("no key types \(ch) on \(layout.id)")
                return
            }
            press(code, modifiers)
        }
    }

    func key(for text: String, with options: [KeyModifiers] = [[], .shift, .option, [.option, .shift]]) -> (UInt16, KeyModifiers)? {
        for modifiers in options {
            for code in UInt16(0)..<0x33 where event(code, modifiers).characters == text {
                var state: UInt32 = 0
                if layout.translate(code, modifiers, state: &state).isEmpty { continue }
                return (code, modifiers)
            }
        }
        return nil
    }
}

@MainActor @Suite(.serialized)
struct KeyboardLayoutTests {
    let keyE: UInt16 = 0x0E, keyN: UInt16 = 0x2D, keyA: UInt16 = 0x00, keyL: UInt16 = 0x25
    let keyQuote: UInt16 = 0x27, key2: UInt16 = 0x13, keyISO: UInt16 = 0x0A, keyBracket: UInt16 = 0x21

    @Test func whereEachLayoutHasTheAtSign() throws {
        let at: [(String, UInt16, KeyModifiers)] = [
            ("com.apple.keylayout.US", key2, .shift),
            ("com.apple.keylayout.French", keyISO, []),
            ("com.apple.keylayout.German", keyL, .option),
        ]
        for (id, code, modifiers) in at {
            let t = try Typist(id)
            #expect(t.event(code, modifiers).characters == "@", "\(id)")
            let r = t.press(code, modifiers)
            #expect(r.handled && t.composer.draft == "@", "\(id)")
        }
    }

    @Test func usDeadKeysOutsideACommand() throws {
        let t = try Typist("com.apple.keylayout.US")
        let dead = t.press(keyE, .option)
        #expect(dead.handled && t.composer.markedText == "´" && commits(dead).isEmpty)
        #expect(commits(t.press(keyE)) == ["é"] && t.composer.markedText.isEmpty)
        t.press(keyN, .option)
        #expect(commits(t.press(keyN)) == ["ñ"])
        t.press(keyE, .option)
        #expect(commits(t.press(keyN)) == ["´n"])
        t.press(keyE, .option)
        #expect(t.press(VirtualKey.delete).handled && t.composer.markedText.isEmpty)
        #expect(t.press(keyE) == .passThrough)
        t.press(keyE, .option)
        let enter = t.press(VirtualKey.returnKey)
        #expect(!enter.handled && commits(enter) == ["´"])
    }

    @Test func usDeadKeysInACommand() throws {
        let t = try Typist("com.apple.keylayout.US")
        t.type("@improve caf")
        t.press(keyE, .option)
        #expect(t.composer.markedText.hasSuffix(" caf´"))
        t.press(keyE)
        t.type(" ma")
        t.press(keyN, .option)
        t.press(keyN)
        t.type("ana")
        #expect(t.composer.draft == "@improve café mañana")
    }

    @Test func azertyCommandText() throws {
        let t = try Typist("com.apple.keylayout.French")
        t.type("@translate o")
        t.type("ù est la gare, f")
        t.press(keyBracket)
        #expect(t.composer.markedText.hasSuffix("f^"))
        t.press(keyE)
        t.type("te")
        #expect(t.composer.draft == "@translate où est la gare, fête")
    }

    @Test func azertyOutsideACommand() throws {
        let t = try Typist("com.apple.keylayout.French")
        #expect(t.press(keyBracket).handled)
        #expect(commits(t.press(keyE)) == ["ê"])
        #expect(t.event(keyA, []).characters == "q" && t.press(keyA) == .passThrough)
    }

    @Test func qwertzCommandText() throws {
        let t = try Typist("com.apple.keylayout.German")
        t.press(keyL, .option)
        t.type("improve Übermorgen im Caf")
        t.press(0x18)
        t.press(keyE)
        #expect(t.composer.draft == "@improve Übermorgen im Café")
    }

    @Test func usInternationalQuotes() throws {
        let t = try Typist("com.apple.keylayout.USInternational-PC")
        t.type("@improve don")
        t.press(keyQuote)
        t.press(0x11)
        t.type(" ol")
        t.press(keyQuote)
        t.press(keyA)
        t.press(keyQuote)
        t.press(VirtualKey.space)
        #expect(t.composer.draft == "@improve don't olá'")
    }

    @Test func chineseModeKeepsDeadKeysAsBefore() throws {
        let t = try Typist("com.apple.keylayout.US", english: false)
        #expect(t.press(keyE, .option) == .passThrough && t.composer.pendingAccent == nil)
        t.type("ni")
        t.press(keyE, .option)
        #expect(t.composer.pendingAccent == nil && !t.composer.markedText.contains("´"))
    }

    @Test func pendingAccentGoesInWhenTheFieldIsLeft() throws {
        let t = try Typist("com.apple.keylayout.US")
        t.type("@improve caf")
        t.press(keyE, .option)
        #expect(t.composer.pendingAccent == "´" && commits(t.composer.commitAll()).isEmpty && t.composer.pendingAccent == nil)
        t.press(keyE, .option)
        #expect(commits(t.composer.commitAll()) == ["´"] && t.composer.pendingAccent == nil)
    }

    @Test func aPendingAccentIsAComposition() throws {
        let t = try Typist("com.apple.keylayout.US")
        t.press(keyE, .option)
        #expect(t.composer.pendingAccent == "´" && t.composer.isComposing)
        t.composer.setInputMode(.chinese)
        #expect(t.composer.inputLanguage == .english)
        #expect(commits(t.press(keyE)) == ["é"])
        #expect(!t.composer.isComposing)
        t.press(keyE, .option)
        t.press(VirtualKey.escape)
        #expect(t.composer.pendingAccent == nil && !t.composer.isComposing)
        let french = try Typist("com.apple.keylayout.French")
        french.press(0x21)
        #expect(french.composer.pendingAccent == "^" && french.composer.isComposing)
        french.type("e")
        #expect(french.composer.pendingAccent == nil && !french.composer.isComposing)
    }

    @Test func aWaitingAccentGoesInOnShiftAndDictation() throws {
        let t = try Typist("com.apple.keylayout.US")
        t.composer.hangulTables = PackData.hangul
        t.composer.inputLanguages = [.english, .korean]
        t.press(keyE, .option)
        _ = t.composer.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: .shift, timestamp: 1)
        let shift = t.composer.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [], timestamp: 1.1)
        #expect(commits(shift) == ["´"] && t.composer.pendingAccent == nil)
        #expect(t.composer.inputLanguage == .korean)
        t.press(5)
        t.press(40)
        #expect(t.composer.markedText == "하")
        let d = try Typist("com.apple.keylayout.US")
        d.composer.voiceEnabled = true
        d.type("@improve caf")
        d.press(keyE, .option)
        _ = d.composer.handleFlagsChanged(keyCode: VirtualKey.function, modifiers: .function, timestamp: 2)
        _ = d.composer.voiceHoldElapsed()
        #expect(d.composer.pendingAccent == nil && d.composer.draft == "@improve caf´")
        _ = d.composer.voiceFinished("hello", id: 1)
        #expect(d.composer.draft.hasPrefix("@improve caf´") && d.composer.draft.hasSuffix("hello") && !d.composer.markedText.hasSuffix("´"))
    }

    @Test func aLayoutOtherThanTheKeysLeavesThemAlone() throws {
        let us = try #require(KeyboardLayout(id: "com.apple.keylayout.US"))
        var composer = DeadKeyComposer()
        let q = KeyEvent(keyCode: keyA, characters: "q")
        #expect(composer.compose(q, in: us) == q)
    }
}
