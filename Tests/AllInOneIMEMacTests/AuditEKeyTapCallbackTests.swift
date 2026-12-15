import Foundation
import Testing

/// Drive the real tap callback with local CGEvents. No system event tap, posted keys or visible windows.
@Suite(.serialized)
struct AuditEKeyTapCallbackTests {
    @Test func aStallCannotSendReturnOrFollowingPanelKeysToTheApp() throws {
        let report = try ControllerOffMainChild.run("tap-stall")
        #expect(report["finished"] == "true", "the tap waited on the held main thread")
        #expect(report["passed"] == "0", "panel keys reached the app: \(report)")
        #expect(report["handled"] == "0", "an expired request ran after recovery")
        #expect(report["recovered"] == "true")
    }

    @Test func aStuckClientCannotHoldTheTapOrReleaseReturnToTheApp() throws {
        let report = try ControllerOffMainChild.run("tap-client")
        #expect(report["bounded"] == "true", "the tap waited for the client: \(report)")
        #expect(report["handled"] == "1", "a second request ran while the first was stuck")
        #expect(report["passed"] == "0", "Return or ⌃V reached the app: \(report)")
    }

    @Test func aRequestWaitingForTheMainThreadCannotMoveWithFocus() throws {
        let report = try ControllerOffMainChild.run("tap-queued")
        #expect(report["asked"] == "true")
        #expect(report["old"] == "0" && report["new"] == "0", "the request outlived its field: \(report)")
        #expect(report["passed"] == "0", "Return escaped during the switch")
        #expect(report["staleUp"] == "false", "the new field inherited the old key")
    }

    @Test func changingFocusInsideTheHandlerDoesNotGiveTheNextFieldAKeyUp() throws {
        let report = try ControllerOffMainChild.run("tap-started")
        #expect(report["old"] == "1" && report["new"] == "0")
        #expect(report["passed"] == "0")
        #expect(report["staleUp"] == "false", "an old answer registered a release in the new field")
    }

    @Test func aKeyImmediatelyAfterShowingAPanelOrSuggestionIsRoutedBeforeTheRunLoopTurns() throws {
        let report = try ControllerOffMainChild.run("tap-show")
        for window in ["panel", "ghost"] {
            #expect(report[window] == "true", "the child's \(window) didn't show")
            #expect(report[window + "Key"] == "true", "the first key passed: \(report)")
            #expect(report[window + "Hidden"] == "true", "still intercepting after hide: \(report)")
        }
    }

    @Test func theTapRecordsAMarkedKeyBeforePassingItOn() throws {
        let report = try ControllerOffMainChild.run("tap-posted")
        #expect(report["passed"] == "true")
        #expect(report["first"] == "true" && report["duplicate"] == "true", "lost a posted ⌃V: \(report)")
    }

    @Test func aDisableNotificationCannotTurnTheTapBackOnAfterDetach() throws {
        let report = try ControllerOffMainChild.run("tap-detach")
        #expect(report["enabled"] == "false", "the callback enabled a detached tap: \(report)")
    }

    @Test func aStallDuringAnUnfinishedCommandDoesNotPassCommandVToTheApp() throws {
        let report = try ControllerOffMainChild.run("tap-command-paste")
        #expect(report["draft"] == "true", "unfinished command draft wasn't active: \(report)")
        #expect(report["finished"] == "true", "the tap waited on the held main thread: \(report)")
        #expect(report["passed"] == "0", "⌘V passed to the host app during a stall: \(report)")
        #expect(report["recovered"] == "true", "the tap didn't recover after the stall: \(report)")
    }

    @Test func aStalledTapReenableDoesNotBlockPublishOrDetachOnTheMainThread() throws {
        let report = try ControllerOffMainChild.run("tap-reenable-stall")
        #expect(report["published"] == "true", "publish didn't run during the stalled re-enable: \(report)")
        let publishSeconds = try #require(report["publishSeconds"].flatMap(Double.init), "\(report)")
        let detachSeconds = try #require(report["detachSeconds"].flatMap(Double.init), "\(report)")
        #expect(publishSeconds < 0.3, "main-thread publish blocked \(publishSeconds) s on stalled re-enable: \(report)")
        #expect(detachSeconds < 0.3, "main-thread detach blocked \(detachSeconds) s on stalled re-enable: \(report)")
        #expect(report["enabled"] == "false", "the tap ended enabled after detach: \(report)")
    }

    /// Give the child access to the file-private callback. The signal lets the test change focus precisely after
    /// routing and before the main queue answers, without guessing how long to sleep on a busy test machine.
    static func copyGuard(_ source: URL, to directory: URL) throws -> String {
        let copy = directory.appendingPathComponent(source.lastPathComponent)
        let code = try String(contentsOf: source, encoding: .utf8)
            .replacingOccurrences(of: "CGEvent.tapEnable(", with: "TestPort.tapEnable(")
        try (code + "\n" + harness).write(to: copy, atomically: true, encoding: .utf8)
        return copy.path
    }

    static let harness = #"""
    import AllInOneIMECore

    private func AXIsProcessTrusted() -> Bool { false }

    // Let detach overtake a pending enable if it can. If the two are serialized, finish the enable first.
    private enum TestPort {
        final class Stall: @unchecked Sendable {
            let enabling = DispatchSemaphore(value: 0)
            let release = DispatchSemaphore(value: 0)
            let finished = DispatchSemaphore(value: 0)
        }
        struct StallSlot: Sendable {
            var stall: Stall?
            var entered = false
        }

        static let enabling = DispatchSemaphore(value: 0)
        static let disabled = DispatchSemaphore(value: 0)
        static let enabled = OSAllocatedUnfairLock(initialState: true)
        static let waitOnDisabled = OSAllocatedUnfairLock(initialState: true)
        static let stallSlot = OSAllocatedUnfairLock(initialState: StallSlot())

        static func tapEnable(tap: CFMachPort, enable: Bool) {
            if enable {
                let stall: Stall? = stallSlot.withLock { slot in
                    guard let active = slot.stall else { return nil }
                    slot.entered = true
                    return active
                }
                if let stall {
                    stall.enabling.signal()
                    _ = stall.release.wait(timeout: .now() + 1)
                    enabled.withLock { $0 = true }
                    stall.finished.signal()
                    return
                }
                enabling.signal()
                if waitOnDisabled.withLock({ $0 }) { _ = disabled.wait(timeout: .now() + 1) }
            }
            enabled.withLock { $0 = enable }
            if !enable { disabled.signal() }
        }
    }

    private extension KeyGuard {
        func installTestPort() {
            guard let port = CFMachPortCreate(nil, { _, _, _, _ in }, nil, nil) else { exit(3) }
            tap = port
            keyTap.port = port
        }
    }

    private enum MainQueueAsk {
        static let asked = DispatchSemaphore(value: 0)

        static func ask<T: Sendable>(within limit: TimeInterval, late: @escaping @Sendable @MainActor () -> Void = {},
                                     _ work: @escaping @Sendable @MainActor () -> T) -> T? {
            asked.signal()
            return AllInOneIMEMac.MainQueueAsk.ask(within: limit, late: late, work)
        }
    }

    @MainActor
    enum TapCheck {
        static let first = NSObject(), second = NSObject()

        nonisolated static func took(_ key: CGKeyCode, down: Bool = true, flags: CGEventFlags = []) -> Bool {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down) else { exit(3) }
            event.flags = flags
            return keyTap.callback(down ? .keyDown : .keyUp, event) == nil
        }

        static func run(_ way: String) {
            OffMain.make()
            KeyGuard.shared.disabled = false
            switch way {
            case "tap-show": show()
            case "tap-stall": stall()
            case "tap-client": stuckClient()
            case "tap-posted": posted()
            case "tap-detach": detach()
            case "tap-command-paste": commandPasteDuringStall()
            case "tap-reenable-stall": reenableStall()
            case "tap-queued", "tap-started": focus(queued: way == "tap-queued")
            default: exit(3)
            }
        }

        static func detach() {
            KeyGuard.shared.attach(first, wantsKeys: { true }) { _ in true }
            KeyGuard.shared.installTestPort()
            let done = DispatchSemaphore(value: 0)
            Thread {
                guard let event = CGEvent(source: nil) else { exit(3) }
                _ = keyTap.callback(.tapDisabledByUserInput, event)
                TestPort.enabling.signal()  // also allow a callback that queues re-enabling on the main thread
                done.signal()
            }.start()
            guard TestPort.enabling.wait(timeout: .now() + 3) == .success else { exit(3) }
            KeyGuard.shared.detach(first)
            guard done.wait(timeout: .now() + 3) == .success else { exit(3) }
            OffMain.pump(0.05)
            OffMain.say("enabled", TestPort.enabled.withLock { $0 })
        }

        static func press(_ characters: String, code: UInt16, shift: Bool = false, into field: OffMainField) {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: shift ? [.shift] : [],
                                         timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil,
                                         characters: characters, charactersIgnoringModifiers: shift ? "2" : characters,
                                         isARepeat: false, keyCode: code)!
            if !OffMain.controller.handle(event, client: field) {
                field.insertText(characters, replacementRange: NSRange(location: NSNotFound, length: 0))
            }
        }

        static func commandPasteDuringStall() {
            UpdateController.shared.checksInBackground = false
            let field = OffMainField()
            field.app = "com.apple.Terminal"
            OffMain.controller.activateServer(field)
            press("@", code: 19, shift: true, into: field)
            press("q", code: 12, into: field)
            press("\t", code: 48, into: field)
            OffMain.pump(0.05)
            let draft = OffMain.controller.composer.isCommandDraft && OffMain.controller.composer.pastesIntoCommand
            OffMain.say("draft", draft)
            let counts = OffMainCount()
            let done = DispatchSemaphore(value: 0)
            Thread {
                if !took(125) { counts.add("triggerPassed") }
                if !took(125, down: false) { counts.add("triggerPassed") }
                for flags: CGEventFlags in [.maskCommand, [.maskCommand, .maskNonCoalesced]] {
                    if !took(9, flags: flags) { counts.add("passed") }
                    if !took(9, down: false, flags: flags) { counts.add("passed") }
                }
                done.signal()
            }.start()
            OffMain.say("finished", done.wait(timeout: .now() + 1.5) == .success)
            OffMain.say("passed", counts.get("passed"))
            let recovered = OffMain.pump(2) { !keyTap.state.withLock { $0.mainBehind } }
            OffMain.say("recovered", recovered)
        }

        static func reenableStall() {
            TestPort.waitOnDisabled.withLock { $0 = false }
            var want = true
            let publishCount = OffMainCount()
            KeyGuard.shared.attach(first, wantsKeys: {
                publishCount.add("checks")
                return want
            }) { _ in true }
            KeyGuard.shared.installTestPort()

            func runWhileStalled(_ action: @MainActor () -> Void) -> TimeInterval {
                let stall = TestPort.Stall()
                TestPort.stallSlot.withLock { $0 = TestPort.StallSlot(stall: stall, entered: false) }
                let done = DispatchSemaphore(value: 0)
                Thread {
                    guard let event = CGEvent(source: nil) else { exit(3) }
                    _ = keyTap.callback(.tapDisabledByUserInput, event)
                    if !TestPort.stallSlot.withLock({ $0.entered }) {
                        Thread.sleep(forTimeInterval: 0.05)
                        if !TestPort.stallSlot.withLock({ $0.entered }) { stall.enabling.signal() }
                    }
                    done.signal()
                }.start()
                guard stall.enabling.wait(timeout: .now() + 3) == .success else { exit(3) }
                let start = ProcessInfo.processInfo.systemUptime
                action()
                let seconds = ProcessInfo.processInfo.systemUptime - start
                let entered: Bool = TestPort.stallSlot.withLock { slot in
                    slot.stall = nil
                    return slot.entered
                }
                stall.release.signal()
                if entered {
                    guard stall.finished.wait(timeout: .now() + 3) == .success else { exit(3) }
                }
                guard done.wait(timeout: .now() + 3) == .success else { exit(3) }
                return seconds
            }

            let checksBefore = publishCount.get("checks")
            let publishSeconds = runWhileStalled {
                want = false
                CandidatePanel.publishKeys?(false)
            }
            OffMain.pump(0.05)
            OffMain.say("published", publishCount.get("checks") > checksBefore)
            OffMain.say("publishSeconds", publishSeconds)

            let detachSeconds = runWhileStalled {
                KeyGuard.shared.detach(first)
            }
            _ = OffMain.pump(1.0) { !TestPort.enabled.withLock { $0 } }
            OffMain.pump(0.05)
            OffMain.say("detachSeconds", detachSeconds)
            OffMain.say("enabled", TestPort.enabled.withLock { $0 })
        }

        // The mark at the tap is the only evidence of this post. Deliver the app's restamped copy
        // immediately, before anything enqueued on the main thread can run.
        static func posted() {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: true) else { exit(3) }
            event.flags = .maskControl
            // A synthetic event can start at zero. Use the posting clock before the app restamps it.
            event.timestamp = UInt64(ProcessInfo.processInfo.systemUptime * 1_000_000_000)
            event.setIntegerValueField(.eventSourceUserData, value: PostedKeys.marker)
            OffMain.say("passed", keyTap.callback(.keyDown, event) != nil)
            guard let data = event.data, let copy = CGEvent(withDataAllocator: nil, data: data),
                  !PostedKeys.isMarked(copy) else { exit(3) }
            copy.timestamp += 30_000_000
            guard let key = NSEvent(cgEvent: copy) else { exit(3) }
            OffMain.say("first", TerminalPaste.isOurs(key))
            _ = OffMain.pump(0.05)
            OffMain.say("duplicate", TerminalPaste.isOurs(key))
        }

        // The client starts handling Return, then hangs until the tap has answered both key presses.
        // Its eventual false answer comes too late for the tap to pass Return on.
        static func stuckClient() {
            let counts = OffMainCount()
            let done = DispatchSemaphore(value: 0)
            KeyGuard.shared.attach(first, wantsKeys: { true }) { _ in
                counts.add("handled")
                if counts.get("handled") == 1 {
                    OffMain.say("bounded", done.wait(timeout: .now() + 1.5) == .success)
                }
                return false
            }
            Thread {
                for down in [true, false] where !took(36, down: down) { counts.add("passed") }
                for down in [true, false] where !took(9, down: down, flags: .maskControl) { counts.add("passed") }
                done.signal()
                counts.add("finished")
            }.start()
            guard OffMain.pump(5, until: { counts.get("finished") == 1 }) else { exit(3) }
            for key in ["passed", "handled"] { OffMain.say(key, counts.get(key)) }
        }

        static func stall() {
            let counts = OffMainCount()
            KeyGuard.shared.attach(first, wantsKeys: { true }) { _ in counts.add("handled"); return true }
            let done = DispatchSemaphore(value: 0)
            Thread {
                for code: CGKeyCode in [36, 125, 48, 53] {
                    if !took(code) { counts.add("passed") }
                    if !took(code, down: false) { counts.add("passed") }
                }
                done.signal()
            }.start()
            OffMain.say("finished", done.wait(timeout: .now() + 1.5) == .success)
            OffMain.say("passed", counts.get("passed"))
            let recovered = OffMain.pump(2) { !keyTap.state.withLock { $0.mainBehind } }
            OffMain.say("handled", counts.get("handled"))
            OffMain.say("recovered", recovered && took(36) && counts.get("handled") == 1)
        }

        static func focus(queued: Bool) {
            let counts = OffMainCount()
            @MainActor func switchFields() {
                KeyGuard.shared.detach(first)
                KeyGuard.shared.attach(second, wantsKeys: { true }) { _ in counts.add("new"); return true }
            }
            KeyGuard.shared.attach(first, wantsKeys: { true }) { _ in
                counts.add("old")
                if !queued { switchFields() }
                return true
            }
            Thread {
                if !took(36) { counts.add("passed") }
                counts.add("done")
            }.start()
            if queued {
                OffMain.say("asked", MainQueueAsk.asked.wait(timeout: .now() + 3) == .success)
                switchFields()
            }
            guard OffMain.pump(3, until: { counts.get("done") == 1 }) else { exit(3) }
            for key in ["passed", "old", "new"] { OffMain.say(key, counts.get(key)) }
            OffMain.say("staleUp", took(36, down: false))
        }

        static func show() {
            let panel = CandidatePanel.shared, ghost = GhostOverlay.shared
            panel.alphaValue = 0
            panel.ignoresMouseEvents = true
            GhostOverlay.watchesPointer = false
            KeyGuard.shared.attach(OffMain.controller, wantsKeys: { OffMain.controller.wantsKeysAtTap }) { _ in true }
            let line = NSRect(x: 120, y: 320, width: 1, height: 18)
            panel.take(by: OffMain.controller, .session({ _ in }))
            panel.show(.notice("test"), anchor: line)
            OffMain.say("panel", panel.isShowing)
            OffMain.say("panelKey", took(36) && took(36, down: false))
            panel.hide()
            OffMain.say("panelHidden", !took(36))
            ghost.owner = OffMain.controller
            OffMain.say("ghost", ghost.show("suggestion", at: .init(line: line, x: line.minX, font: nil)))
            OffMain.say("ghostKey", took(48) && took(48, down: false))
            ghost.hide()
            OffMain.say("ghostHidden", !took(48))
        }
    }
    """#
}
