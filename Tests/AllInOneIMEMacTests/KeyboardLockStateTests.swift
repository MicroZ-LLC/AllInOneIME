import AllInOneIMEMac
import AppKit
import CoreGraphics
import Testing

struct KeyboardLockStateTests {
    static let a: Int64 = 0, returnKey: Int64 = 36, leftCommand: Int64 = 55, leftShift: Int64 = 56, capsLock: Int64 = 57, globe: Int64 = 63
    static let fn = CGEventFlags.maskSecondaryFn.rawValue

    private final class Lock {
        private var state: KeyboardLockState
        init(capsLockIsOn: Bool = false, keysDown: Set<Int64> = []) { state = KeyboardLockState(capsLockIsOn: capsLockIsOn, keysDown: keysDown) }
        @discardableResult
        func hold(at now: TimeInterval) -> Bool { state.hold(at: now) }
        func letGo() { state.letGo() }
        func takes(_ key: KeyboardLockState.Key, at now: TimeInterval) -> Bool { state.takes(key, at: now) }
        func flagsBeforeTheLock(_ flags: UInt64, at now: TimeInterval) -> UInt64 { state.flagsBeforeTheLock(flags, at: now) }
    }

    private func locked(at now: TimeInterval = 0, keysDown: Set<Int64> = []) -> Lock {
        let state = Lock(keysDown: keysDown)
        state.hold(at: now)
        return state
    }

    @Test func nothingIsTakenBeforeTheLockAndAfterIt() {
        let state = Lock()
        #expect(!state.takes(.down(.key(Self.a), repeats: false), at: 0))
        state.hold(at: 0)
        #expect(state.takes(.down(.key(Self.a), repeats: false), at: 0))
        state.letGo()
        #expect(!state.takes(.down(.key(Self.a), repeats: false), at: 0))
        #expect(!state.takes(.down(.special(0), repeats: false), at: 0))
    }

    @Test func aKeyIsTakenWithItsRepeatsAndItsRelease() {
        let state = locked()
        #expect(state.takes(.down(.key(Self.a), repeats: false), at: 0))
        #expect(state.takes(.down(.key(Self.a), repeats: true), at: 1))
        #expect(state.takes(.up(.key(Self.a)), at: 1))
    }

    @Test func aKeyHeldWhenTheLockBeginsIsReleasedInItsApp() {
        let state = locked()
        #expect(state.takes(.down(.key(Self.returnKey), repeats: true), at: 0))
        #expect(!state.takes(.up(.key(Self.returnKey)), at: 0))
        #expect(!state.takes(.modifier(Self.leftCommand, flags: 0), at: 0))
    }

    @Test func aKeyHeldFromBeforeIsReleasedInItsAppThoughAnotherKeyboardPressesItToo() {
        let state = locked(keysDown: [Self.a])
        #expect(state.takes(.down(.key(Self.a), repeats: false), at: 0))
        #expect(!state.takes(.up(.key(Self.a)), at: 0))
        #expect(state.takes(.up(.key(Self.a)), at: 0))
        #expect(state.takes(.down(.key(Self.a), repeats: false), at: 0))
        #expect(state.takes(.up(.key(Self.a)), at: 0))
    }

    @Test(arguments: [.key(0), .special(0)] as [KeyboardLockState.Button])
    func aKeyPressedOnTwoKeyboardsIsTakenWithBothReleases(_ button: KeyboardLockState.Button) {
        let state = locked()
        for _ in 0..<2 { #expect(state.takes(.down(button, repeats: false), at: 0)) }
        for _ in 0..<2 { #expect(state.takes(.up(button), at: 0)) }
        #expect(!state.takes(.up(button), at: 0))
    }

    @Test func aShiftHeldFromBeforeStaysSeenThoughAnotherKeyboardPressesItToo() {
        let state = locked(keysDown: [Self.leftShift]), shift = CGEventFlags.maskShift.rawValue | (Self.sides[Self.leftShift] ?? 0)
        #expect(state.takes(.modifier(Self.leftShift, flags: shift), at: 0))
        #expect(state.flagsBeforeTheLock(shift, at: 0) == shift)
        #expect(!state.takes(.modifier(Self.leftShift, flags: 0), at: 0))
    }

    @Test func theGlobeKeyIsTakenDownAndUp() {
        let state = locked()
        for _ in 0..<2 {
            #expect(state.takes(.modifier(Self.globe, flags: Self.fn), at: 0))
            #expect(state.takes(.modifier(Self.globe, flags: 0), at: 0))
        }
        #expect(!state.takes(.modifier(Self.globe, flags: 0), at: 0))
    }

    @Test(arguments: [(55, 54, CGEventFlags.maskCommand), (56, 60, .maskShift), (58, 61, .maskAlternate), (59, 62, .maskControl)] as [(Int64, Int64, CGEventFlags)])
    func theAppSeesOnlyTheModifiersHeldFromBeforeHoweverTheyArePressed(_ left: Int64, _ right: Int64, _ flag: CGEventFlags) {
        func flags(_ down: Set<Int64>) -> UInt64 { down.isEmpty ? 0 : down.reduce(flag.rawValue) { $0 | (Self.sides[$1] ?? 0) } }
        let starts: [Set<Int64>] = [[], [left], [right], [left, right]]
        for before in starts {
            for presses in 0..<64 {
                let state = locked(keysDown: before)
                var down = before, seen = before
                for step in 0..<6 {
                    let key = presses >> step & 1 == 0 ? left : right
                    let isPress = down.insert(key).inserted
                    if !isPress { down.remove(key) }
                    let taken = state.takes(.modifier(key, flags: flags(down)), at: 0)
                    #expect(taken == (seen.remove(key) == nil))
                    #expect(state.flagsBeforeTheLock(flags(down), at: 0) == flags(seen))
                }
            }
        }
    }

    private static let sides: [Int64: UInt64] = [55: 0x08, 54: 0x10, 56: 0x02, 60: 0x04, 58: 0x20, 61: 0x40, 59: 0x01, 62: 0x2000]

    @Test func capsLockIsTaken() {
        let state = locked()
        #expect(state.takes(.modifier(Self.capsLock, flags: CGEventFlags.maskAlphaShift.rawValue), at: 0))
        #expect(state.takes(.modifier(Self.capsLock, flags: 0), at: 0))
    }

    @Test(arguments: [true, false])
    func aCapsLockPressedDuringTheLockIsNotSeenInARelease(wasOn: Bool) {
        let state = Lock(capsLockIsOn: wasOn), capsLock = CGEventFlags.maskAlphaShift.rawValue
        state.hold(at: 0)
        for flags in [0, capsLock] {
            #expect(state.flagsBeforeTheLock(flags, at: 0) == (wasOn ? capsLock : 0))
            #expect(state.flagsBeforeTheLock(flags, at: KeyboardLockState.heldWithoutNews) == flags)
        }
    }

    @Test func aSpecialKeyIsTakenDownAndUpButReleasedInItsAppWhenHeldFromBefore() {
        let state = locked()
        #expect(state.takes(.down(.special(0), repeats: true), at: 0))
        #expect(!state.takes(.up(.special(0)), at: 0))
        #expect(state.takes(.down(.special(0), repeats: false), at: 0))
        #expect(!state.takes(.up(.special(1)), at: 0))
        #expect(state.takes(.up(.special(0)), at: 0))
    }

    @Test func aSpecialKeyHeldFromBeforeIsReleasedInItsAppThoughAnotherKeyboardPressesItToo() {
        let state = locked()
        #expect(state.takes(.down(.special(0), repeats: true), at: 0))
        #expect(state.takes(.down(.special(0), repeats: false), at: 0))
        #expect(!state.takes(.up(.special(0)), at: 0))
        #expect(state.takes(.up(.special(0)), at: 0))
    }

    @Test func theKeysComeBackByThemselvesWhenTheMainThreadStopsSayingGoOn() {
        let state = locked(at: 100)
        let limit = KeyboardLockState.heldWithoutNews
        #expect(state.takes(.down(.key(Self.a), repeats: false), at: 100 + limit - 0.1))
        #expect(!state.takes(.down(.key(Self.a), repeats: false), at: 100 + limit))
    }

    @Test func aLockThatRanOutIsOverSoThatNoReleaseIsTakenFromAPressTheAppGot() {
        let state = locked(at: 100), shift = CGEventFlags.maskShift.rawValue
        #expect(state.takes(.modifier(Self.leftShift, flags: shift), at: 100))
        #expect(state.hold(at: 104))
        #expect(!state.takes(.modifier(Self.leftShift, flags: 0), at: 117))
        #expect(!state.takes(.modifier(Self.leftShift, flags: shift), at: 117))
        #expect(!state.hold(at: 118))
        #expect(!state.takes(.modifier(Self.leftShift, flags: 0), at: 118))
    }

    @Test func eventsAreReadAsTheirKeys() throws {
        let down = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 36, keyDown: true))
        #expect(KeyboardLockState.Key(.keyDown, down) == .down(.key(36), repeats: false))
        down.setIntegerValueField(.keyboardEventAutorepeat, value: 1)
        #expect(KeyboardLockState.Key(.keyDown, down) == .down(.key(36), repeats: true))
        #expect(KeyboardLockState.Key(.keyUp, down) == .up(.key(36)))
    }

    @Test(arguments: [(Int16(8), 0, 0xA00, .down(.special(0), repeats: false)), (8, 1, 0xA01, .down(.special(1), repeats: true)), (8, 16, 0xB00, .up(.special(16))),
                      (8, 6, 0xA00, nil), (7, 0, 0xA00, nil), (1, 0, 0xA00, nil)] as [(Int16, Int, Int, KeyboardLockState.Key?)])
    func volumeAndPlayAreReadButNotThePowerKeyOrTheMouse(_ subtype: Int16, _ key: Int, _ state: Int, _ read: KeyboardLockState.Key?) throws {
        let event = try #require(NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                                                    context: nil, subtype: subtype, data1: key << 16 | state, data2: -1)?.cgEvent)
        #expect(KeyboardLockState.Key(event.type, event) == read)
    }
}
