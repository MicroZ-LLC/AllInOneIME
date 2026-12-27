import AllInOneIMEMac
import CoreGraphics
import Testing

struct KeyTapNotReachedTests {
    private static let a: Int64 = 0, escape: Int64 = 53, returnKey: Int64 = 36, delete: Int64 = 51, space: Int64 = 49

    private func attached() -> KeyTapState {
        var state = KeyTapState()
        state.attach(wantsKeys: true)
        return state
    }

    @Test func aLetterTheMainThreadNeverGotToGoesOnToTheAppAheadOfTheNextOnes() {
        for (key, flags) in [(Self.a, UInt64(0)), (Self.a, CGEventFlags.maskShift.rawValue), (Self.space, 0)] {
            var state = attached()
            #expect(!state.notReached(keyCode: key, flags: flags, at: 10), "key \(key) flags \(flags) was kept: it is lost")
            #expect(state.takenKeys.isEmpty, "its key up would be kept too")
            #expect(state.order(keyCode: 1, flags: 0, since: 10.01, at: 10.01) == .follow, "the next letter must come after it")
        }
    }

    @Test func aPanelKeyOrShortcutTheMainThreadNeverGotToIsStillKept() {
        let kept: [(Int64, UInt64)] = [(Self.escape, 0), (Self.returnKey, 0), (Self.returnKey, CGEventFlags.maskShift.rawValue),
                                       (Self.delete, 0), (Self.a, CGEventFlags.maskCommand.rawValue),
                                       (Self.a, CGEventFlags.maskControl.rawValue), (Self.a, CGEventFlags.maskAlternate.rawValue)]
        for (key, flags) in kept {
            var state = attached()
            #expect(state.notReached(keyCode: key, flags: flags, at: 10), "key \(key) flags \(flags) went on to the app")
            #expect(state.takenKeys == [key])
        }
    }

    @Test func aKeyIsEitherHandledOrGivenUpNeverBoth() {
        let begun = MainTurn()
        #expect(begun.begin() && !begun.giveUp() && !begun.begin())
        let givenUp = MainTurn()
        #expect(givenUp.giveUp() && !givenUp.begin())
    }
}
