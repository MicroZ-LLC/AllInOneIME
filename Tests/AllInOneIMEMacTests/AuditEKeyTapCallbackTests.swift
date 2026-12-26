import Foundation
import Testing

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

    @Test func aFieldMacOSNeverToldUsOfIsTheActiveOneOnceAKeyComes() throws {
        let report = try ControllerOffMainChild.run("tap-untold-field")
        #expect(report["before"] == "false" && report["afterKey"] == "true", "the field in front as the input method starts: \(report)")
        #expect(report["afterLeaving"] == "false" && report["afterNextKey"] == "true", "\(report)")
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

    static func copyGuard(_ source: URL, to directory: URL) throws -> String {
        let copy = directory.appendingPathComponent(source.lastPathComponent)
        let code = try String(contentsOf: source, encoding: .utf8)
            .replacingOccurrences(of: "CGEvent.tapEnable(", with: "TestPort.tapEnable(")
            .replacingOccurrences(of: "guard AXIsProcessTrusted() else {", with: "guard tapTrusted() else {")
            .replacingOccurrences(of: "if AXIsProcessTrusted() {", with: "if tapTrusted() {")
        try [code, harness, MagicChordTakeoverKeyTapAcceptanceTests.harness, MagicChordOutsideFieldAcceptanceTests.harness,
             SharedCombinationHarness.swift, FastKeysOrderHarness.swift, EmptiedBoxHarness.swift]
            .joined(separator: "\n").write(to: copy, atomically: true, encoding: .utf8)
        return copy.path
    }

    static let harness = #"""
    import AllInOneIMECore

    private func tapTrusted() -> Bool { false }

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
        /// The thread of each call, in order: "main", else the thread's name (FollowUpDETap.enableThread).
        static let calls = OSAllocatedUnfairLock(initialState: [String]())

        static func tapEnable(tap: CFMachPort, enable: Bool) {
            calls.withLock { $0.append(Thread.isMainThread ? "main" : Thread.current.name ?? "") }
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
            case "tap-untold-field": untoldField()
            case "tap-command-paste": commandPasteDuringStall()
            case "tap-reenable-stall": reenableStall()
            case "tap-queued", "tap-started": focus(queued: way == "tap-queued")
            // Follow-up D/E's (Acceptance/FollowUpDEKeyTapTests.swift).
            case "tap-de-late-paste-during", "tap-de-late-paste-after", "tap-de-late-paste-same":
                FollowUpDETap.latePaste(switching: String(way.dropFirst("tap-de-late-paste-".count)))
            case "tap-de-field-queued", "tap-de-field-started": FollowUpDETap.fieldChange(queued: way == "tap-de-field-queued")
            case "tap-de-ghost-command-v": FollowUpDETap.ghostCommandV()
            case "tap-de-command-v-delivered": FollowUpDETap.commandVDelivered()
            case "tap-de-enable-thread": FollowUpDETap.enableThread()
            case let name where name.hasPrefix("tap-takeover-"): TakeoverTap.run(name)
            case let name where name.hasPrefix("tap-outside-"): OutsideTap.run(name)
            case let name where name.hasPrefix("tap-shared-"): SharedCombination.run(name)
            default: KeyOrder.run(way)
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

        static func untoldField() {
            UpdateController.shared.checksInBackground = false
            let field = OffMainField()
            func sayActive(_ when: String) { OffMain.say(when, AllInOneIMEInputController.activeController === OffMain.controller) }
            sayActive("before")
            press("a", code: 0, into: field)
            sayActive("afterKey")
            OffMain.controller.deactivateServer(field)
            sayActive("afterLeaving")
            press("a", code: 0, into: field)
            sayActive("afterNextKey")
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
            press("\r", code: 36, into: OffMainField())
            ghost.owner = OffMain.controller
            OffMain.say("ghost", ghost.show("suggestion", at: .init(line: line, x: line.minX, font: nil)))
            OffMain.say("ghostKey", took(48) && took(48, down: false))
            ghost.hide()
            OffMain.say("ghostHidden", !took(48))
        }
    }

    import Carbon
    import InputMethodKit

    /// A text field of `app` for follow-up D/E's ways. Asked which app it is in, it runs `whenAsked` first: an app slow
    /// to answer over XPC, the input method's main thread waiting there.
    final class FollowUpDEField: NSObject, IMKTextInput {
        var document = ""
        let app: String
        var whenAsked: (() -> Void)?
        init(app: String) { self.app = app }

        func insertText(_ string: Any!, replacementRange: NSRange) {
            document += (string as? NSAttributedString)?.string ?? string as? String ?? ""
        }
        func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {}
        func selectedRange() -> NSRange { NSRange(location: (document as NSString).length, length: 0) }
        func markedRange() -> NSRange { NSRange(location: NSNotFound, length: 0) }
        func attributedSubstring(from range: NSRange) -> NSAttributedString! {
            let whole = document as NSString
            guard range.location != NSNotFound, NSMaxRange(range) <= whole.length else { return nil }
            return NSAttributedString(string: whole.substring(with: range))
        }
        func length() -> Int { (document as NSString).length }
        func characterIndex(for point: NSPoint, tracking mappingMode: IMKLocationToOffsetMappingMode,
                            inMarkedRange: UnsafeMutablePointer<ObjCBool>!) -> Int { NSNotFound }
        func attributes(forCharacterIndex index: Int, lineHeightRectangle lineRect: UnsafeMutablePointer<NSRect>!) -> [AnyHashable: Any]! {
            lineRect?.pointee = FollowUpDETap.line
            return [:]
        }
        func validAttributesForMarkedText() -> [Any]! { [] }
        func overrideKeyboard(withKeyboardNamed keyboardUniqueName: String!) {}
        func selectMode(_ modeIdentifier: String!) {}
        func supportsUnicode() -> Bool { true }
        func bundleIdentifier() -> String! {
            whenAsked?()
            return app
        }
        func windowLevel() -> CGWindowLevel { CGWindowLevelForKey(.normalWindow) }
        func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool { false }
        func uniqueClientIdentifierString() -> String! { "followupde-\(app)" }
        func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { nil }
        func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect { FollowUpDETap.line }
    }

    /// Follow-up D/E of 0.7.8's review (Acceptance/FollowUpDEKeyTapTests.swift): the real tap callback and KeyGuard, the
    /// real controller answering the keys handed to it.
    @MainActor
    enum FollowUpDETap {
        static let line = NSRect(x: 420, y: 560, width: 1, height: 18)
        /// What each key used here types (a synthetic CGEvent's characters would be the keyboard layout's).
        static let typed: [UInt16: String] = [0: "a", 9: "v", 36: "\r", 48: "\t", 53: "\u{1B}", 125: "\u{F701}"]

        /// The key down of `code` as the app hands it over.
        static func keyDown(_ code: UInt16, _ modifiers: NSEvent.ModifierFlags = []) -> NSEvent {
            let plain = typed[code] ?? ""
            let characters = code == 9 && modifiers == .control ? "\u{16}" : plain
            guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                                               timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil,
                                               characters: characters, charactersIgnoringModifiers: plain, isARepeat: false,
                                               keyCode: code) else { exit(3) }
            return event
        }

        /// A key at the tap answered as `keyAtTap` answers it, for `field`: IMK gives a controller made here no client
        /// (`client()` is nil, so `keyAtTap` would leave every key), so `keyAtTap`'s gate is here, then `handleKeyDown`
        /// at the tap.
        static func atTap(_ event: CGEvent, in field: IMKTextInput) -> Bool? {
            guard let controller = OffMain.controller else { return nil }
            let code = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
            let flags = event.flags.intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift])
            let isV = code == 9, commandV = isV && flags == .maskCommand && controller.composer.pastesIntoCommand
            guard !controller.hasMarkedText || commandV else { return nil }
            let ghost = GhostOverlay.shared.isVisible && GhostOverlay.shared.owner === controller
            guard CandidatePanel.shared.isShowing || ghost || (isV && flags == .maskControl) || commandV else { return nil }
            var modifiers: NSEvent.ModifierFlags = []
            if flags.contains(.maskCommand) { modifiers.insert(.command) }
            if flags.contains(.maskControl) { modifiers.insert(.control) }
            if flags.contains(.maskAlternate) { modifiers.insert(.option) }
            if flags.contains(.maskShift) { modifiers.insert(.shift) }
            controller.atTap = true
            defer { controller.atTap = false }
            return controller.handleKeyDown(keyDown(code, modifiers), client: field)
        }

        /// E1. Clipboard history's panel up in a field of one app, ⌃V again at the tap (the app's own paste: ⌘V here). The
        /// main thread starts the handler at once; it then waits on the field (an app slow over XPC) until the tap gave up
        /// on it and kept the key, ⌘Tab passing meanwhile. `switching`: "during", the field left and another app's field
        /// activated (another controller, as IMK gives each app's) while the handler waits; "after", once the handler is
        /// done with the key, before what it left for after it; "same", never. The app's paste key the handler asked
        /// for is counted (`passPasteKey`, `passCommandV`, as the self-test counts them): nothing is posted.
        static func latePaste(switching: String) {
            UpdateController.shared.checksInBackground = false
            guard let controller = OffMain.controller,
                  let other = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else { exit(3) }
            let counts = OffMainCount()
            let field = FollowUpDEField(app: "com.example.first"), otherField = FollowUpDEField(app: "com.example.second")
            let now = Date()
            let history = [ClipboardHistoryItem(text: "an older copy", copiedAt: now - 120)]
            controller.services.clipboardHistory = ClipboardHistoryServices(state: { .recording }, items: { history },
                                                                           canPassPasteKey: { true }, firstShowing: { false },
                                                                           now: { now })
            controller.peekClipboard = { .text("the copy on the clipboard") }
            controller.readClipboard = { .text("the copy on the clipboard") }
            controller.passPasteKey = { counts.add("pasteKeys") }
            controller.passCommandV = { counts.add("pasteKeys") }
            other.services = controller.services
            other.applySettings()
            controller.activateServer(field)
            controller.clientOverride = field
            var (stalled, timedOut) = (false, false)
            let tapGaveUp = DispatchSemaphore(value: 0)
            func switchApps() {
                counts.add("switched")
                controller.deactivateServer(field)
                other.activateServer(otherField)
            }
            KeyGuard.shared.attach(controller, wantsKeys: { controller.wantsKeysAtTap }) { event in
                let taken = atTap(event, in: field)
                if stalled, switching == "after" { switchApps() }
                return taken
            }
            _ = controller.handle(keyDown(9, .control), client: field)  // ⌃V as the app hands it over: the panel opens
            OffMain.say("opened", OffMain.pump(3) { CandidatePanel.shared.isShowing && controller.session.clipboardShown })
            // The handler's first call of the field once the session took ⌃V again (the panel gone): it waits there.
            field.whenAsked = {
                guard !stalled, controller.atTap, !controller.session.clipboardShown else { return }
                stalled = true
                timedOut = tapGaveUp.wait(timeout: .now() + 3) == .success
                if switching == "during" { switchApps() }
            }
            Thread {
                if TapCheck.took(9, flags: .maskControl) { counts.add("kept") }
                if !TapCheck.took(48, flags: .maskCommand) { counts.add("tabPassed") }  // ⌘Tab: on to the system
                tapGaveUp.signal()
                counts.add("done")
            }.start()
            guard OffMain.pump(10, until: { counts.get("done") == 1 }) else { exit(3) }
            OffMain.pump(1)  // what the handler left for after the key
            OffMain.say("stalled", stalled)
            OffMain.say("timedOut", timedOut)
            for key in ["kept", "tabPassed", "switched", "pasteKeys"] { OffMain.say(key, counts.get(key)) }
            withExtendedLifetime((field, otherField, other)) {}
        }

        /// E3. Two fields share the controller (a page's: one IMK client for all of them), something of ours that takes
        /// keys shows in the first (`wantsKeys`), ⏎ at the tap. Accessibility tells another field of the app has the
        /// focus (`fieldChanged`), with no activation from IMK: before the main thread got to the key (`queued`), or while
        /// it answers it.
        static func fieldChange(queued: Bool) {
            UpdateController.shared.checksInBackground = false
            guard let controller = OffMain.controller else { exit(3) }
            let counts = OffMainCount()
            let field = FollowUpDEField(app: "com.example.page")
            controller.activateServer(field)
            KeyGuard.shared.attach(controller, wantsKeys: { true }) { _ in
                counts.add("handled")
                if !queued { controller.fieldChanged() }
                return true
            }
            Thread {
                if !TapCheck.took(36) { counts.add("passed") }
                counts.add("done")
            }.start()
            if queued {
                OffMain.say("asked", MainQueueAsk.asked.wait(timeout: .now() + 3) == .success)
                controller.fieldChanged()
            }
            guard OffMain.pump(3, until: { counts.get("done") == 1 }) else { exit(3) }
            for key in ["passed", "handled"] { OffMain.say(key, counts.get(key)) }
            OffMain.say("staleUp", TapCheck.took(36, down: false))
            withExtendedLifetime(field) {}
        }

        /// E7. Only the field's autocomplete suggestion shows (gray text after the caret: nothing that takes ⌘V); the main
        /// thread stops answering as a letter is typed (asked, kept: no answer in time), then ⌘V, down and up.
        static func ghostCommandV() {
            UpdateController.shared.checksInBackground = false
            GhostOverlay.watchesPointer = false
            guard let controller = OffMain.controller else { exit(3) }
            let field = FollowUpDEField(app: "com.example.notes")
            controller.activateServer(field)
            KeyGuard.shared.attach(controller, wantsKeys: { controller.wantsKeysAtTap }) { atTap($0, in: field) }
            GhostOverlay.shared.owner = controller
            let shown = GhostOverlay.shared.show("suggestion", at: .init(line: line, x: line.minX, font: nil))
            OffMain.say("ghostOnly", shown && controller.wantsKeysAtTap && !CandidatePanel.shared.isShowing
                        && !controller.composer.isCommandDraft)
            let counts = OffMainCount(), done = DispatchSemaphore(value: 0)
            Thread {
                _ = TapCheck.took(0)  // "a", asked while the main thread is held
                _ = TapCheck.took(0, down: false)
                if keyTap.state.withLock({ $0.mainBehind }) { counts.add("behind") }
                if !TapCheck.took(9, flags: .maskCommand) { counts.add("downPassed") }
                if !TapCheck.took(9, down: false, flags: .maskCommand) { counts.add("upPassed") }
                done.signal()
            }.start()
            OffMain.say("finished", done.wait(timeout: .now() + 3) == .success)  // the main thread held, as in a hang
            for key in ["behind", "downPassed", "upPassed"] { OffMain.say(key, counts.get(key)) }
            OffMain.say("recovered", OffMain.pump(3) { !keyTap.state.withLock { $0.mainBehind } })
            withExtendedLifetime(field) {}
        }

        /// E7. A command not run yet that takes ⌘V (`pastesIntoCommand`) in Terminal; the main thread stops answering as ↓
        /// is pressed (asked, kept: no answer in time), then ⌘V, down and up (kept from Terminal). Then the main thread
        /// answers again. The clipboard the command would read: the test's (`readClipboard`), counted.
        static func commandVDelivered() {
            UpdateController.shared.checksInBackground = false
            guard let controller = OffMain.controller else { exit(3) }
            let field = OffMainField()
            field.app = "com.apple.Terminal"
            controller.activateServer(field)
            TapCheck.press("@", code: 19, shift: true, into: field)
            TapCheck.press("q", code: 12, into: field)
            TapCheck.press("\t", code: 48, into: field)
            OffMain.pump(0.05)
            OffMain.say("draft", controller.composer.isCommandDraft && controller.composer.pastesIntoCommand)
            let counts = OffMainCount(), marker = "pasted-by-command-v"
            controller.readClipboard = {
                counts.add("reads")
                return .text(marker)
            }
            KeyGuard.shared.attach(controller, wantsKeys: { controller.wantsKeysAtTap }) { atTap($0, in: field) }
            let done = DispatchSemaphore(value: 0)
            Thread {
                _ = TapCheck.took(125)  // ↓, asked while the main thread is held
                _ = TapCheck.took(125, down: false)
                if keyTap.state.withLock({ $0.mainBehind }) { counts.add("behind") }
                if !TapCheck.took(9, flags: .maskCommand) { counts.add("passed") }
                if !TapCheck.took(9, down: false, flags: .maskCommand) { counts.add("passed") }
                done.signal()
            }.start()
            OffMain.say("finished", done.wait(timeout: .now() + 3) == .success)  // the main thread held, as in a hang
            _ = OffMain.pump(3) { counts.get("reads") > 0 }
            OffMain.pump(0.3)
            for key in ["behind", "passed", "reads"] { OffMain.say(key, counts.get(key)) }
            OffMain.say("pasted", controller.composer.draft.contains(marker))
        }

        /// E8. The tap made (a port of the test's, on a thread of its own as `makeTap` starts it), then fields attached
        /// and detached on the main thread, one at a time and in quick succession: whether the tap ends up as the last of
        /// them wants it each time, and the thread of each enable and disable.
        static func enableThread() {
            TestPort.waitOnDisabled.withLock { $0 = false }
            let (first, second) = (TapCheck.first, TapCheck.second)
            KeyGuard.shared.attach(first, wantsKeys: { false }) { _ in nil }
            KeyGuard.shared.installTestPort()
            guard let port = keyTap.port else { exit(3) }
            keyTap.start(CFMachPortCreateRunLoopSource(nil, port, 0))
            OffMain.pump(0.2)
            TestPort.calls.withLock { $0.removeAll() }
            func settles(_ on: Bool) -> Bool {
                _ = OffMain.pump(2) { TestPort.enabled.withLock { $0 } == on }
                OffMain.pump(0.3)
                return TestPort.enabled.withLock { $0 } == on
            }
            func attach(_ owner: NSObject) { KeyGuard.shared.attach(owner, wantsKeys: { false }) { _ in nil } }
            var settled: [Bool] = []
            KeyGuard.shared.detach(first)
            settled.append(settles(false))
            attach(second)
            settled.append(settles(true))
            KeyGuard.shared.detach(second)
            settled.append(settles(false))
            attach(first)
            settled.append(settles(true))
            KeyGuard.shared.detach(first)  // in quick succession: the last one counts
            attach(second)
            KeyGuard.shared.detach(second)
            attach(first)
            settled.append(settles(true))
            KeyGuard.shared.detach(first)
            attach(second)
            KeyGuard.shared.detach(second)
            settled.append(settles(false))
            let calls = TestPort.calls.withLock { $0 }
            OffMain.say("calls", calls.count)
            OffMain.say("onMain", calls.filter { $0 == "main" }.count)
            OffMain.say("onTapThread", calls.filter { $0 == "com.allinoneime.key-tap" }.count)
            OffMain.say("threads", Set(calls).sorted().joined(separator: ","))
            OffMain.say("settled", settled.map { "\($0)" }.joined(separator: ","))
        }
    }
    """#
}
