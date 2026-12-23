extension RecentInputChild {
    static let countersAreRight = #"""
    let right: [String: (String) -> Void] = [
        "kind": { name in
            for (other, kind, _) in kinds {
                for type in kinds.first(where: { $0.name == name })!.types {
                    let world = World(), mine = other == name
                    world.mac.set(type, to: 0.5)
                    expect(world.used(kind, 0.625) == mine, "\(other) within 0.625, the counter of event \(type.rawValue) (\(name)) at 0.5")
                    expect(!world.used(kind, 0.5), "\(other) within 0.5, the counter of event \(type.rawValue) (\(name)) at 0.5: not below")
                    expect(!world.used(kind, 0.25), "\(other) within 0.25, the counter of event \(type.rawValue) (\(name)) at 0.5")
                }
            }
        },
        "other-events": { _ in
            let world = World()
            for type in [CGEventType.keyUp, .flagsChanged] { world.mac.set(type, to: 0) }
            for (name, kind, _) in kinds { expect(!world.used(kind, 10), "\(name) used by a key release or a modifier") }
            expect(near(world.input.secondsSinceKey, FakeMac.standing), "secondsSinceKey \(world.input.secondsSinceKey)")
        },
        "several": { _ in
            let world = World()
            world.mac.set(.scrollWheel, to: 0.5)
            expect(world.input.used([.button, .wheel], within: 1) && world.input.used([.wheel, .button], within: 1), "one of two kinds is below")
            expect(world.input.used([.move, .key, .button, .wheel], within: 1), "one of four kinds is below")
            expect(!world.input.used([.button, .key, .move], within: 1), "none of three kinds is below")
            expect(!world.input.used([], within: 1), "no kind asked")
        },
        "since-key": { _ in
            let world = World()
            world.mac.set(.keyDown, to: 3.25)
            for type in [CGEventType.leftMouseDown, .scrollWheel, .mouseMoved, .keyUp, .flagsChanged] { world.mac.set(type, to: 0) }
            expect(near(world.input.secondsSinceKey, 3.25), "secondsSinceKey \(world.input.secondsSinceKey), the counter of key presses 3.25")
            world.mac.pass(10)
            expect(near(world.input.secondsSinceKey, 13.25), "secondsSinceKey \(world.input.secondsSinceKey) ten seconds later")
        },
        "own-records": { _ in
            let world = World()
            for kind in [Kind.button, .wheel, .key, .move] { world.input.seen(kind) }
            world.answersAreTheCounters("after seen(_:)")
            world.mac.set(.keyDown, to: 0.75)
            world.input.handedOver(.keyDown, at: world.mac.clock)
            world.mac.pointer = World.there
            expect(!world.used(.key, 0.5), "a key press handed over now made a key used, its counter at 0.75")
            world.answersAreTheCounters("after a key press")
            world.event(.keyDown, counted: true)
            world.mac.pointer = World.here
            world.event(.flagsChanged, counted: true)
            world.answersAreTheCounters("after the pointer moved between events")
            world.watched([], "right counters")
        },
        "one-miss": { name in
            let world = World()
            for kind in [Kind.button, .wheel, .key, .move] { world.input.seen(kind) }
            world.event(type(name), counted: false)
            world.mac.pointer = World.there
            for seconds in [0, 0.5, 30, 3_000] {
                world.mac.pass(seconds)
                world.answersAreTheCounters("\(seconds) s after one miss")
            }
            world.watched([], "one miss")
        },
        "two-misses": { names in
            let world = World(), order = names.split(separator: ",").map { type(String($0)) }
            world.event(order[0], counted: false)
            world.watched([], "the first miss")
            world.mac.pass(3)
            world.event(order[1], counted: false)
            world.watched([true], "the second miss")
            for kind in [Kind.button, .wheel, .key] {
                world.input.seen(kind)
                expect(world.used(kind, 1), "\(kind): its own time isn't kept after two misses")
            }
            for _ in 0..<5 {
                world.mac.pass(3)
                world.event(order[0], counted: false)
                world.event(order[1], counted: false)
            }
            world.watched([true], "ten more misses")
        },
        "right-between": { name in
            let world = World()
            for round in 0..<3 {
                world.event(.keyDown, counted: false)
                world.mac.pass(3)
                world.event(type(name), counted: true)
                world.watched([], "a miss, then a right counter (round \(round))")
                world.mac.pass(3)
            }
            world.event(.keyDown, counted: false)
            world.watched([], "one miss after a right counter")
            world.mac.pass(3)
            world.event(.keyDown, counted: false)
            world.watched([true], "two misses after a right counter")
        },
        "own-counter": { name in
            let mine = type(name), other: CGEventType = mine == .keyDown ? .flagsChanged : .keyDown
            let right = World(), missed = World()
            for _ in 0..<4 {
                right.event(mine, counted: true)
                right.mac.pass(3)
            }
            right.watched([], "\(name)s with a right counter, the other kind's standing still")
            for _ in 0..<2 {
                missed.mac.set(other, to: 0)
                missed.event(mine, counted: false)
                missed.mac.pass(3)
            }
            missed.watched([true], "\(name)s with a counter that stands still, the other kind's right")
        },
        "older": { name in
            for age in [0, 0.25, 5] {
                for (older, stops) in [(-age, false), (0, false), (0.75, false), (0.9375, false), (1.0625, true), (1.5, true), (60, true)] {
                    let world = World()
                    for _ in 0..<2 {
                        world.mac.set(type(name), to: age + older)
                        world.input.handedOver(type(name), at: world.mac.clock - age)
                        world.mac.pass(100)
                    }
                    world.watched(stops ? [true] : [], "\(name), \(age) s old, its counter \(older) s older")
                }
            }
            let exact = World()
            for _ in 0..<2 {
                exact.mac.set(type(name), to: 1)
                exact.input.handedOver(type(name), at: exact.mac.clock)
                exact.mac.pass(100)
            }
            exact.watched([], "\(name), its counter just 1 s older")
        },
    ]
    """#

    static let countersStandStill = #"""
    let still: [String: (String) -> Void] = [
        "nothing-known": { _ in
            let world = World.stopped()
            for (name, kind, _) in kinds { expect(!world.used(kind, 100_000), "\(name): used, and nothing is known of it") }
            expect(near(world.input.secondsSinceKey, world.mac.counter(.keyDown)), "no key press is known: \(world.input.secondsSinceKey)")
        },
        "seen": { name in
            let world = World.stopped(), told = kinds.first { $0.name == name }!
            world.mac.pass(60)
            for round in 0..<2 {
                world.input.seen(told.kind)
                world.mac.pass(0.375)
                for (other, kind, _) in kinds where kind != .move {
                    expect(world.used(kind, 0.5) == (other == name), "\(other), 0.375 s after \(name) was seen (round \(round))")
                }
                expect(world.input.used([.button, .wheel, .key], within: 0.5), "one of three kinds, 0.375 s after \(name) was seen")
                world.mac.pass(0.25)
                expect(!world.used(told.kind, 0.5), "\(name) within 0.5, 0.625 s after it was seen")
                expect(world.used(told.kind, 0.75), "\(name) within 0.75, 0.625 s after it was seen")
                world.mac.pass(20)
            }
        },
        "key-press": { _ in
            let world = World.stopped()
            world.mac.pass(60)
            world.event(.keyDown, counted: false, age: 0.25)
            expect(!world.used(.key, 0.125) && world.used(.key, 0.375), "a key press handed over 0.25 s after its time")
            expect(near(world.input.secondsSinceKey, 0.25), "secondsSinceKey \(world.input.secondsSinceKey), not 0.25")
            expect(!world.used(.button, 1) && !world.used(.wheel, 1), "a key press is no click and no scroll")
            world.mac.pass(8)
            expect(!world.used(.key, 8) && world.used(.key, 9) && near(world.input.secondsSinceKey, 8.25), "8 s later: \(world.input.secondsSinceKey)")
        },
        "last-key": { _ in
            let world = World.stopped()
            world.input.seen(.key)
            world.mac.pass(0.125)
            world.event(.keyDown, counted: false, age: 0.75)
            expect(near(world.input.secondsSinceKey, 0.125), "an older press told later took the last key back: \(world.input.secondsSinceKey)")
            world.mac.pass(5)
            world.event(.keyDown, counted: false)
            expect(near(world.input.secondsSinceKey, 0), "a newer press isn't the last key: \(world.input.secondsSinceKey)")
        },
        "smaller-counter": { _ in
            let world = World.stopped(by: [.keyDown, .keyDown])
            world.mac.pass(4)
            expect(near(world.input.secondsSinceKey, 5), "the last key press known is 5 s old: \(world.input.secondsSinceKey)")
            world.mac.set(.keyDown, to: 2)
            expect(near(world.input.secondsSinceKey, 2), "the counter, 2 s, is smaller: \(world.input.secondsSinceKey)")
            world.mac.set(.keyDown, to: 9)
            expect(near(world.input.secondsSinceKey, 5), "the counter, 9 s, is larger: \(world.input.secondsSinceKey)")
        },
        "modifier": { _ in
            let world = World.stopped(by: [.keyDown, .keyDown])
            world.mac.pass(10)
            for _ in 0..<3 { world.event(.flagsChanged, counted: false) }
            for (name, kind, _) in kinds { expect(!world.used(kind, 5), "\(name): used, and only a modifier was") }
            expect(near(world.input.secondsSinceKey, 11), "secondsSinceKey after a modifier alone: \(world.input.secondsSinceKey), not 11")
        },
        "pointer-stayed": { _ in
            let world = World.stopped(by: [.keyDown, .keyDown])
            expect(!world.used(.move, 5), "the pointer stayed where it was at both key events")
            world.input.seen(.button)
            expect(!world.used(.move, 5), "a click is no move")
            world.event(.keyDown, counted: false)
            expect(!world.used(.move, 60), "the pointer stayed where it was at three key events")
        },
        "pointer-moved": { _ in
            let world = World.stopped(by: [.keyDown, .keyDown])
            world.mac.pointer = CGPoint(x: World.here.x + 1, y: World.here.y)
            expect(world.used(.move, 5), "the pointer is elsewhere now")
            expect(world.input.used([.button, .move], within: 5), "one of two kinds: the pointer is elsewhere now")
            expect(!world.input.used([.button, .wheel], within: 5), "a move is no click and no scroll")
            world.mac.pointer = World.here
            expect(!world.used(.move, 5), "it is back, and was at that place at every key event")
        },
        "pointer-moved-between": { _ in
            let world = World.stopped(by: [.keyDown, .keyDown])
            world.mac.pointer = World.there
            world.event(.keyDown, counted: false)
            world.mac.pass(1)
            world.mac.pointer = World.here
            world.event(.keyDown, counted: false)
            expect(world.used(.move, 10), "its places at the key events differ, the first is where it is now")
            world.mac.pass(1)
            expect(world.used(.move, 2.5), "its places at the last two key events differ")
        },
        "no-key-in-time": { _ in
            let world = World.stopped(by: [.keyDown, .keyDown])
            world.mac.pass(10)
            world.mac.pointer = World.there
            expect(!world.used(.move, 5), "no key event in the last 5 s, the last one is 11 s old")
            expect(world.used(.move, 15), "with 15 s the key events are in it again")
        },
        "only-that-time": { _ in
            let world = World.stopped(by: [.keyDown, .keyDown])
            world.mac.pass(10)
            world.mac.pointer = World.there
            for _ in 0..<2 {
                world.event(.keyDown, counted: false)
                world.mac.pass(1)
            }
            expect(!world.used(.move, 5), "it stayed at the key events of the last 5 s")
            expect(world.used(.move, 30), "it moved among those of the last 30 s")
        },
        "long-typing": { count in
            let world = World.stopped(by: [.keyDown, .keyDown])
            world.mac.pointer = World.there
            for _ in 0..<Int(count)! {
                world.mac.pass(0.25)
                world.event(.keyDown, counted: false)
            }
            expect(world.used(.move, 60), "the pointer moved among the key events of the last 60 s, \(count) of them after it")
        },
        "held-modifier": { _ in
            let world = World.stopped()
            world.mac.pass(30)
            for moves in [false, true] {
                world.event(.flagsChanged, counted: false)
                if moves { world.mac.pointer = World.there }
                world.mac.pass(0.5)
                world.event(.flagsChanged, counted: false)
                expect(world.used(.move, 0.75) == moves, "a modifier held for 0.5 s, the pointer \(moves ? "moved" : "stayed") meanwhile")
                world.mac.pass(30)
            }
        },
        "right-again": { name in
            let world = World.stopped(by: [.keyDown, .keyDown])
            for kind in [Kind.button, .wheel, .key] { world.input.seen(kind) }
            world.mac.pointer = World.there
            expect(world.used(.button, 1) && world.used(.move, 5), "premise: the program's own times answer")
            world.event(type(name), counted: true)
            world.watched([true, false], "the counter of a \(name) is right again")
            world.answersAreTheCounters("right again")
            for _ in 0..<3 {
                world.mac.pass(3)
                world.event(.keyDown, counted: true)
                world.event(.flagsChanged, counted: true)
                world.input.seen(.button)
                world.mac.pointer = world.mac.pointer == World.here ? World.there : World.here
                world.answersAreTheCounters("later")
            }
            world.watched([true, false], "more right counters")
        },
        "stops-again": { _ in
            let world = World.stopped()
            world.event(.keyDown, counted: true)
            world.mac.pass(3)
            world.event(.keyDown, counted: false)
            world.answersAreTheCounters("one miss after they were right again")
            world.watched([true, false], "one miss after they were right again")
            world.mac.pass(3)
            world.event(.keyDown, counted: false)
            world.watched([true, false, true], "two misses after they were right again")
            expect(world.used(.key, 1), "the last key press isn't known the second time")
        },
    ]
    """#
}
