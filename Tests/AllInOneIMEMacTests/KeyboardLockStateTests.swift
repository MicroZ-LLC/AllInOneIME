import AllInOneIMEMac
import AppKit
import CoreGraphics
import Testing

struct KeyboardLockStateTests {
    static let a: Int64 = 0, returnKey: Int64 = 36, leftCommand: Int64 = 55, leftShift: Int64 = 56, capsLock: Int64 = 57, globe: Int64 = 63
    static let command = CGEventFlags.maskCommand.rawValue, fn = CGEventFlags.maskSecondaryFn.rawValue

    private func locked(at now: TimeInterval = 0) -> KeyboardLockState {
        var state = KeyboardLockState()
        state.hold(at: now)
        return state
    }

    @Test func nothingIsTakenBeforeTheLockAndAfterIt() {
        var state = KeyboardLockState()
        #expect(!state.takes(.down(Self.a, repeats: false), at: 0))
        state.hold(at: 0)
        #expect(state.takes(.down(Self.a, repeats: false), at: 0))
        state.letGo()
        #expect(!state.takes(.down(Self.a, repeats: false), at: 0))
        #expect(!state.takes(.special, at: 0))
    }

    @Test func aKeyIsTakenWithItsRepeatsAndItsRelease() {
        var state = locked()
        #expect(state.takes(.down(Self.a, repeats: false), at: 0))
        #expect(state.takes(.down(Self.a, repeats: true), at: 1))
        #expect(state.takes(.up(Self.a), at: 1))
    }

    @Test func aKeyHeldWhenTheLockBeginsIsReleasedInItsApp() {
        var state = locked()
        #expect(state.takes(.down(Self.returnKey, repeats: true), at: 0))
        #expect(!state.takes(.up(Self.returnKey), at: 0))
        #expect(!state.takes(.modifier(Self.leftCommand, flags: 0), at: 0))
    }

    @Test(arguments: [(leftCommand, command), (leftShift, CGEventFlags.maskShift.rawValue), (globe, fn)])
    func aModifierIsTakenDownAndUp(_ key: Int64, _ flag: UInt64) {
        var state = locked()
        for _ in 0..<2 {
            #expect(state.takes(.modifier(key, flags: flag), at: 0))
            #expect(state.takes(.modifier(key, flags: 0), at: 0))
        }
    }

    @Test func capsLockAndTheSpecialKeysAreTaken() {
        var state = locked()
        #expect(state.takes(.modifier(Self.capsLock, flags: CGEventFlags.maskAlphaShift.rawValue), at: 0))
        #expect(state.takes(.modifier(Self.capsLock, flags: 0), at: 0))
        #expect(state.takes(.special, at: 0))
    }

    @Test func theKeysComeBackByThemselvesWhenTheMainThreadStopsSayingGoOn() {
        var state = locked(at: 100)
        let limit = KeyboardLockState.heldWithoutNews
        #expect(state.takes(.down(Self.a, repeats: false), at: 100 + limit - 0.1))
        #expect(!state.takes(.down(Self.a, repeats: false), at: 100 + limit))
        state.hold(at: 100 + limit)
        #expect(state.takes(.down(Self.a, repeats: false), at: 100 + limit + 1))
    }

    @Test func eventsAreReadAsTheirKeys() throws {
        let down = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 36, keyDown: true))
        #expect(KeyboardLockState.Key(.keyDown, down) == .down(36, repeats: false))
        down.setIntegerValueField(.keyboardEventAutorepeat, value: 1)
        #expect(KeyboardLockState.Key(.keyDown, down) == .down(36, repeats: true))
        #expect(KeyboardLockState.Key(.keyUp, down) == .up(36))
    }

    @Test(arguments: [(Int16(8), 0, true), (8, 6, false), (7, 0, false), (1, 0, false)])
    func volumeAndPlayAreTakenButNotThePowerKeyOrTheMouse(_ subtype: Int16, _ key: Int, _ taken: Bool) throws {
        let event = try #require(NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                                                    context: nil, subtype: subtype, data1: key << 16 | 0xA00, data2: -1)?.cgEvent)
        #expect((KeyboardLockState.Key(event.type, event) == .special) == taken)
    }
}
