import AppKit
import Testing
import AllInOneIMECore
import AllInOneIMEMac

/// 0.7.7, "a key counted once" (owner, 2026-12-02), spec 1 on the Mac's own events, written from the spec by the tests'
/// author: while suggestions rows show, the key tap has a key down first (`NSEvent(cgEvent:)` of the tap's `CGEvent`);
/// left to the app, the app hands the same key over through IMK as an event of its own (its time, its characters, its
/// flags' other bits: 0x100, Caps Lock, the numeric pad). Taken the way the input method takes them
/// (`MacKeyEvents.echoKey`) and asked of one `KeyEchoes` (at the tap with `atTap: true`), the app's event is the tap's key
/// again: dropped, answered as the tap answered it. A different key or different ⇧ ⌃ ⌥ ⌘ is a key; two presses are two.
/// AppKit's events are made on the main actor.
@MainActor @Suite(.serialized)
struct KeyTapCopyAcceptanceTests {
    /// A key: its code, what it types, ⇧ ⌃ ⌥ ⌘ held.
    struct Key: Sendable, CustomTestStringConvertible {
        var code: UInt16
        var characters: String
        var flags: NSEvent.ModifierFlags = []
        var testDescription: String { "\(characters.debugDescription) \(String(flags.rawValue, radix: 16))" }
    }

    nonisolated static let keys = [Key(code: 0x1B, characters: "-"), Key(code: 0x08, characters: "C", flags: .shift),
                       Key(code: 0x14, characters: "3"), Key(code: 0x25, characters: "l")]

    /// The key tap's event of `key` at `time` (seconds of uptime): a keyboard's key down, as the tap's `CGEvent` gives it.
    static func atTap(_ key: Key, time: TimeInterval) throws -> NSEvent {
        let event = try #require(CGEvent(keyboardEventSource: CGEventSource(stateID: .hidSystemState), virtualKey: key.code,
                                         keyDown: true))
        var flags: CGEventFlags = []
        if key.flags.contains(.shift) { flags.insert(.maskShift) }
        if key.flags.contains(.control) { flags.insert(.maskControl) }
        if key.flags.contains(.option) { flags.insert(.maskAlternate) }
        if key.flags.contains(.command) { flags.insert(.maskCommand) }
        event.flags = flags
        event.timestamp = CGEventTimestamp(time * 1_000_000_000)
        let utf16 = Array(key.characters.utf16)
        event.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
        return try #require(NSEvent(cgEvent: event))
    }

    /// The app's event of `key` handed over through IMK: its own time, `characters`, and `other` bits on its flags (a
    /// keyboard's key down carries 0x100).
    static func handedOver(_ key: Key, time: TimeInterval, characters: String? = nil,
                           other: UInt = 0x100) throws -> NSEvent {
        let typed = characters ?? key.characters
        return try #require(NSEvent.keyEvent(with: .keyDown, location: .zero,
                                             modifierFlags: NSEvent.ModifierFlags(rawValue: key.flags.rawValue | other),
                                             timestamp: time, windowNumber: 0, context: nil, characters: typed,
                                             charactersIgnoringModifiers: typed, isARepeat: false, keyCode: key.code))
    }

    /// The shell's side: what reached the session.
    struct Shell {
        var echoes = KeyEchoes()
        var handled = 0

        mutating func atTap(_ event: NSEvent, now: TimeInterval, answer: Bool = false) -> Bool {
            let key = MacKeyEvents.echoKey(event)
            if let first = echoes.copy(of: key, now: now, atTap: true) { return first }
            handled += 1
            echoes.answered(key, now: now, handled: answer, atTap: true)
            return answer
        }

        /// Nil: a copy, dropped (what it was answered: `dropped`); else answered `answer`.
        mutating func handedOver(_ event: NSEvent, now: TimeInterval, answer: Bool = true) -> (new: Bool, answered: Bool) {
            let key = MacKeyEvents.echoKey(event)
            if let first = echoes.copy(of: key, now: now) { return (false, first) }
            handled += 1
            echoes.answered(key, now: now, handled: answer)
            return (true, answer)
        }
    }

    /// The app's event of the tap's key, with 0x100, a time of its own, Caps Lock or the numeric pad's bit, or other
    /// characters: the tap's key again, dropped and answered as the tap answered it; the session had it once.
    @Test(arguments: keys)
    func theAppsEventOfTheTapsKeyIsDropped(_ key: Key) throws {
        let variants: [(String, String?, UInt, TimeInterval)] = [
            ("0x100 and its own time", nil, 0x100, 0.004), ("Caps Lock", nil, 0x100 | NSEvent.ModifierFlags.capsLock.rawValue, 0.002),
            ("the numeric pad's bit", nil, NSEvent.ModifierFlags.numericPad.rawValue, 0.003), ("other characters", "", 0x100, 0.005),
            ("no bit more, an earlier time", nil, 0, -0.002),
        ]
        for (name, characters, other, apart) in variants {
            let now = ProcessInfo.processInfo.systemUptime, time = now - 0.010
            var shell = Shell()
            let tap = try Self.atTap(key, time: time)
            let app = try Self.handedOver(key, time: time + apart, characters: characters, other: other)
            try #require(MacKeyEvents.echoKey(tap) != MacKeyEvents.echoKey(app), "\(name): the two events differ")
            let atTap = shell.atTap(tap, now: now)
            #expect(atTap == false)
            let answer = shell.handedOver(app, now: now + 0.006)
            #expect(!answer.new && answer.answered == false, "\(name): dropped, answered as at the tap: \(answer)")
            #expect(shell.handled == 1, "\(name): the session had it once: \(shell.handled)")
        }
    }

    /// A different key, or the same with ⇧ ⌃ ⌥ ⌘ other than the tap's, handed over after it: a key.
    @Test func aDifferentKeyOrModifierIsAKey() throws {
        let minus = Key(code: 0x1B, characters: "-")
        let others = [Key(code: 0x18, characters: "="), Key(code: 0x1B, characters: "_", flags: .shift),
                      Key(code: 0x1B, characters: "-", flags: .control), Key(code: 0x1B, characters: "–", flags: .option),
                      Key(code: 0x1B, characters: "-", flags: .command)]
        for other in others {
            let now = ProcessInfo.processInfo.systemUptime, time = now - 0.010
            var shell = Shell()
            let tap = try Self.atTap(minus, time: time), app = try Self.handedOver(other, time: time + 0.003)
            _ = shell.atTap(tap, now: now)
            let answer = shell.handedOver(app, now: now + 0.005)
            #expect(answer.new, "\(other.testDescription) after the tap's \"-\": a key")
        }
    }

    /// Two quick presses ("--", "ll"), each at the tap, then each handed over: two keys, each copy dropped.
    @Test func twoQuickPressesAreTwoKeys() throws {
        for key in [Key(code: 0x1B, characters: "-"), Key(code: 0x25, characters: "l")] {
            let now = ProcessInfo.processInfo.systemUptime, time = now - 0.100
            var shell = Shell()
            let taps = try [Self.atTap(key, time: time), Self.atTap(key, time: time + 0.040)]
            let apps = try [Self.handedOver(key, time: time + 0.002), Self.handedOver(key, time: time + 0.042)]
            _ = shell.atTap(taps[0], now: time + 0.001)
            let first = shell.handedOver(apps[0], now: time + 0.004)
            _ = shell.atTap(taps[1], now: time + 0.041)
            let second = shell.handedOver(apps[1], now: time + 0.044)
            #expect(!first.new && !second.new, "\(key.characters)\(key.characters): each copy dropped")
            #expect(shell.handled == 2, "\(key.characters)\(key.characters): two keys: \(shell.handled)")
        }
    }
}
