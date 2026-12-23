enum FastKeysHeldKeyHarness {
    static let swift = #"""

    extension KeyOrder {
        typealias HeldPress = (code: CGKeyCode, flags: CGEventFlags, at: TimeInterval)
        nonisolated static let askedFor = OSAllocatedUnfairLock(initialState: [Int64]())

        static func leavesToTheApp(_ codes: Set<Int64>) {
            log.clear()
            askedFor.withLock { $0 = [] }
            panelUp = false
            KeyGuard.shared.attach(OffMain.controller, wantsKeys: { panelUp }) { event in
                let code = event.getIntegerValueField(.keyboardEventKeycode)
                askedFor.withLock { $0.append(code) }
                return !codes.contains(code)
            }
            panelShows()
        }

        nonisolated static func keptAtTap(_ press: HeldPress, since start: TimeInterval) -> Bool {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: press.code, keyDown: true) else { exit(3) }
            event.flags = press.flags
            event.timestamp = CGEventTimestamp((start + press.at) * 1_000_000_000)
            return keyTap.callback(.keyDown, event) == nil
        }

        nonisolated static func holdTimes(_ presses: [HeldPress], handedOverAfter delay: TimeInterval?) -> [TimeInterval] {
            let start = now
            var times: [TimeInterval] = [], next = 0
            while next < presses.count {
                Thread.sleep(forTimeInterval: max(0, start + presses[next].at - now))
                let first = next
                var goOn: [HeldPress] = []
                repeat {
                    if keptAtTap(presses[next], since: start) { log.add("kept") } else { goOn.append(presses[next]) }
                    next += 1
                } while next < presses.count && start + presses[next].at <= now
                let gone = now
                times += presses[first..<next].map { gone - start - $0.at }
                guard let delay else { continue }
                for press in goOn {
                    theApp.async {
                        Thread.sleep(forTimeInterval: max(0, gone + delay - now))
                        DispatchQueue.main.sync { MainActor.assumeIsolated { comes(press) } }
                    }
                }
            }
            return times
        }

        static func comes(_ press: HeldPress) {
            let modifiers = NSEvent.ModifierFlags(rawValue: UInt(press.flags.rawValue))
            _ = OffMain.controller.handle(FollowUpDETap.keyDown(UInt16(press.code), modifiers), client: field)
        }

        static func longestHold(_ presses: [HeldPress], handedOverAfter delay: TimeInterval?, enough: TimeInterval) -> TimeInterval {
            let longest = OSAllocatedUnfairLock(initialState: TimeInterval.infinity)
            var tries = 0
            repeat {
                tries += 1
                leavesToTheApp([51, 123])
                let ended = DispatchSemaphore(value: 0)
                let tap = Thread {
                    let time = holdTimes(presses, handedOverAfter: delay).max() ?? 0
                    longest.withLock { $0 = min($0, time) }
                    ended.signal()
                }
                tap.qualityOfService = .userInteractive
                tap.start()
                guard OffMain.pump(15, until: { ended.wait(timeout: .now()) == .success }) else { exit(3) }
                OffMain.pump(0.2)
            } while tries < 4 && (enough...0.5).contains(longest.withLock { $0 })
            return longest.withLock { $0 }
        }

        static func heldKeys() {
            let keys: [(String, CGKeyCode, CGEventFlags)] = [
                ("left", 123, [.maskNumericPad, .maskSecondaryFn]), ("backspace", 51, []), ("optionBackspace", 51, .maskAlternate)]
            let count = 67
            OffMain.say("presses", count)
            for (name, code, flags) in keys {
                let presses = (0..<count).map { HeldPress(code: code, flags: flags, at: Double($0) * 0.03) }
                for (app, delay) in [("quick", 0.04), ("never", nil)] as [(String, TimeInterval?)] {
                    OffMain.say("\(name).\(app).longest", longestHold(presses, handedOverAfter: delay, enough: 0.03))
                    OffMain.say("\(name).\(app).kept", log.count("kept"))
                    OffMain.say("\(name).\(app).asked", askedFor.withLock { $0.count })
                }
            }
        }

        static func backspacesAndPaste() {
            let presses = Array(repeating: HeldPress(code: 51, flags: [], at: 0), count: 5) + [HeldPress(code: 9, flags: .maskCommand, at: 0)]
            OffMain.say("shortest", longestHold(presses, handedOverAfter: 0.02, enough: 0.17))
            OffMain.say("asked", askedFor.withLock { $0.map(String.init).joined(separator: ",") })
        }

        static func behindAShortcut() {
            leavesToTheApp([31])
            Thread {
                let start = now
                guard !keptAtTap((31, [], 0), since: start) else { exit(3) }
                _ = keptAtTap((9, .maskControl, 0.01), since: start)
                log.add(keptAtTap((46, [], 0.02), since: start) ? "kept" : "passed")
            }.start()
            _ = answeredAt()
            OffMain.say("letter", log.count("passed") == 1 ? "goes on" : "is kept")
            OffMain.say("asked", askedFor.withLock { $0.map(String.init).joined(separator: ",") })
        }
    }
    """#
}
