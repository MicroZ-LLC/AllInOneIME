import AllInOneIMEMac
import CoreGraphics
import Foundation
import os
import Testing

/// Audit E (0.7.8, F9, the owner's decision): the key tap (`KeyGuard`, the session event tap that keeps the keys our
/// panels take from every app) ran on the main run loop, so every key in every app waited on the input method's main
/// thread. It runs on a thread of its own now: its callback answers at once from what the main thread publishes
/// (`KeyTapState`), and asks the main thread (`MainQueueAsk`) only when a panel may want the key, never waiting past a
/// limit; a tap macOS turned off for being slow is logged. The rule stays: keys our panels take never reach any app.
struct AuditEKeyTapTests {
    static let control = CGEventFlags.maskControl.rawValue, shift = CGEventFlags.maskShift.rawValue
    static let option = CGEventFlags.maskAlternate.rawValue, command = CGEventFlags.maskCommand.rawValue
    static let capsLock = CGEventFlags.maskAlphaShift.rawValue, nonCoalesced = CGEventFlags.maskNonCoalesced.rawValue
    /// ⌃V as a keyboard sends it: the left Control key's device bit (NX_DEVICELCTLKEYMASK) and non-coalesced with it.
    static let realControl = control | 0x1 | nonCoalesced

    static let v: Int64 = 9, a: Int64 = 0, down: Int64 = 125, up: Int64 = 126, right: Int64 = 124
    static let escape: Int64 = 53, returnKey: Int64 = 36, tab: Int64 = 48
    static let keys: [Int64] = [a, v, down, up, right, escape, returnKey, tab]

    static func attached(wantsKeys: Bool = false) -> KeyTapState {
        var state = KeyTapState()
        state.attach()
        state.wantsKeys = wantsKeys
        return state
    }

    // MARK: - KeyTapState: where each key goes

    @Test func notAttachedEveryKeyPasses() {
        var state = KeyTapState()
        #expect(!state.attached && !state.wantsKeys && !state.mainBehind && state.takenKeys.isEmpty)
        for wants in [false, true] {
            state.wantsKeys = wants
            for key in Self.keys {
                for flags in [0, Self.control, Self.command, Self.realControl] {
                    for keyDown in [true, false] {
                        #expect(state.route(keyDown: keyDown, keyCode: key, flags: flags) == .pass,
                                "key \(key) flags \(flags) down \(keyDown) wantsKeys \(wants)")
                    }
                }
            }
        }
    }

    /// Nothing of ours shown: every key goes on, decided without the main thread; only ⌃V, which opens clipboard
    /// history, is the main thread's to answer.
    @Test func attachedWithNothingShownKeysPassButControlVAsksTheMainThread() {
        var state = Self.attached()
        #expect(state.attached && !state.wantsKeys)
        for key in Self.keys where key != Self.v {
            for flags in [0, Self.shift, Self.control, Self.option, Self.command, Self.realControl] {
                #expect(state.route(keyDown: true, keyCode: key, flags: flags) == .pass, "key \(key) flags \(flags)")
            }
        }
        #expect(state.route(keyDown: true, keyCode: Self.v, flags: Self.control) == .askMain, "⌃V")
        #expect(state.route(keyDown: true, keyCode: Self.v, flags: Self.realControl) == .askMain, "⌃V with its device bits")
        #expect(state.route(keyDown: true, keyCode: Self.v, flags: Self.control | Self.capsLock | Self.nonCoalesced) == .askMain,
                "⌃V with Caps Lock on")
        #expect(state.route(keyDown: true, keyCode: Self.v, flags: 0) == .pass, "V")
        #expect(state.route(keyDown: true, keyCode: Self.v, flags: Self.shift) == .pass, "⇧V")
        #expect(state.route(keyDown: true, keyCode: Self.v, flags: Self.command) == .pass, "⌘V")
        #expect(state.route(keyDown: true, keyCode: Self.v, flags: Self.control | Self.shift) == .pass, "⌃⇧V")
        #expect(state.route(keyDown: true, keyCode: Self.v, flags: Self.control | Self.option) == .pass, "⌃⌥V")
        #expect(state.route(keyDown: true, keyCode: Self.v, flags: Self.control | Self.command) == .pass, "⌃⌘V")
        #expect(state.route(keyDown: false, keyCode: Self.v, flags: Self.control) == .pass, "⌃V's key up, its key down not taken")
    }

    /// A panel (or the autocomplete suggestion, or a command that takes ⌘V) shown: every key down is the main thread's.
    @Test func attachedWithAPanelShownEveryKeyDownAsksTheMainThread() {
        var state = Self.attached(wantsKeys: true)
        for key in Self.keys {
            for flags in [0, Self.shift, Self.control, Self.option, Self.command, Self.control | Self.shift, Self.realControl] {
                #expect(state.route(keyDown: true, keyCode: key, flags: flags) == .askMain, "key \(key) flags \(flags)")
            }
            #expect(state.route(keyDown: false, keyCode: key, flags: 0) == .pass, "key \(key)'s key up, its key down not taken")
        }
    }

    @Test func theKeyUpOfAKeyTakenIsTakenOnce() {
        var state = Self.attached(wantsKeys: true)
        #expect(state.route(keyDown: true, keyCode: Self.down, flags: 0) == .askMain)
        state.took(keyCode: Self.down)
        #expect(state.takenKeys == [Self.down])
        state.wantsKeys = false  // the panel the key went to closed
        #expect(state.route(keyDown: false, keyCode: Self.up, flags: 0) == .pass, "another key's key up")
        #expect(state.route(keyDown: false, keyCode: Self.down, flags: 0) == .take)
        #expect(state.takenKeys.isEmpty, "the key taken isn't forgotten after its key up")
        #expect(state.route(keyDown: false, keyCode: Self.down, flags: 0) == .pass, "a second key up of it")
    }

    /// A hung main thread cannot publish a new focus or close the panel. Typing and system shortcuts must
    /// still work even if the last published panel stays around indefinitely.
    @Test func whileTheMainThreadIsBehindKeysPassWithoutAskingItUntilItAnswers() {
        var state = Self.attached(wantsKeys: true)
        state.mainDidNotAnswer()
        let space: Int64 = 49
        let keys: [(Int64, UInt64)] = [
            (Self.a, 0), (Self.a, Self.shift), (Self.v, 0), (space, 0),
            (Self.tab, Self.command), (space, Self.control), (Self.escape, Self.option | Self.command),
            (space, Self.command), (Self.a, Self.command), (Self.a, Self.control)
        ]
        for (key, flags) in keys {
            for down in [true, false] {
                #expect(state.route(keyDown: down, keyCode: key, flags: flags) == .pass,
                        "key \(key) flags \(flags) down \(down)")
            }
        }
        #expect(state.mainBehind && state.takenKeys.isEmpty)
        state.mainAnswers()
        #expect(state.route(keyDown: true, keyCode: Self.a, flags: 0) == .askMain)
    }

    /// While the main thread catches up, panel keys still belong to the panel, including their releases.
    @Test func whileTheMainThreadIsBehindPanelKeysAreTakenWithoutAskingIt() {
        var state = Self.attached(wantsKeys: true)
        state.took(keyCode: Self.escape)
        state.mainDidNotAnswer()
        #expect(state.mainBehind)
        for key in [Self.down, Self.up, Self.right, Self.returnKey, Self.tab] {
            #expect(state.route(keyDown: true, keyCode: key, flags: 0) == .take)
            #expect(state.route(keyDown: false, keyCode: key, flags: 0) == .take)
        }
        state.wantsKeys = false
        #expect(state.route(keyDown: true, keyCode: Self.returnKey, flags: 0) == .pass, "nothing shown")
        #expect(state.route(keyDown: false, keyCode: Self.escape, flags: 0) == .take, "the key up of a key taken before")
        state.mainAnswers()
        #expect(!state.mainBehind)
        #expect(state.route(keyDown: true, keyCode: Self.v, flags: Self.control) == .askMain)
        state.wantsKeys = true
        #expect(state.route(keyDown: true, keyCode: Self.a, flags: 0) == .askMain)
    }

    @Test func whileTheMainThreadIsBehindCommandVIsTakenOnlyWhenWantsKeys() {
        var state = Self.attached(wantsKeys: true)
        state.mainDidNotAnswer()
        for flags in [Self.command, Self.command | Self.nonCoalesced, Self.command | Self.capsLock] {
            #expect(state.route(keyDown: true, keyCode: Self.v, flags: flags) == .take, "⌘V down \(flags)")
            #expect(state.route(keyDown: false, keyCode: Self.v, flags: flags) == .take, "⌘V up \(flags)")
        }
        for flags in [Self.command | Self.shift, Self.command | Self.option, Self.command | Self.control] {
            #expect(state.route(keyDown: true, keyCode: Self.v, flags: flags) == .pass, "modified ⌘V \(flags)")
        }
        state.wantsKeys = false
        #expect(state.route(keyDown: true, keyCode: Self.v, flags: Self.command) == .pass, "⌘V with nothing shown")
    }

    @Test func detachForgetsTheKeysTakenAndThePanel() {
        var state = Self.attached(wantsKeys: true)
        state.took(keyCode: Self.down)
        state.took(keyCode: Self.escape)
        #expect(state.takenKeys == [Self.down, Self.escape])
        state.detach()
        #expect(!state.attached && !state.wantsKeys && state.takenKeys.isEmpty)
        #expect(state.route(keyDown: false, keyCode: Self.down, flags: 0) == .pass)
        #expect(state.route(keyDown: true, keyCode: Self.v, flags: Self.control) == .pass)
        state.attach()
        #expect(state.route(keyDown: true, keyCode: Self.a, flags: 0) == .pass, "attached again: no panel shown yet")
        #expect(state.route(keyDown: false, keyCode: Self.escape, flags: 0) == .pass, "a key taken before the detach")
    }

    // MARK: - MainQueueAsk: the main thread asked, within a limit

    @MainActor @Test func onTheMainThreadTheWorkRunsAtOnce() {
        let ran = OSAllocatedUnfairLock(initialState: 0)
        let answer = MainQueueAsk.ask(within: 0.1) {
            ran.withLock { $0 += 1 }
            return 42
        }
        #expect(answer == 42 && ran.withLock { $0 } == 1)
    }

    @Test func offTheMainThreadTheWorkRunsOnTheMainThreadAndItsAnswerComesBack() async {
        let (answer, _) = await Self.askFromAThread(within: 10) { Thread.isMainThread }
        #expect(answer == true, "answered \(String(describing: answer))")
    }

    /// The main thread held (as a hang holds it): the ask gives up at about its limit, well before the hold ends; the
    /// work never runs, `late` runs in its place once the main thread gets to it.
    @MainActor @Test func offTheMainThreadItGivesUpWithinTheLimitWhileTheMainThreadIsHeld() async throws {
        let asked = OSAllocatedUnfairLock(initialState: Asked())
        let go = DispatchSemaphore(value: 0), done = DispatchSemaphore(value: 0)
        let asker = Thread {
            _ = go.wait(timeout: .now() + 30)
            let start = Date()
            let answer = MainQueueAsk.ask(within: 0.2, late: { asked.withLock { $0.late += 1 } }) {
                asked.withLock { $0.work += 1 }
                return 1
            }
            asked.withLock { $0.answer = answer; $0.seconds = Date().timeIntervalSince(start) }
            done.signal()
        }
        asker.start()
        go.signal()
        let returned = Self.holdUp(until: done)  // the test's own main thread, held as a hang holds it
        let whileHeld = asked.withLock { $0 }
        #expect(returned == .success, "the ask waited for the main thread past its limit")
        #expect(whileHeld.answer == nil, "answered \(String(describing: whileHeld.answer)) though the main thread was held")
        #expect(whileHeld.seconds >= 0.15 && whileHeld.seconds < 0.7, "gave up after \(whileHeld.seconds) s, the limit 0.2 s")
        #expect(whileHeld.work == 0 && whileHeld.late == 0, "ran on the main thread while it was held: \(whileHeld)")

        for _ in 0..<100 where asked.withLock({ $0.late }) == 0 {
            try await Task.sleep(for: .milliseconds(100))
        }
        let after = asked.withLock { $0 }
        #expect(after.late == 1, "late ran \(after.late) times once the main thread was free")
        #expect(after.work == 0, "the work ran after the ask gave up on it")
    }

    /// A synchronous call to the client gets stuck after the main thread has begun handling the key. The asking
    /// thread must be able to return before that call finishes. Another test can hold the main thread before entry.
    @Test func startingTheWorkDoesNotRemoveTheDeadline() async throws {
        for _ in 0..<20 {
            let asked = OSAllocatedUnfairLock(initialState: Asked())
            let release = DispatchSemaphore(value: 0)
            let (answer, seconds) = await Self.askFromAThread(within: 0.1, late: { asked.withLock { $0.late += 1 } }) {
                asked.withLock { $0.work += 1 }
                _ = release.wait(timeout: .now() + 1)
                return 7
            }
            release.signal()
            await MainActor.run {}
            let ran = asked.withLock { $0 }
            guard ran.work > 0 else { continue }
            #expect(answer == nil)
            #expect(seconds < 0.7, "the tap waited \(seconds) s despite a 0.1 s deadline")
            #expect(ran.work == 1 && ran.late == 0, "\(ran)")
            return
        }
        Issue.record("the main thread never started the work within 0.1 s in 20 tries")
    }

    /// Holds up the calling thread (a test's own: no shipped code waits on the main one) until `done` is signalled (3 s
    /// at most), about 1 s in all; whether `done` was signalled.
    static func holdUp(until done: DispatchSemaphore) -> DispatchTimeoutResult {
        let heldFrom = Date()
        let returned = done.wait(timeout: .now() + 3)
        Thread.sleep(forTimeInterval: max(0, 1 - Date().timeIntervalSince(heldFrom)))  // held about 1 s in all
        return returned
    }

    struct Asked: Sendable {
        var answer: Int?
        var seconds: TimeInterval = 0
        var work = 0, late = 0
    }

    /// `MainQueueAsk.ask` made on a thread of its own: its answer and how long it took.
    static func askFromAThread<T: Sendable>(within limit: TimeInterval, late: @escaping @Sendable @MainActor () -> Void = {},
                                            _ work: @escaping @Sendable @MainActor () -> T) async -> (T?, TimeInterval) {
        await withCheckedContinuation { continuation in
            Thread {
                let start = Date()
                let answer = MainQueueAsk.ask(within: limit, late: late, work)
                continuation.resume(returning: (answer, Date().timeIntervalSince(start)))
            }.start()
        }
    }

    // MARK: - The tap, in the input method's sources

    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// The Swift source at `path` without comments.
    func code(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.range(of: "//").map { line[..<$0.lowerBound] } ?? line }
            .joined(separator: "\n")
    }

    @Test func theKeyTapIsOffTheMainRunLoopAndAsksTheMainThreadWithinALimit() throws {
        let keyGuard = try code("Sources/AllInOneIME/KeyGuard.swift")
        #expect(!keyGuard.contains("CFRunLoopGetMain"), "the tap's source is on the main run loop")
        #expect(keyGuard.contains("KeyTapState"), "the tap doesn't route keys by KeyTapState")
        #expect(keyGuard.contains("MainQueueAsk.ask("), "the tap doesn't ask the main thread within a limit")
    }

    @Test func aTapTurnedOffForBeingSlowIsLogged() throws {
        let keyGuard = try code("Sources/AllInOneIME/KeyGuard.swift")
        #expect(keyGuard.contains("tapDisabledByTimeout"))
        #expect(keyGuard.contains("key tap timed out"), "no log line says the key tap timed out")
    }
}
