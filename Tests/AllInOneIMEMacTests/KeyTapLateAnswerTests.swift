import AllInOneIMEMac
import CoreGraphics
import Testing

struct KeyTapLateAnswerTests {
    private static let a: Int64 = 0, escape: Int64 = 53, returnKey: Int64 = 36, delete: Int64 = 51, space: Int64 = 49

    private func attached() -> KeyTapState {
        var state = KeyTapState()
        state.attach(wantsKeys: true)
        return state
    }

    @Test func aLetterTheMainThreadNeverGotToGoesOnToTheAppAheadOfTheNextOnes() {
        for (key, flags) in [(Self.a, UInt64(0)), (Self.a, CGEventFlags.maskShift.rawValue), (Self.space, 0)] {
            var state = attached()
            #expect(!state.answered(late: .neverBegun, keyCode: key, flags: flags, at: 10), "key \(key) flags \(flags) was kept: it is lost")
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
            #expect(state.answered(late: .neverBegun, keyCode: key, flags: flags, at: 10), "key \(key) flags \(flags) went on to the app")
            #expect(state.takenKeys == [key])
        }
    }

    @Test func aKeyStillBeingHandledIsKeptAndOneHandledJustInTimeKeepsItsAnswer() {
        var state = attached()
        #expect(state.answered(late: .running, keyCode: Self.a, flags: 0, at: 10), "it may be typed twice")
        #expect(state.answered(late: .ended(taken: true), keyCode: Self.a, flags: 0, at: 10))
        #expect(!state.answered(late: .ended(taken: false), keyCode: Self.escape, flags: 0, at: 10))
    }

    @Test func aKeyLeftAloneBeforeItsTurnIsNeverHandledAndOneBegunSaysThatItEndedLate() {
        let missed = MainTurn()
        #expect(missed.leaveAlone() == .neverBegun && !missed.begin())
        let slow = MainTurn()
        #expect(slow.begin() && slow.leaveAlone() == .running && slow.end(taken: false))
        let inTime = MainTurn()
        #expect(inTime.begin() && !inTime.end(taken: false) && inTime.leaveAlone() == .ended(taken: false))
    }
}
