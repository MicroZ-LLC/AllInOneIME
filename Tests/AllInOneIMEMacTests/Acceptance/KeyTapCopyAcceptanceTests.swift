import AppKit
import Testing
import AllInOneIMECore
import AllInOneIMEMac

@MainActor @Suite(.serialized)
struct KeyTapCopyAcceptanceTests {
    struct Key: Sendable, CustomTestStringConvertible {
        var code: UInt16
        var characters: String
        var flags: NSEvent.ModifierFlags = []
        var testDescription: String { "\(characters.debugDescription) \(String(flags.rawValue, radix: 16))" }
    }

    nonisolated static let keys = [Key(code: 0x1B, characters: "-"), Key(code: 0x08, characters: "C", flags: .shift),
                       Key(code: 0x14, characters: "3"), Key(code: 0x25, characters: "l")]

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

    static func handedOver(_ key: Key, time: TimeInterval, characters: String? = nil,
                           other: UInt = 0x100) throws -> NSEvent {
        let typed = characters ?? key.characters
        return try #require(NSEvent.keyEvent(with: .keyDown, location: .zero,
                                             modifierFlags: NSEvent.ModifierFlags(rawValue: key.flags.rawValue | other),
                                             timestamp: time, windowNumber: 0, context: nil, characters: typed,
                                             charactersIgnoringModifiers: typed, isARepeat: false, keyCode: key.code))
    }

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

        mutating func handedOver(_ event: NSEvent, now: TimeInterval, answer: Bool = true) -> (new: Bool, answered: Bool) {
            let key = MacKeyEvents.echoKey(event)
            if let first = echoes.copy(of: key, now: now) { return (false, first) }
            handled += 1
            echoes.answered(key, now: now, handled: answer)
            return (true, answer)
        }
    }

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
