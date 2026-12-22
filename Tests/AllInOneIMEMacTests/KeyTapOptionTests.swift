import AllInOneIMEMac
import CoreGraphics
import Testing

struct KeyTapOptionTests {
    static let option = CGEventFlags.maskAlternate.rawValue, shift = CGEventFlags.maskShift.rawValue

    private func attached(takesOption: Bool) -> KeyTapState {
        var state = KeyTapState()
        state.attach()
        state.takesOption = takesOption
        return state
    }

    @Test(arguments: [58, 61] as [Int64])
    func optionAloneIsAskedAboutWhileThePanelTakesIt(_ key: Int64) {
        var state = attached(takesOption: true)
        #expect(state.routeModifier(keyCode: key, flags: Self.option) == .askMain)
        var without = attached(takesOption: false)
        #expect(without.routeModifier(keyCode: key, flags: Self.option) == .pass)
    }

    @Test func optionWithShiftAndOtherModifiersPass() {
        var state = attached(takesOption: true)
        #expect(state.routeModifier(keyCode: 58, flags: Self.option | Self.shift) == .pass)
        #expect(state.routeModifier(keyCode: 56, flags: Self.shift) == .pass)
    }

    @Test func theReleaseOfATakenPressIsAskedAboutAfterThePanelCloses() {
        var state = attached(takesOption: true)
        state.tookOption(keyCode: 58)
        state.takesOption = false
        #expect(state.routeModifier(keyCode: 58, flags: 0) == .askMain)
        #expect(state.routeModifier(keyCode: 58, flags: 0) == .pass)
    }
}
