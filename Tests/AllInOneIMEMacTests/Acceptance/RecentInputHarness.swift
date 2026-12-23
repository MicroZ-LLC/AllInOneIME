enum RecentInputChild {
    static let child = RuleChild(of: "RecentInput.swift", program: program)

    static let program = #"""
    import AppKit
    import Foundation

    \#(RuleChild.reporting)
    func near(_ value: TimeInterval, _ wanted: TimeInterval) -> Bool { abs(value - wanted) < 0.001 }

    final class FakeMac: @unchecked Sendable {
        static let start: TimeInterval = 500_000, standing: TimeInterval = 200_000
        private let lock = NSLock()
        private var now = FakeMac.start
        private var last: [UInt32: TimeInterval] = [:]
        private var place = CGPoint(x: 100, y: 100)
        private var watches: [Bool] = []

        private func locked<T>(_ body: () -> T) -> T {
            lock.lock()
            defer { lock.unlock() }
            return body()
        }

        var clock: TimeInterval { locked { now } }
        var watched: [Bool] { locked { watches } }
        var pointer: CGPoint {
            get { locked { place } }
            set { locked { place = newValue } }
        }
        func pass(_ seconds: TimeInterval) { locked { now += seconds } }
        func watch(_ on: Bool) { locked { watches.append(on) } }
        func counter(_ type: CGEventType) -> TimeInterval { locked { now - (last[type.rawValue] ?? Self.start - Self.standing) } }
        func set(_ type: CGEventType, to seconds: TimeInterval) { locked { last[type.rawValue] = now - seconds } }
    }

    typealias Kind = RecentInput.Kind
    let kinds: [(name: String, kind: Kind, types: [CGEventType])] = [
        ("button", .button, [.leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown, .rightMouseUp, .rightMouseDragged,
                             .otherMouseDown, .otherMouseUp, .otherMouseDragged]),
        ("wheel", .wheel, [.scrollWheel]),
        ("key", .key, [.keyDown]),
        ("move", .move, [.mouseMoved]),
    ]

    struct World {
        static let here = CGPoint(x: 100, y: 100), there = CGPoint(x: 260, y: 90)
        let mac: FakeMac
        let input: RecentInput

        init() {
            let mac = FakeMac()
            self.mac = mac
            input = RecentInput(uptime: { mac.clock }, sinceLast: { mac.counter($0) }, pointer: { mac.pointer }, watchPointer: { mac.watch($0) })
        }

        static func stopped(by types: [CGEventType] = [.flagsChanged, .flagsChanged]) -> World {
            let world = World()
            for type in types {
                world.event(type, counted: false)
                world.mac.pass(1)
            }
            expect(world.mac.watched == [true], "premise: two missed events in a row don't stop the counters: \(world.mac.watched)")
            return world
        }

        func event(_ type: CGEventType, counted: Bool, age: TimeInterval = 0) {
            if counted { mac.set(type, to: age) }
            input.handedOver(type, at: mac.clock - age)
        }

        func atTap(_ type: CGEventType, counted: Bool = false) {
            if counted { mac.set(type, to: 0) }
            input.handedOver(type, at: mac.clock, wasCounted: false)
        }

        func used(_ kind: Kind, _ seconds: TimeInterval) -> Bool { input.used([kind], within: seconds) }

        func answersAreTheCounters(_ when: String) {
            for (name, kind, types) in kinds {
                let counter = types.map(mac.counter).min() ?? .infinity
                for seconds in [counter / 2, counter + 1] {
                    expect(used(kind, seconds) == (counter < seconds), "\(when): \(name) within \(seconds) with a counter of \(counter): \(used(kind, seconds))")
                }
            }
            expect(near(input.secondsSinceKey, mac.counter(.keyDown)), "\(when): secondsSinceKey \(input.secondsSinceKey), counter \(mac.counter(.keyDown))")
        }

        func watched(_ wanted: [Bool], _ when: String) {
            expect(mac.watched == wanted, "\(when): watchPointer was told \(mac.watched), not \(wanted)")
        }
    }

    func type(_ name: String) -> CGEventType { name == "modifier" ? .flagsChanged : .keyDown }

    \#(countersAreRight)
    \#(countersStandStill)
    \#(eventsAndThreads)

    run(right.merging(still) { $1 }.merging(events) { $1 })
    """#

    private static let eventsAndThreads = #"""
    func nsEvent(_ type: NSEvent.EventType, _ world: World, repeats: Bool = false) -> NSEvent {
        NSEvent.keyEvent(with: type, location: .zero, modifierFlags: type == .flagsChanged ? .shift : [], timestamp: world.mac.clock, windowNumber: 0,
                         context: nil, characters: type == .flagsChanged ? "" : "a", charactersIgnoringModifiers: type == .flagsChanged ? "" : "a",
                         isARepeat: repeats, keyCode: type == .flagsChanged ? 56 : 0)!
    }

    let uncounted: [String: (World, CGEventType) -> Void] = [
        "tap": { $0.atTap($1) },
        "tap-event": { $0.input.handedOver(nsEvent($1 == .keyDown ? .keyDown : .flagsChanged, $0), atTap: true) },
        "repeat": { $0.input.handedOver(nsEvent(.keyDown, $0, repeats: true)); _ = $1 },
    ]

    let events: [String: (String) -> Void] = [
        "never-compared": { name in
            let hand = uncounted[name]!, never = World(), between = World()
            for type in [CGEventType.keyDown, .flagsChanged, .keyDown, .flagsChanged, .keyDown] {
                hand(never, type)
                never.mac.pass(3)
            }
            never.watched([], "five events that macOS hasn't counted")
            never.answersAreTheCounters("after them")

            between.event(.keyDown, counted: false)
            for type in [CGEventType.keyDown, .flagsChanged, .keyDown] {
                between.mac.pass(3)
                hand(between, type)
            }
            between.watched([], "one miss, then three events that macOS hasn't counted")
            for type in [CGEventType.keyDown, .flagsChanged] { between.mac.set(type, to: 0) }
            hand(between, .flagsChanged)
            hand(between, .keyDown)
            between.mac.pass(3)
            between.event(.keyDown, counted: false)
            between.watched([true], "the second miss, after uncounted events with a right counter")

            for type in [CGEventType.keyDown, .flagsChanged] { between.mac.set(type, to: 0) }
            hand(between, .keyDown)
            hand(between, .flagsChanged)
            between.watched([true], "uncounted events with a right counter while the counters stand still")
            between.mac.pass(3)
            between.input.seen(.button)
            expect(between.used(.button, 1), "the program's own times no longer answer")
        },
        "last-key-uncounted": { name in
            let world = World.stopped(), hand = uncounted[name]!
            world.mac.pass(60)
            hand(world, .keyDown)
            world.mac.pass(0.25)
            expect(world.used(.key, 0.5) && near(world.input.secondsSinceKey, 0.25), "the last key: \(world.input.secondsSinceKey) s ago, not 0.25")
            world.mac.pass(60)
            if name != "repeat" { hand(world, .flagsChanged) }
            expect(!world.used(.key, 1) && near(world.input.secondsSinceKey, 60.25), "a modifier at the tap: \(world.input.secondsSinceKey), not 60.25")
        },
        "app-events": { name in
            let world = World(), mine = type(name)
            let kind: NSEvent.EventType = mine == .keyDown ? .keyDown : .flagsChanged
            for _ in 0..<3 {
                world.mac.set(mine, to: 0)
                world.input.handedOver(nsEvent(kind, world))
                world.mac.pass(3)
            }
            world.watched([], "a \(name) event of the app with a right counter")
            world.mac.pass(3)
            world.input.handedOver(nsEvent(kind, world))
            world.watched([], "one missed \(name) event of the app")
            world.mac.pass(3)
            world.input.handedOver(nsEvent(kind, world))
            world.watched([true], "two missed \(name) events of the app")
            world.mac.pass(0.25)
            expect(world.used(.key, 0.5) == (mine == .keyDown), "a \(name) event as the last key")
        },
        "threads": { _ in
            let world = World(), group = DispatchGroup()
            for task in 0..<48 {
                group.enter()
                Task.detached {
                    for round in 0..<25 {
                        switch (task + round) % 4 {
                        case 0: world.event(.keyDown, counted: false)
                        case 1: world.input.seen(round % 2 == 0 ? .button : .wheel)
                        case 2: _ = world.input.used([.button, .wheel, .key, .move], within: 5)
                        default: _ = world.input.secondsSinceKey
                        }
                    }
                    group.leave()
                }
            }
            expect(group.wait(timeout: .now() + 30) == .success, "48 tasks didn't end while the main thread waited")
            world.watched([true], "hundreds of misses from many threads")
            for kind in [Kind.button, .wheel, .key] { expect(world.used(kind, 1), "\(kind): not used after the tasks") }
            expect(near(world.input.secondsSinceKey, 0) && !world.used(.move, 1), "the last key and the pointer after the tasks")
        },
        "shared": { _ in
            let done = DispatchSemaphore(value: 0)
            Thread.detachNewThread {
                _ = RecentInput.shared.used([.button, .wheel, .key, .move], within: 0)
                _ = RecentInput.shared.secondsSinceKey
                done.signal()
            }
            expect(done.wait(timeout: .now() + 20) == .success, "the app's own instance didn't answer while the main thread waited")
        },
    ]
    """#
}
