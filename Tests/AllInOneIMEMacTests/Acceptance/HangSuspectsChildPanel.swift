extension HangSuspectsChildSources {
    /// R1: the menu bar panel's height, reported by its view through `FloatingPanel.measured(height:)`. The real
    /// `FloatingPanel` on the self-test's stand-ins (16 reminders, the tasks), in an invisible, click-through window that
    /// counts as seen (`checksOcclusion` off); the reminders and the tasks held (`HangGate`) while its opening is
    /// watched, so that nothing but the measuring changes its height then. Every frame set on its window while it's on
    /// screen is recorded (NSWindow's `setFrame` swizzled): its height, and whether SwiftUI's update was on the stack.
    static let panel = #"""
        import AllInOneIMECore
        import AllInOneIMEMac
        import AppKit
        import ObjectiveC

        final class HangGate: @unchecked Sendable {
            var closed = true
        }

        /// A frame set on the watched window while it was on screen.
        struct HangFrameSet {
            var height: CGFloat
            /// SwiftUI's update (SwiftUI's, SwiftUICore's or AttributeGraph's frames) on the stack that set it.
            var inSwiftUI: Bool
            var stack: String
        }

        @MainActor
        enum HangFrames {
            static weak var watched: NSWindow?
            static var set: [HangFrameSet] = []
            /// The window's height each time it was ordered in or out, as it happened.
            static var orderings: [(visible: Bool, height: CGFloat)] = []
            static var observations: [NSKeyValueObservation] = []

            static func note(_ window: NSWindow, _ frame: NSRect) {
                guard window === watched, window.isVisible else { return }
                let stack = Thread.callStackSymbols
                let images = stack.dropFirst().map { line -> String in
                    let fields = line.split(separator: " ", omittingEmptySubsequences: true)
                    return fields.count > 1 ? String(fields[1]) : ""
                }
                let inSwiftUI = images.contains { ["SwiftUI", "SwiftUICore", "AttributeGraph"].contains($0) }
                set.append(HangFrameSet(height: frame.height, inSwiftUI: inSwiftUI, stack: stack.prefix(40).joined(separator: " | ")))
            }

            static func swizzle() -> Bool {
                let pairs: [(Selector, Selector)] = [
                    (#selector(NSWindow.setFrame(_:display:)), #selector(NSWindow.hangSuspects_setFrame(_:display:))),
                    (#selector(NSWindow.setFrame(_:display:animate:)), #selector(NSWindow.hangSuspects_setFrame(_:display:animate:))),
                ]
                for (original, replacement) in pairs {
                    guard let a = class_getInstanceMethod(NSWindow.self, original),
                          let b = class_getInstanceMethod(NSWindow.self, replacement) else { return false }
                    method_exchangeImplementations(a, b)
                }
                return true
            }
        }

        extension NSWindow {
            @objc dynamic func hangSuspects_setFrame(_ frame: NSRect, display: Bool) {
                if Thread.isMainThread { MainActor.assumeIsolated { HangFrames.note(self, frame) } }
                hangSuspects_setFrame(frame, display: display)
            }

            @objc dynamic func hangSuspects_setFrame(_ frame: NSRect, display: Bool, animate: Bool) {
                if Thread.isMainThread { MainActor.assumeIsolated { HangFrames.note(self, frame) } }
                hangSuspects_setFrame(frame, display: display, animate: animate)
            }
        }

        @MainActor
        enum HangSuspectsPanelWay {
            static func run() {
                hangResult("r1.setup.swizzled", HangFrames.swizzle())
                FloatingPanelView.glass = false  // nothing behind an invisible window to blur
                let gate = HangGate()
                let stand = PanelStandIns()
                stand.sample(chinese: false)
                stand.reminders += (1...14).map {
                    RemindersBridge.Reminder(id: "extra\($0)", title: "Errand \($0)", due: nil, hasTime: false, overdue: false)
                }
                var sources = stand.sources
                sources.reminderAccess = {
                    while gate.closed { try? await Task.sleep(nanoseconds: 10_000_000) }
                    return .allowed
                }
                let agents = sources.listAgents
                sources.listAgents = {
                    while gate.closed { try? await Task.sleep(nanoseconds: 10_000_000) }
                    return try await agents()
                }
                let panel = FloatingPanel(sources: sources)
                panel.prepareWindow = { window in
                    window.alphaValue = 0
                    window.ignoresMouseEvents = true
                    HangFrames.watched = window
                    HangFrames.observations.append(window.observe(\.isVisible, options: [.new]) { window, _ in
                        MainActor.assumeIsolated { HangFrames.orderings.append((visible: window.isVisible, height: window.frame.height)) }
                    })
                }
                panel.checksOcclusion = false
                let screen = NSScreen.screens.first?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 875)
                let anchor = CGRect(x: screen.maxX - 260, y: screen.maxY, width: 22, height: 24)

                opening(panel, below: anchor, key: "r1.4.firstOpen")
                viewReports(panel, gate)
                settle(panel)
                notFinite(panel)
                smallDifferences(panel)
                severalReports(panel)
                // Opened again, the reminders and tasks held again: the height its view measures now, at once (the last
                // one reported while it was shown was made up).
                panel.closeDropDown()
                gate.closed = true
                hangSpin(0.2)
                opening(panel, below: anchor, key: "r1.4.reopened")
                gate.closed = false
                hangSpin(0.3)
                panel.closeDropDown()
            }

            static func loaded(_ panel: FloatingPanel) -> Bool {
                guard case let .list(items) = panel.reminders, items.count == 16, case .list = panel.tasks else { return false }
                return true
            }

            /// Until its height has stayed the same for 0.6 s (at most 5 s).
            static func settle(_ panel: FloatingPanel) {
                var last = panel.listHeight
                var since = Date()
                let deadline = Date().addingTimeInterval(5)
                while Date() < deadline {
                    hangSpin(0.05)
                    if panel.listHeight != last {
                        (last, since) = (panel.listHeight, Date())
                    } else if Date().timeIntervalSince(since) > 0.6 {
                        return
                    }
                }
            }

            /// R1.4: dropped down, then looked at on every turn of the run loop for a second; nothing it reads arrives
            /// meanwhile (the gate is closed), so its height is the one it was measured at.
            static func opening(_ panel: FloatingPanel, below anchor: CGRect, key: String) {
                HangFrames.orderings = []
                HangFrames.set = []
                panel.show(below: anchor)
                guard let window = panel.window else { return hangResult("\(key).atOnce", false, "no window") }
                let atOnce = (visible: window.isVisible, height: window.frame.height, list: panel.listHeight)
                var looks: [CGFloat] = []
                let deadline = Date().addingTimeInterval(1)
                while Date() < deadline {
                    RunLoop.main.run(until: Date().addingTimeInterval(0.002))
                    if window.isVisible { looks.append(window.frame.height) }
                }
                let settled = window.frame.height
                let orderedIn = HangFrames.orderings.first { $0.visible }?.height ?? atOnce.height
                var heights: [Int] = []
                for height in looks.map({ Int($0.rounded()) }) where heights.last != height { heights.append(height) }
                let detail = "shown \(atOnce.height) pt tall (listHeight \(atOnce.list), visible \(atOnce.visible)), ordered in at "
                    + "\(orderedIn), \(settled) pt a second later; heights on screen in turn \(heights); frames set on screen "
                    + "\(HangFrames.set.map(\.height))"
                hangResult("\(key).atOnce", atOnce.visible && atOnce.list > 0 && settled >= 1 && abs(atOnce.height - settled) <= 1
                           && abs(orderedIn - settled) <= 1, detail)
                let onScreen = looks + HangFrames.set.map(\.height) + [orderedIn]
                hangResult("\(key).noWrongHeight", !looks.isEmpty && onScreen.allSatisfy { abs($0 - settled) <= 1 }, detail)
            }

            /// R1: what it lists arrives while it's on screen and its view measures a new height: the window follows,
            /// never from inside SwiftUI's update.
            static func viewReports(_ panel: FloatingPanel, _ gate: HangGate) {
                guard let window = panel.window else { return hangResult("r1.view.follows", false, "no window") }
                HangFrames.set = []
                let before = window.frame.height
                gate.closed = false
                let arrived = hangSpin(5) { loaded(panel) }
                settle(panel)
                let set = HangFrames.set
                let inside = set.filter(\.inSwiftUI)
                hangResult("r1.view.follows", arrived && set.contains { abs($0.height - before) > 0.5 }
                           && abs(window.frame.height - panel.height) <= 0.5,
                           "listed: \(arrived); \(before) pt before, \(window.frame.height) pt after (listHeight \(panel.listHeight), "
                           + "cap \(panel.heightCap)); frames set \(set.map(\.height))")
                hangResult("r1.view.notInsideSwiftUIUpdate", !set.isEmpty && inside.isEmpty,
                           "\(inside.count) of \(set.count) frames set from inside SwiftUI's update; the first: \(inside.first?.stack ?? "")")
            }

            /// R1.1: NaN, +infinity, -infinity.
            static func notFinite(_ panel: FloatingPanel) {
                guard let window = panel.window, window.isVisible else { return hangResult("r1.1.notFinite", false, "not shown") }
                let (base, frame) = (panel.listHeight, window.frame)
                HangFrames.set = []
                var wrong: [String] = []
                for value in [CGFloat.nan, CGFloat.infinity, -CGFloat.infinity] {
                    panel.measured(height: value)
                    if !(panel.listHeight == base && window.frame == frame) {
                        wrong.append("\(value): listHeight \(panel.listHeight), frame \(window.frame) inside the call")
                    }
                }
                hangSpin(0.6)
                if !(panel.listHeight == base && window.frame == frame) {
                    wrong.append("later: listHeight \(panel.listHeight), frame \(window.frame)")
                }
                if !HangFrames.set.isEmpty { wrong.append("frames set: \(HangFrames.set.map(\.height))") }
                hangResult("r1.1.notFinite", wrong.isEmpty, "listHeight \(base), frame \(frame): " + wrong.joined(separator: "; "))
            }

            /// R1.2: 0.5 pt or less from `listHeight`, either way.
            static func smallDifferences(_ panel: FloatingPanel) {
                guard let window = panel.window, window.isVisible else { return hangResult("r1.2.small", false, "not shown") }
                let (base, frame) = (panel.listHeight, window.frame)
                HangFrames.set = []
                var values = [base + 0.25, base - 0.45, base + 0.1]
                // Exactly 0.5 away, where that is exact in floating point.
                if (base + 0.5) - base == 0.5 { values.append(base + 0.5) }
                if base - (base - 0.5) == 0.5 { values.append(base - 0.5) }
                var wrong: [String] = []
                for value in values {
                    panel.measured(height: value)
                    if !(panel.listHeight == base && window.frame == frame) {
                        wrong.append("\(value): listHeight \(panel.listHeight), frame \(window.frame) inside the call")
                    }
                }
                hangSpin(0.6)
                if !(panel.listHeight == base && window.frame == frame) {
                    wrong.append("later: listHeight \(panel.listHeight), frame \(window.frame)")
                }
                if !HangFrames.set.isEmpty { wrong.append("frames set: \(HangFrames.set.map(\.height))") }
                hangResult("r1.2.small", wrong.isEmpty, "listHeight \(base), reported \(values): " + wrong.joined(separator: "; "))
            }

            /// R1.3: two heights reported one after the other while it's on screen: nothing changes inside either call;
            /// on a later turn of the main queue the window and `listHeight` take the last one, never the first.
            static func severalReports(_ panel: FloatingPanel) {
                guard let window = panel.window, window.isVisible else {
                    return ["r1.3.notInsideTheCall", "r1.3.later", "r1.3.lastWins"].forEach { hangResult($0, false, "not shown") }
                }
                let (base, frame) = (panel.listHeight, window.frame)
                let shown = frame.height
                guard shown > 160 else {
                    return ["r1.3.notInsideTheCall", "r1.3.later", "r1.3.lastWins"].forEach { hangResult($0, false, "only \(shown) pt tall") }
                }
                let (first, last) = ((shown - 40).rounded(), (shown - 90).rounded())
                HangFrames.set = []
                panel.measured(height: first)
                let afterFirst = (panel.listHeight, window.frame)
                panel.measured(height: last)
                let afterLast = (panel.listHeight, window.frame)
                let setInside = HangFrames.set.map(\.height)
                hangResult("r1.3.notInsideTheCall", afterFirst == (base, frame) && afterLast == (base, frame) && setInside.isEmpty,
                           "listHeight \(base), frame \(frame); after \(first): \(afterFirst); after \(last): \(afterLast); "
                           + "frames set inside the calls \(setInside)")
                let applied = hangSpin(2) { panel.listHeight == last }
                let expected = min(last, panel.heightCap)
                hangResult("r1.3.later", applied && abs(window.frame.height - expected) <= 0.5,
                           "listHeight \(panel.listHeight) (reported \(first), then \(last)); the window \(window.frame.height) pt, "
                           + "expected \(expected)")
                hangSpin(0.3)
                let heights = HangFrames.set.map(\.height)
                hangResult("r1.3.lastWins", applied && !heights.contains { abs($0 - first) < 0.5 } && panel.listHeight != first,
                           "reported \(first), then \(last): frames set \(heights), listHeight \(panel.listHeight)")
            }
        }
        """#
}
