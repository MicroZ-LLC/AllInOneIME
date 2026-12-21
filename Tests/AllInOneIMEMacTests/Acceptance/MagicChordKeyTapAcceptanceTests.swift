import AllInOneIMECore
import AppKit
import CoreGraphics
import Foundation
import Testing

@testable import AllInOneIMEMac

struct MagicChordKeyTapAcceptanceTests {
    static let option = CGEventFlags.maskAlternate.rawValue
    static let shift = CGEventFlags.maskShift.rawValue
    static let space: Int64 = 49

    static func attached() -> KeyTapState {
        var state = KeyTapState()
        state.attach()
        state.chord = (keyCode: space, flags: option)
        return state
    }

    @Test func theChordIsAskedForAtTheTapWhenAttached() {
        var state = Self.attached()
        #expect(!state.wantsKeys)
        #expect(state.route(keyDown: true, keyCode: Self.space, flags: Self.option) == .askMain)
        #expect(state.route(keyDown: true, keyCode: Self.space, flags: 0) == .pass, "plain Space")
        #expect(state.route(keyDown: true, keyCode: Self.space, flags: Self.option | Self.shift) == .pass, "⌥⇧Space")
        #expect(state.route(keyDown: true, keyCode: 0, flags: Self.option) == .pass, "⌥A")
    }

    @Test func aTakenChordsKeyUpIsKept() {
        var state = Self.attached()
        state.took(keyCode: Self.space)
        #expect(state.route(keyDown: false, keyCode: Self.space, flags: 0) == .take)
        #expect(state.route(keyDown: false, keyCode: Self.space, flags: 0) == .pass, "once")
    }

    @Test func detachedTheChordPasses() {
        var state = Self.attached()
        state.detach()
        #expect(state.route(keyDown: true, keyCode: Self.space, flags: Self.option) == .pass)
    }

    @Test func withTheMainThreadBehindTheChordIsKept() {
        var state = Self.attached()
        state.mainDidNotAnswer()
        #expect(state.route(keyDown: true, keyCode: Self.space, flags: Self.option) == .take)
        #expect(state.route(keyDown: false, keyCode: Self.space, flags: 0) == .take, "its key-up too")
        #expect(state.route(keyDown: true, keyCode: Self.space, flags: 0) == .pass, "plain Space")
    }

    @Test func withoutAChordNothingIsAskedFor() {
        var state = KeyTapState()
        state.attach()
        #expect(state.route(keyDown: true, keyCode: Self.space, flags: Self.option) == .pass)
    }

    @Test func theShellsKeyMatchesTheChord() throws {
        let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .option, timestamp: 0,
                                                  windowNumber: 0, context: nil, characters: "\u{00A0}",
                                                  charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 0x31))
        let key = MacKeyEvents.key(event)
        #expect(key.usage == 0x2C && key.modifiers == [.option], "usage \(key.usage), modifiers \(key.modifiers)")
        let chord = KeyShortcut(keyCode: 0x31, modifiers: .option, name: "⌥Space")
        #expect(chord.matches(key))
    }
}
