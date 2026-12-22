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

    static let a: Int64 = 0, leftShift: Int64 = 56, leftCommand: Int64 = 55
    static let command = CGEventFlags.maskCommand.rawValue

    private func holding(_ key: Int64, wantsKeys: Bool = true) -> KeyTapState {
        var state = attached(takesOption: true)
        state.wantsKeys = wantsKeys
        #expect(state.routeModifier(keyCode: key, flags: Self.option) == .askMain)
        state.tookOption(keyCode: key)
        return state
    }

    @Test(arguments: [58, 61] as [Int64])
    func aPlainTapReachesNoApp(_ key: Int64) {
        var state = holding(key)
        #expect(state.routeModifier(keyCode: key, flags: 0) == .askMain)
        #expect(state.takenOptions.isEmpty)
        #expect(state.routeModifier(keyCode: key, flags: Self.option) == .askMain)
        state.tookOption(keyCode: key)
        #expect(state.routeModifier(keyCode: key, flags: 0) == .askMain)
    }

    @Test(arguments: [58, 61] as [Int64])
    func theReleasePassesAfterALetterTheMainThreadLetThrough(_ key: Int64) {
        var state = holding(key)
        #expect(state.route(keyDown: true, keyCode: Self.a, flags: Self.option) == .askMain)
        state.takesOption = false
        #expect(state.route(keyDown: false, keyCode: Self.a, flags: Self.option) == .pass)
        #expect(state.routeModifier(keyCode: key, flags: 0) == .pass)
    }

    @Test func theReleasePassesAfterALetterPassedAtOnce() {
        var state = holding(58, wantsKeys: false)
        #expect(state.route(keyDown: true, keyCode: Self.a, flags: Self.option) == .pass)
        #expect(state.routeModifier(keyCode: 58, flags: 0) == .pass)
    }

    @Test func theReleasePassesAfterAKeyUpCarryingOption() {
        var state = holding(58)
        #expect(state.route(keyDown: false, keyCode: Self.a, flags: Self.option) == .pass)
        #expect(state.routeModifier(keyCode: 58, flags: 0) == .pass)
    }

    @Test(arguments: [58, 61] as [Int64])
    func theReleasePassesAfterShiftWentDownAndUpFirst(_ key: Int64) {
        var state = holding(key)
        #expect(state.routeModifier(keyCode: Self.leftShift, flags: Self.option | Self.shift) == .pass)
        #expect(state.routeModifier(keyCode: Self.leftShift, flags: Self.option) == .pass)
        #expect(state.routeModifier(keyCode: key, flags: 0) == .pass)
    }

    @Test func theReleasePassesWhileShiftIsStillHeld() {
        var state = holding(58)
        #expect(state.routeModifier(keyCode: Self.leftShift, flags: Self.option | Self.shift) == .pass)
        #expect(state.routeModifier(keyCode: 58, flags: Self.shift) == .pass)
    }

    @Test func theReleasePassesAfterCommandCarryingOption() {
        var state = holding(58)
        #expect(state.routeModifier(keyCode: Self.leftCommand, flags: Self.option | Self.command) == .pass)
        #expect(state.routeModifier(keyCode: Self.leftCommand, flags: Self.option) == .pass)
        #expect(state.routeModifier(keyCode: 58, flags: 0) == .pass)
    }

    @Test func theNextPlainTapIsTakenAgain() {
        var state = holding(58)
        #expect(state.routeModifier(keyCode: Self.leftShift, flags: Self.option | Self.shift) == .pass)
        _ = state.routeModifier(keyCode: Self.leftShift, flags: Self.option)
        _ = state.routeModifier(keyCode: 58, flags: 0)
        #expect(state.routeModifier(keyCode: 58, flags: Self.option) == .askMain)
        state.tookOption(keyCode: 58)
        #expect(state.routeModifier(keyCode: 58, flags: 0) == .askMain)
    }

    @Test func aKeyWithoutOptionLeavesTheTakenPressAlone() {
        var state = holding(58, wantsKeys: false)
        #expect(state.route(keyDown: false, keyCode: Self.a, flags: 0) == .pass)
        #expect(state.routeModifier(keyCode: 58, flags: 0) == .askMain)
    }
}
