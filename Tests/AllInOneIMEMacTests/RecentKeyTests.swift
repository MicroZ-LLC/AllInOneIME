import AllInOneIMETestSupport
import Testing

@Suite(.removesItsScratch)
struct RecentKeyTests {
    @Test func aKeyThatMacOSHasNotCountedYetHoldsABackgroundTasksResultBack() throws { try Self.child.holds("late-counter") }

    @Test func theCounterOfMacOSStillTellsKeysTheInputMethodDoesNotSee() throws { try Self.child.holds("keys-elsewhere") }

    @Test func whatWritesTheResultAsksForTheNewerOfBothTimes() throws {
        let access = try AuditCSource.code("Sources/AllInOneIME/AgentFieldAccess.swift")
        #expect(!access.contains("RecentInput.shared.used("))
        #expect(access.contains("RecentInput.shared.wasLastUsed([.button, .key], within: $0)"))
        #expect(access.contains("RecentInput.shared.wasLastUsed([.press, .key], within: $0)"))
    }

    private static let child = RuleChild(of: "RecentInput.swift", program: program)

    private static let program = #"""
    import AppKit
    import Foundation

    \#(RuleChild.reporting)

    final class FakeMac: @unchecked Sendable {
        var now: TimeInterval = 500_000
        var counted: TimeInterval = 499_000
    }

    let mac = FakeMac()
    let input = RecentInput(uptime: { mac.now }, sinceLast: { $0 == .keyDown ? mac.now - mac.counted : 200_000 }, pointer: { .zero }, watchPointer: { _ in })

    run([
        "late-counter": { _ in
            input.seen(.key)
            mac.now += 0.3
            expect(input.wasLastUsed([.button, .key], within: 0.4), "a key seen 0.3 s ago isn't known within 0.4 s")
            expect(!input.wasLastUsed([.button, .key], within: 0.2), "a key seen 0.3 s ago is taken for one within 0.2 s")
            expect(!input.wasLastUsed([.press], within: 0.4), "a key is taken for a click")
        },
        "keys-elsewhere": { _ in
            input.seen(.key)
            mac.now += 10
            mac.counted = mac.now - 0.25
            expect(input.wasLastUsed([.press, .key], within: 0.5), "macOS counted a key 0.25 s ago, the input method saw none")
            expect(!input.wasLastUsed([.press, .key], within: 0.125), "a key counted 0.25 s ago is taken for one within 0.125 s")
        },
    ])
    """#
}
