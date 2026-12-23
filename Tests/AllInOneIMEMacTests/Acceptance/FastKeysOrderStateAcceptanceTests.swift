import AllInOneIMEMac
import CoreGraphics
import Foundation
import Testing

@Suite
struct FastKeysOrderStateAcceptanceTests {
    typealias Keys = AuditEKeyTapTests
    typealias Order = KeyTapState.Order
    typealias Pressed = (name: String, key: Int64, flags: UInt64)

    static let limit: TimeInterval = 0.15
    static let start: TimeInterval = 1_000
    static let space: Int64 = 49, one: Int64 = 18, b: Int64 = 11
    static let device: UInt64 = Keys.nonCoalesced | 0x8
    static let keypad = CGEventFlags.maskNumericPad.rawValue | Keys.nonCoalesced
    static let arrowBits = keypad | CGEventFlags.maskSecondaryFn.rawValue

    static let typed: [Pressed] = [
        ("a", Keys.a, 0), ("⇧a", Keys.a, Keys.shift), ("⇪a", Keys.a, Keys.capsLock), ("a with device bits", Keys.a, device),
        ("v", Keys.v, 0), ("1", one, 0), ("⇧2", 19, Keys.shift), ("comma", 43, 0), ("period", 47, 0), ("keypad 5", 87, keypad),
        ("Space", space, 0), ("⇧Space", space, Keys.shift),
    ]
    static let waiting: [Pressed] = [
        ("Return", Keys.returnKey), ("Enter", 76), ("Esc", Keys.escape), ("Tab", Keys.tab), ("←", 123), ("→", Keys.right),
        ("↓", Keys.down), ("↑", Keys.up), ("Backspace", 51), ("forward delete", 117), ("Home", 115), ("End", 119),
        ("Page Up", 116), ("Page Down", 121),
    ].flatMap { (name: String, key: Int64) -> [Pressed] in
        [(name, key, 0), ("⇧" + name, key, Keys.shift), (name + " with the keypad's bits", key, arrowBits)]
    }
    static let shortcuts: [Pressed] = [
        ("⌘V", Keys.v, Keys.command), ("⌃V", Keys.v, Keys.control), ("⌃V with device bits", Keys.v, Keys.realControl),
        ("⌥1", one, Keys.option), ("⌥Space", space, Keys.option), ("⌘Return", Keys.returnKey, Keys.command),
        ("⌃Tab", Keys.tab, Keys.control), ("⌥↓", Keys.down, Keys.option | arrowBits), ("⇧⌘Z", 6, Keys.shift | Keys.command),
        ("⌃⌥Space", space, Keys.control | Keys.option),
    ]

    enum WentOn: String, CaseIterable {
        case letPass = "let pass", refused = "refused by the main thread", followed = "gone on behind another"
    }

    private func attached() -> KeyTapState { Keys.attached(wantsKeys: true) }

    private func letPass(_ key: Int64, flags: UInt64 = 0, after seconds: TimeInterval, in state: inout KeyTapState,
                         sourceLocation: SourceLocation = #_sourceLocation) throws {
        let shown = state.wantsKeys
        state.wantsKeys = false
        try #require(state.route(keyDown: true, keyCode: key, flags: flags) == .pass, "the premise (key \(key) passes)",
                     sourceLocation: sourceLocation)
        state.wentOn(keyCode: key, flags: flags, at: Self.start + seconds)
        state.wantsKeys = shown
    }

    private func ask(_ key: Int64, flags: UInt64 = 0, answer: Bool?, after seconds: TimeInterval, in state: inout KeyTapState,
                     sourceLocation: SourceLocation = #_sourceLocation) throws {
        try #require(state.route(keyDown: true, keyCode: key, flags: flags) == .askMain, "the premise (key \(key) is asked for)",
                     sourceLocation: sourceLocation)
        let kept = state.answered(answer, keyCode: key, flags: flags, at: Self.start + seconds)
        #expect(kept == (answer != false), "key \(key), the answer \(String(describing: answer)): \(kept ? "kept" : "goes on")",
                sourceLocation: sourceLocation)
    }

    private func order(_ pressed: Pressed = ("Esc", Keys.escape, 0), at press: TimeInterval, seen seconds: TimeInterval? = nil,
                       in state: inout KeyTapState) -> Order {
        state.order(keyCode: pressed.key, flags: pressed.flags, since: Self.start + press, at: Self.start + (seconds ?? press))
    }

    private func waits(_ order: Order, _ seconds: TimeInterval) -> Bool {
        if case let .wait(rest) = order { abs(rest - seconds) < 0.000_1 } else { false }
    }

    private func goesOn(_ key: Int64, _ way: WentOn, at seconds: TimeInterval, in state: inout KeyTapState,
                        sourceLocation: SourceLocation = #_sourceLocation) throws {
        switch way {
        case .letPass: try letPass(key, after: seconds, in: &state, sourceLocation: sourceLocation)
        case .refused: try ask(key, answer: false, after: seconds, in: &state, sourceLocation: sourceLocation)
        case .followed:
            try letPass(Keys.v, after: seconds - 0.1, in: &state, sourceLocation: sourceLocation)
            try #require(order(("a letter", key, 0), at: seconds, in: &state) == .follow, "the premise (it follows)", sourceLocation: sourceLocation)
            state.handedOver(keyCode: Keys.v)
        }
    }

    @Test func withNothingOnItsWayEveryKeyIsAskedForAtOnce() throws {
        for pressed in Self.typed + Self.waiting + Self.shortcuts {
            var state = attached()
            #expect(order(pressed, at: 0, in: &state) == .ask, "\(pressed.name)")
            state.handedOver(keyCode: Keys.a)
            #expect(order(pressed, at: 0.01, in: &state) == .ask, "\(pressed.name), after a key that came unannounced")
            for way in WentOn.allCases {
                var come = attached()
                try goesOn(Keys.a, way, at: 0, in: &come)
                come.handedOver(keyCode: Keys.a)
                #expect(order(pressed, at: 0.01, in: &come) == .ask, "\(pressed.name), after a key \(way.rawValue) has come")
            }
        }
    }

    @Test func aKeyThatWentOnMoreThan150MillisecondsBeforeThePressDoesNotCount() throws {
        for way in WentOn.allCases {
            var state = attached()
            try goesOn(Keys.a, way, at: 0, in: &state)
            for pressed in Self.typed + Self.waiting + Self.shortcuts {
                for seconds in [0.1501, 0.2, 1, 3_600] {
                    var late = state
                    let seen = order(pressed, at: seconds, in: &late)
                    #expect(seen == .ask, "\(pressed.name) \(seconds) s after a key \(way.rawValue): \(seen)")
                }
                var soon = state
                #expect(order(pressed, at: 0.149, in: &soon) != .ask, "\(pressed.name) 0.149 s after a key \(way.rawValue)")
            }
        }
    }

    @Test func theTimeOfThePressCountsNotTheTimeItIsLookedAt() throws {
        for pressed in Self.typed + Self.waiting + Self.shortcuts {
            var state = attached()
            try letPass(Keys.a, after: 0, in: &state)
            let seen = order(pressed, at: 0.1, seen: 0.3, in: &state)
            let wanted = Self.shortcuts.contains { $0.name == pressed.name } ? Order.ask : .follow
            #expect(seen == wanted, "\(pressed.name), pressed 0.1 s after the letter and looked at 0.3 s after it: \(seen)")
        }
    }

    @Test func whatIsTypedFollowsAKeyOnItsWayAtOnce() throws {
        for way in WentOn.allCases {
            for pressed in Self.typed {
                for seconds in [0, 0.05, 0.149] {
                    var state = attached()
                    try goesOn(Self.b, way, at: 0, in: &state)
                    let seen = order(pressed, at: seconds, in: &state)
                    #expect(seen == .follow, "\(pressed.name) \(seconds) s after a key \(way.rawValue): \(seen)")
                }
            }
        }
    }

    @Test func aKeyThatFollowedIsOnItsWayItself() throws {
        for pressed in Self.typed where pressed.key != Keys.a {
            var state = attached()
            try letPass(Keys.a, after: 0, in: &state)
            #expect(order(pressed, at: 0.1, in: &state) == .follow, "\(pressed.name)")
            state.handedOver(keyCode: Keys.a)
            #expect(waits(order(at: 0.11, in: &state), 0.14), "\(pressed.name) has not come: Esc waits for it")
            #expect(order(("b", Self.b, 0), at: 0.12, in: &state) == .follow, "\(pressed.name) has not come: a letter follows it")
            state.handedOver(keyCode: pressed.key)
            #expect(waits(order(at: 0.13, in: &state), 0.14), "\(pressed.name) has come, the letter behind it has not")
            state.handedOver(keyCode: Self.b)
            #expect(order(at: 0.14, in: &state) == .ask, "\(pressed.name): all have come")
        }
    }

    @Test func lettersFollowEachOtherHoweverLongTheAppHandsNothingOver() throws {
        for pause in [0, 0.001, 0.03, 0.14] {
            var state = attached()
            try letPass(Keys.a, after: 0, in: &state)
            for index in 1...200 {
                let seen = order(Self.typed[index % Self.typed.count], at: Double(index) * pause, in: &state)
                try #require(seen == .follow, "key \(index), \(pause) s apart: \(seen)")
            }
        }
    }

    @Test func aKeyForThePanelWaitsUntilAllHaveCome() throws {
        for pressed in Self.waiting {
            for (first, second) in [(WentOn.letPass, WentOn.letPass), (.letPass, .refused), (.refused, .letPass), (.refused, .refused)] {
                var state = attached()
                try goesOn(Keys.a, first, at: 0, in: &state)
                try goesOn(Self.space, second, at: 0.05, in: &state)
                let said = "\(pressed.name) after a key \(first.rawValue) and one \(second.rawValue)"
                #expect(waits(order(pressed, at: 0.06, in: &state), 0.14), "\(said): it waits for the last of them")
                state.handedOver(keyCode: Keys.a)
                #expect(waits(order(pressed, at: 0.06, seen: 0.07, in: &state), 0.13), "\(said): the second has not come")
                state.handedOver(keyCode: Self.space)
                #expect(order(pressed, at: 0.06, seen: 0.08, in: &state) == .ask, "\(said): both have come")
            }
        }
    }

    @Test func aKeyForThePanelGoesOnBehindTheLetterWhenTheTimeIsOver() throws {
        for pressed in Self.waiting {
            for oneCame in [false, true] {
                var state = attached()
                try letPass(Keys.a, after: 0, in: &state)
                try letPass(Self.space, after: 0.02, in: &state)
                if oneCame { state.handedOver(keyCode: Keys.a) }
                let said = "\(pressed.name), one of two has come: \(oneCame)"
                #expect(waits(order(pressed, at: 0.03, in: &state), 0.14), "\(said)")
                #expect(waits(order(pressed, at: 0.03, seen: 0.169, in: &state), 0.001), "\(said)")
                let over = order(pressed, at: 0.03, seen: 0.1701, in: &state)
                #expect(over == .follow, "\(said): its time is over, and it is \(over)")
                #expect(order(("b", Self.b, 0), at: 0.18, in: &state) == .follow, "\(said): a letter behind it follows")
                #expect(waits(order(at: 0.19, in: &state), 0.14), "\(said): Esc waits for that letter")
            }
        }
    }

    @Test func aKeyThatWentOnWhenItsTimeWasOverIsOnItsWayForTheNext() throws {
        for pressed in Self.waiting where pressed.key != Keys.escape {
            var state = attached()
            try letPass(Keys.a, after: 0, in: &state)
            #expect(order(pressed, at: 0.01, seen: 0.151, in: &state) == .follow, "\(pressed.name)")
            state.handedOver(keyCode: Keys.a)
            #expect(waits(order(at: 0.161, in: &state), 0.14), "\(pressed.name) has not come: Esc waits for it")
            state.handedOver(keyCode: pressed.key)
            #expect(order(at: 0.17, in: &state) == .ask, "\(pressed.name) has come")
        }
    }

    @Test func aShortcutWaitsTooAndIsAskedForWhenTheTimeIsOver() throws {
        for pressed in Self.shortcuts {
            for way in WentOn.allCases {
                var state = attached()
                try goesOn(Keys.a, way, at: 0, in: &state)
                let said = "\(pressed.name) after a key \(way.rawValue)"
                #expect(waits(order(pressed, at: 0.01, in: &state), 0.14), "\(said)")
                #expect(waits(order(pressed, at: 0.01, seen: 0.149, in: &state), 0.001), "\(said)")
                var come = state
                come.handedOver(keyCode: Keys.a)
                #expect(order(pressed, at: 0.01, seen: 0.05, in: &come) == .ask, "\(said): the key has come")
                let over = order(pressed, at: 0.01, seen: 0.1501, in: &state)
                #expect(over == .ask, "\(said): its time is over, and it is \(over)")
                #expect(order(at: 0.16, in: &state) == .ask, "\(said): asked for, it is not on its way")
            }
        }
    }

    @Test func aKeyWithCommandOrControlIsNeverOnItsWay() throws {
        for pressed in Self.shortcuts where pressed.flags & (Keys.command | Keys.control) != 0 {
            for refused in [false, true] {
                var state = attached()
                func shortcutGoesOn(at seconds: TimeInterval) throws {
                    if refused {
                        try ask(pressed.key, flags: pressed.flags, answer: false, after: seconds, in: &state)
                    } else {
                        state.wentOn(keyCode: pressed.key, flags: pressed.flags, at: Self.start + seconds)
                    }
                }
                let said = "\(pressed.name), refused \(refused)"
                try shortcutGoesOn(at: 0)
                #expect(order(at: 0, in: &state) == .ask, "\(said): Esc")
                #expect(order(("a", Keys.a, 0), at: 0, in: &state) == .ask, "\(said): a letter")
                try letPass(Keys.a, after: 0.01, in: &state)
                try shortcutGoesOn(at: 0.05)
                #expect(waits(order(at: 0.05, in: &state), 0.11), "\(said): only the letter before it is waited for")
                state.handedOver(keyCode: Keys.a)
                #expect(order(at: 0.06, in: &state) == .ask, "\(said): the letter has come")
            }
        }
    }

    @Test func aKeyThatIsKeptOrGetsNoAnswerIsNotOnItsWay() throws {
        for answer in [true, nil] {
            var state = attached()
            try ask(Keys.a, answer: answer, after: 0, in: &state)
            let said = "the answer \(String(describing: answer))"
            #expect(order(at: 0, in: &state) == .ask && order(("b", Self.b, 0), at: 0, in: &state) == .ask, "\(said)")
            #expect(state.route(keyDown: false, keyCode: Keys.a, flags: 0) == .take, "\(said): its key-up reaches the app")
            #expect(state.route(keyDown: false, keyCode: Keys.a, flags: 0) == .pass, "\(said): a second key-up")
        }
    }

    @Test func theKeyUpOfAKeyThatWentOnPassesAndChangesNothing() throws {
        for way in WentOn.allCases {
            var state = attached()
            try goesOn(Keys.a, way, at: 0, in: &state)
            #expect(state.route(keyDown: false, keyCode: Keys.a, flags: 0) == .pass, "a key \(way.rawValue): its key-up is kept from the app")
            #expect(waits(order(at: 0.01, in: &state), 0.14), "a key \(way.rawValue): the key-up ended the wait")
            #expect(state.takenKeys.isEmpty, "a key \(way.rawValue): \(state.takenKeys)")
        }
        var state = attached()
        try letPass(Keys.a, after: 0, in: &state)
        #expect(order(at: 0.01, seen: 0.1501, in: &state) == .follow)
        #expect(state.route(keyDown: false, keyCode: Keys.escape, flags: 0) == .pass, "Esc went on, and its key-up is kept from the app")
    }

    @Test func theSameKeyTwiceMustComeTwice() throws {
        var state = attached()
        try letPass(Keys.a, after: 0, in: &state)
        #expect(order(("a", Keys.a, 0), at: 0.03, in: &state) == .follow)
        state.handedOver(keyCode: Keys.a)
        #expect(waits(order(at: 0.05, in: &state), 0.13), "the second press has not come")
        state.handedOver(keyCode: Keys.a)
        #expect(order(at: 0.06, in: &state) == .ask)
    }

    @Test func aLaterKeyThatHasComeEndsTheWaitForAnEarlierOneAndAnotherKeyEndsNone() throws {
        var state = attached()
        try letPass(Keys.a, after: 0, in: &state)
        try letPass(Self.space, after: 0.01, in: &state)
        #expect(order(("v", Keys.v, 0), at: 0.02, in: &state) == .follow)
        state.handedOver(keyCode: Self.one)
        #expect(waits(order(at: 0.03, in: &state), 0.14), "1 has come, which was not on its way")
        state.handedOver(keyCode: Self.space)
        #expect(waits(order(at: 0.03, in: &state), 0.14), "the third has not come")
        state.handedOver(keyCode: Keys.v)
        #expect(order(at: 0.04, in: &state) == .ask, "the last has come")
    }

    @Test func attachAndDetachForgetWhatWasOnItsWay() throws {
        for way in WentOn.allCases {
            for pressed in Self.typed + Self.waiting {
                let said = "\(pressed.name) after a key \(way.rawValue)"
                var other = attached()
                try goesOn(Keys.a, way, at: 0, in: &other)
                other.attach(wantsKeys: true)
                #expect(order(pressed, at: 0.01, in: &other) == .ask, "\(said): another field has the keys now")

                var detached = attached()
                try goesOn(Keys.a, way, at: 0, in: &detached)
                detached.detach()
                detached.wentOn(keyCode: Keys.a, flags: 0, at: Self.start + 0.01)
                detached.attach(wantsKeys: true)
                #expect(order(pressed, at: 0.02, in: &detached) == .ask, "\(said): attached again")
            }
        }
    }

    @Test func anAnswerThatComesWhileDetachedCountsForNothing() throws {
        for answer in [false, true, nil] {
            var state = attached()
            try #require(state.route(keyDown: true, keyCode: Keys.a, flags: 0) == .askMain)
            state.detach()
            let kept = state.answered(answer, keyCode: Keys.a, flags: 0, at: Self.start)
            let said = "the answer \(String(describing: answer))"
            #expect(kept == (answer != false), "\(said)")
            state.attach(wantsKeys: true)
            #expect(order(at: 0.01, in: &state) == .ask && state.takenKeys.isEmpty, "\(said)")
        }
    }

    @Test func keysThatNobodyHandsOverDoNotPileUp() throws {
        var state = attached()
        func kept() -> Int { Mirror(reflecting: state).children.compactMap { ($0.value as? any Collection)?.count }.max() ?? 0 }
        for index in 0..<5_000 { try letPass(Int64(index % 40), after: Double(index), in: &state) }
        #expect(kept() <= 2, "\(kept()) keys kept after 5,000 that never came, a second apart")
        for index in 5_000..<10_000 { try ask(Int64(index % 40), answer: false, after: Double(index), in: &state) }
        #expect(kept() <= 2, "\(kept()) keys kept after 5,000 more, refused by the main thread")
        for index in 0..<10_000 {
            try #require(order(("a", Keys.a, 0), at: 9_999 + Double(index + 1) * 0.01, in: &state) == .follow, "letter \(index)")
        }
        #expect(kept() <= 20, "\(kept()) keys kept after 10,000 letters that followed each other, 0.01 s apart")
    }
}
