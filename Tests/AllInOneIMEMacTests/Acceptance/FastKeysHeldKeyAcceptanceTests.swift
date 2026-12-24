import AllInOneIMEMac
import CoreGraphics
import Foundation
import Testing

@Suite(.serialized)
struct FastKeysHeldKeyAcceptanceTests {
    typealias Keys = AuditEKeyTapTests
    typealias Fast = FastKeysOrderStateAcceptanceTests

    static let start: TimeInterval = 1_000
    static let left: Int64 = 123, backspace: Int64 = 51
    static let modifiers: [(name: String, flags: UInt64)] = [
        ("no modifier", 0), ("⇧", Keys.shift), ("⌥", Keys.option), ("⇧⌥", Keys.shift | Keys.option),
    ]
    static let shortcuts = modifiers.dropFirst(2) + [
        ("⌘", Keys.command), ("⌃", Keys.control), ("⇧⌘", Keys.shift | Keys.command), ("⌃⌥", Keys.control | Keys.option),
    ]

    private func attached() -> KeyTapState { Keys.attached(wantsKeys: true) }

    private func order(_ key: Int64, _ flags: UInt64 = 0, at press: TimeInterval, seen seconds: TimeInterval? = nil,
                       in state: inout KeyTapState) -> KeyTapState.Order {
        state.order(keyCode: key, flags: flags, since: Self.start + press, at: Self.start + (seconds ?? press))
    }

    private func leftToTheApp(_ key: Int64, _ flags: UInt64 = 0, at seconds: TimeInterval = 0, in state: inout KeyTapState) {
        _ = state.answered(false, keyCode: key, flags: flags, at: Self.start + seconds)
    }

    private func waits(_ order: KeyTapState.Order, _ seconds: TimeInterval) -> Bool {
        if case let .wait(rest) = order { abs(rest - seconds) < 0.000_1 } else { false }
    }

    private func again(_ key: Int64, _ flags: UInt64, and bits: UInt64 = 0, at seconds: TimeInterval) -> KeyTapState.Order {
        var state = attached()
        leftToTheApp(key, flags, in: &state)
        return order(key, flags | bits, at: seconds, in: &state)
    }

    @Test func theSameKeyAgainFollowsTheOneOnItsWayAtOnce() {
        for (name, key, _) in Fast.waiting + Fast.typed {
            for (held, flags) in Self.modifiers.prefix(2) {
                for seconds in [0, 0.03, 0.149] {
                    let seen = again(key, flags, at: seconds)
                    #expect(seen == .follow, "\(name) with \(held), again after \(seconds) s: \(seen)")
                }
                let seen = again(key, flags, and: Keys.capsLock | Fast.arrowBits, at: 0.03)
                #expect(seen == .follow, "\(name) with \(held), again with bits of no held modifier: \(seen)")
            }
        }
    }

    @Test func theSameShortcutAgainIsAskedForAtOnce() {
        for (name, key, _) in Fast.waiting + Fast.typed {
            for (held, flags) in Self.shortcuts {
                for seconds in [0, 0.03, 0.149] {
                    let seen = again(key, flags, at: seconds)
                    #expect(seen == .ask, "\(name) with \(held), again after \(seconds) s: \(seen)")
                }
                let seen = again(key, flags, and: Keys.capsLock | Fast.arrowBits, at: 0.03)
                #expect(seen == .ask, "\(name) with \(held), again with bits of no held modifier: \(seen)")
            }
        }
    }

    @Test func aHeldShortcutBehindALetterWaitsForTheLetterOnceAndNeverForItself() {
        for (held, flags) in Self.shortcuts {
            var state = attached()
            leftToTheApp(Keys.a, in: &state)
            #expect(waits(order(Self.backspace, flags, at: 0.01, in: &state), 0.14), "\(held)⌫ behind a letter")
            #expect(order(Self.backspace, flags, at: 0.01, seen: 0.151, in: &state) == .ask, "\(held)⌫: the letter's time is over")
            leftToTheApp(Self.backspace, flags, at: 0.152, in: &state)
            for index in 1...4 {
                let pressed = 0.01 + Double(index) * 0.03, seen = 0.152 + Double(index) * 0.001
                let asked = order(Self.backspace, flags, at: pressed, seen: seen, in: &state)
                #expect(asked == .ask, "\(held)⌫ again, pressed at \(pressed) s while the first waited: \(asked)")
                leftToTheApp(Self.backspace, flags, at: seen, in: &state)
            }
        }
    }

    @Test func aKeyPressedAfterRepeatsWithOptionFindsTheNewestOfThem() {
        var state = attached()
        for index in 0...4 {
            let seconds = Double(index) * 0.03
            #expect(order(Self.backspace, Keys.option, at: seconds, in: &state) == .ask, "⌥⌫, press \(index)")
            leftToTheApp(Self.backspace, Keys.option, at: seconds, in: &state)
        }
        #expect(waits(order(Keys.escape, at: 0.13, in: &state), 0.14), "Esc: until 0.15 s after the newest ⌥⌫")
        #expect(waits(order(Self.backspace, at: 0.13, in: &state), 0.14), "⌫ alone is another key than ⌥⌫")
        for _ in 0...3 { state.handedOver(keyCode: Self.backspace, flags: Keys.option) }
        #expect(waits(order(Keys.escape, at: 0.14, in: &state), 0.13), "Esc: one ⌥⌫ has not come")
        state.handedOver(keyCode: Self.backspace, flags: Keys.option)
        #expect(order(Keys.escape, at: 0.14, in: &state) == .ask, "Esc: every ⌥⌫ has come")
    }

    @Test func anotherKeyForThePanelStillWaits() {
        for (first, key, _) in Fast.waiting {
            for (second, other, flags) in Fast.waiting where other != key {
                var state = attached()
                leftToTheApp(key, in: &state)
                #expect(order(key, at: 0.03, in: &state) == .follow, "\(first), and again")
                #expect(waits(order(other, flags, at: 0.05, in: &state), 0.13), "\(first), and again, then \(second)")
                state.handedOver(keyCode: key)
                #expect(waits(order(other, flags, at: 0.06, in: &state), 0.12), "\(second): \(first) has come once, not twice")
                state.handedOver(keyCode: key)
                #expect(order(other, flags, at: 0.07, in: &state) == .ask, "\(second): \(first) has come twice")
            }
        }
    }

    @Test func theSameKeyWithAnotherModifierStillWaits() {
        let held = Self.modifiers + [("⌘", Keys.command), ("⌃", Keys.control)]
        for (name, key, _) in Fast.waiting {
            for (before, was) in Self.modifiers {
                for (after, flags) in held where flags != was {
                    var state = attached()
                    leftToTheApp(key, was, in: &state)
                    #expect(waits(order(key, flags, at: 0.05, in: &state), 0.1), "\(name) with \(before), then with \(after)")
                }
            }
        }
    }

    @Test func onlyTheLastKeyOnItsWayCounts() {
        var state = attached()
        leftToTheApp(Self.left, in: &state)
        leftToTheApp(Self.backspace, at: 0.01, in: &state)
        #expect(waits(order(Self.left, at: 0.02, in: &state), 0.14), "left, Backspace, left: the second left waits for the Backspace")
        state.handedOver(keyCode: Self.backspace)
        #expect(order(Self.left, at: 0.03, in: &state) == .ask, "both have come")
    }

    @Test func aKeyPressedAfterTheRepeatsFindsTheNewestOfThem() {
        for repeats in [1, 3, 100] {
            var state = attached()
            leftToTheApp(Self.left, in: &state)
            for index in 1...repeats { #expect(order(Self.left, at: Double(index) * 0.03, in: &state) == .follow, "repeat \(index)") }
            let newest = Double(repeats) * 0.03
            #expect(waits(order(Keys.right, at: newest + 0.01, in: &state), 0.14), "→ after \(repeats) repeats of ←: until 0.15 s after the newest")
            #expect(waits(order(Keys.right, at: newest + 0.01, seen: newest + 0.149, in: &state), 0.001), "→ after \(repeats) repeats of ←")
            var over = state
            #expect(order(Keys.right, at: newest + 0.01, seen: newest + 0.1501, in: &over) == .follow, "→ goes on behind \(repeats) repeats of ←")
            #expect(order(Keys.right, at: newest + 0.02, seen: newest + 0.1502, in: &over) == .follow, "the first repeat of → waits for →")
            for _ in 0...repeats { state.handedOver(keyCode: Self.left) }
            #expect(order(Keys.right, at: newest + 0.05, in: &state) == .ask, "→ after \(repeats) repeats of ←: all have come")
        }
    }

    @Test func theTimeOfAPressIsTheEventsOwnOrNowWhenItHasNone() {
        let now: TimeInterval = 5_000
        for ago in [0, 0.01, 0.16, 0.5] {
            let time = UInt64((now - ago) * 1_000_000_000)
            #expect(abs(KeyTapState.pressed(eventTime: time, now: now) - (now - ago)) < 0.000_1, "an event of \(ago) s ago")
        }
        #expect(KeyTapState.pressed(eventTime: 0, now: now) == now, "an event with no time of its own")
    }

    @Test func aShortcutThatComesStandsForNoLetter() {
        for flags in [Keys.command, Keys.control, Keys.realControl, Keys.command | Keys.shift, Keys.control | Keys.option] {
            var state = attached()
            leftToTheApp(Keys.a, in: &state)
            state.handedOver(keyCode: Keys.a, flags: flags)
            #expect(waits(order(Keys.escape, at: 0.01, in: &state), 0.14), "flags \(flags): the letter has not come")
        }
        for flags in [0, Keys.shift, Keys.option, Keys.capsLock, Keys.nonCoalesced] {
            var state = attached()
            leftToTheApp(Keys.a, flags, in: &state)
            state.handedOver(keyCode: Keys.a, flags: flags)
            #expect(order(Keys.escape, at: 0.01, in: &state) == .ask, "flags \(flags): the letter has come")
        }
    }

    struct Press {
        var at: TimeInterval
        var key: Int64
        var flags: UInt64 = 0
    }

    struct Tap {
        static let answer: TimeInterval = 0.003
        var state = Keys.attached(wantsKeys: true)
        let handedOverAfter: TimeInterval?
        let batchesGrow: Bool
        private var coming: [Press] = []

        init(handedOverAfter: TimeInterval?, batchesGrow: Bool) {
            (self.handedOverAfter, self.batchesGrow) = (handedOverAfter, batchesGrow)
        }

        private mutating func come(by now: TimeInterval) {
            while let next = coming.first, next.at <= now {
                state.handedOver(keyCode: next.key, flags: next.flags)
                coming.removeFirst()
            }
        }

        private mutating func callback(_ press: Press, from start: TimeInterval) -> TimeInterval {
            var now = start
            while true {
                come(by: now)
                switch state.order(keyCode: press.key, flags: press.flags, since: press.at, at: now) {
                case .follow: return now
                case .ask:
                    now += Self.answer
                    come(by: now)
                    _ = state.answered(false, keyCode: press.key, flags: press.flags, at: now)
                    return now
                case let .wait(rest): now = min(now + rest + 0.000_001, max(now, coming.first?.at ?? .infinity))
                }
            }
        }

        mutating func held(_ presses: [Press]) -> [TimeInterval] {
            var (now, next, held) = (FastKeysHeldKeyAcceptanceTests.start, 0, [TimeInterval]())
            while next < presses.count {
                now = max(now, presses[next].at)
                var (handed, batch) = (now, [Press]())
                repeat {
                    now = callback(presses[next], from: now)
                    batch.append(presses[next])
                    next += 1
                    if batchesGrow { handed = now }
                } while next < presses.count && presses[next].at <= handed
                held += batch.map { now - $0.at }
                guard let handedOverAfter else { continue }
                let arrival = max(now + handedOverAfter, coming.last?.at ?? 0)
                coming += batch.map { Press(at: arrival, key: $0.key, flags: $0.flags) }
            }
            return held
        }
    }

    private static let heldKeys = Result { try ControllerOffMainChild.run("tap-order-held-key") }

    private static let apps: [(name: String, handedOverAfter: TimeInterval?)] = [
        ("15 ms", 0.015), ("40 ms", 0.04), ("0.1 s", 0.1), ("0.4 s", 0.4), ("an app that hands nothing over", nil),
    ]

    private func hold(_ key: Int64, _ flags: UInt64 = 0, from first: TimeInterval = 0, presses: Int, every pause: TimeInterval) -> [Press] {
        (0..<presses).map { Press(at: Self.start + first + Double($0) * pause, key: key, flags: flags) }
    }

    @Test func aHeldKeyThatThePanelLeavesToTheAppIsNeverHeldUp() {
        for (name, handedOverAfter) in Self.apps {
            for grow in [false, true] {
                for (key, flags) in [(Self.left, 0), (Self.left, Keys.shift), (Keys.down, Fast.arrowBits), (Self.backspace, 0),
                                     (Self.backspace, Keys.option), (Self.left, Keys.shift | Keys.option), (Self.backspace, Keys.command),
                                     (Keys.down, Keys.control), (117, 0), (121, 0)] as [(Int64, UInt64)] {
                    for pause in [0.015, 0.03, 0.09] {
                        var tap = Tap(handedOverAfter: handedOverAfter, batchesGrow: grow)
                        let longest = tap.held(hold(key, flags, presses: Int(2 / pause), every: pause)).max() ?? .infinity
                        #expect(longest < 0.02, "key \(key), flags \(flags), every \(pause) s, \(name), growing \(grow): \(longest) s")
                    }
                }
            }
        }
    }

    @Test func aChangeOfTheHeldKeyCostsOneWaitAtMost() {
        for (name, handedOverAfter) in Self.apps {
            for grow in [false, true] {
                var tap = Tap(handedOverAfter: handedOverAfter, batchesGrow: grow)
                let held = tap.held(hold(Self.left, presses: 31, every: 0.03) + hold(Keys.right, from: 0.93, presses: 31, every: 0.03))
                #expect(held.prefix(31).allSatisfy { $0 < 0.02 }, "←, \(name), growing \(grow): \(held)")
                #expect(held.dropFirst(31).allSatisfy { $0 < 0.17 }, "the first → waits 0.15 s at most, \(name), growing \(grow): \(held)")
                #expect(held.suffix(20).allSatisfy { $0 < 0.02 }, "the repeats of → wait for →, \(name), growing \(grow): \(held)")
            }
        }
    }

    @Test func backspacesAndAPastePostedAtOnceCostOneWaitAtMost() {
        for count in [1, 5, 10] {
            for (name, handedOverAfter) in Self.apps {
                var tap = Tap(handedOverAfter: handedOverAfter, batchesGrow: false)
                let paste = Press(at: Self.start, key: Keys.v, flags: Keys.command)
                let held = tap.held(Array(repeating: Press(at: Self.start, key: Self.backspace), count: count) + [paste])
                #expect((held.max() ?? .infinity) < 0.17, "\(count) Backspaces and ⌘V, \(name): \(held)")
            }
        }
    }

    private func number(_ key: String, in report: [String: String], sourceLocation: SourceLocation = #_sourceLocation) throws -> Double {
        try #require(report[key].flatMap(Double.init), "no \(key): \(report)", sourceLocation: sourceLocation)
    }

    @Test(arguments: ["left", "backspace", "optionBackspace"])
    func throughTheTapAHeldKeyIsNotHeldUp(_ key: String) throws {
        let report = try Self.heldKeys.get()
        for app in ["quick", "never"] {
            #expect(report["\(key).\(app).kept"] == "0", "the panel, which leaves \(key) to the app, kept one (\(app)): \(report)")
            #expect(try number("\(key).\(app).longest", in: report) < 0.1,
                    "\(key) held for 2 s, a repeat every 30 ms, the app hands over: \(app): \(report)")
        }
    }

    @Test func throughTheTapEveryRepeatOfAShortcutIsAskedFor() throws {
        let report = try Self.heldKeys.get()
        let presses = try number("presses", in: report)
        for app in ["quick", "never"] {
            #expect(try number("optionBackspace.\(app).asked", in: report) == presses, "⌥⌫ went on unasked (\(app)): \(report)")
            #expect(try number("left.\(app).asked", in: report) < presses, "every ← was asked for (\(app)): \(report)")
        }
    }

    @Test func throughTheTapFiveBackspacesAndAPasteWaitOnce() throws {
        let report = try ControllerOffMainChild.run("tap-order-paste")
        #expect(try number("shortest", in: report) < 0.25, "five Backspaces and ⌘V posted at once: \(report)")
        #expect(report["asked"] == "51,9", "asked for the first Backspace and for ⌘V, which waited: \(report)")
    }

    @Test func aLetterBehindAShortcutThatWaitedInVainStillFollowsTheLetterBeforeIt() throws {
        let report = try ControllerOffMainChild.run("tap-order-behind-shortcut")
        #expect(report["asked"] == "31,9", "o, left to the app, then ⌃V once its time was over, and not the letter pressed right after it: \(report)")
        #expect(report["letter"] == "goes on", "the letter was handled before the o pressed before it: \(report)")
    }
}
