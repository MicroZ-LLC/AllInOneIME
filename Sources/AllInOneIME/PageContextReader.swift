import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import ApplicationServices

/// `@agent` typed in Chrome: the page's layers (`PageContext`) read with the Accessibility API — the focused field and
/// the way to it, what's visible in the window, the element under the pointer, the selection. Never a password field's
/// text, never asked for Accessibility from here (`AXIsProcessTrusted`). Off the main thread; at most `budget` seconds.
enum PageContextReader {
    /// The browsers whose pages are read.
    static let browsers: Set = ["com.google.Chrome"]
    /// The longest a page is read for, and the most elements read of it (the window in front's too: `FrontContextReader`).
    static let budget: TimeInterval = 3
    static let elementLimit = 6000
    /// The longest a message box's thread is read again whole for (`readPage`), within `budget`.
    static let wholeBudget: TimeInterval = 2

    /// Whether a page may be read for `app` now: the setting, a browser, Accessibility already allowed.
    static func applies(app: String?, enabled: Bool) -> Bool {
        enabled && app.map(browsers.contains) == true && AXIsProcessTrusted()
    }

    // MARK: The page tree on and off

    /// Chrome builds its pages' accessibility trees only for an assistive app: with `AXEnhancedUserInterface` on (as
    /// VoiceOver sets it), within a few seconds; so does every Chromium browser and a web view host (Microsoft Teams).
    /// Turned on when `@agent` starts being written in Chrome, so the page tree is ready by ⏎, for the read of the window
    /// in front (`FrontContextReader`) and for a browser's selection after the key (`SelectedText.readInBrowser`), and
    /// back off once nobody wants it (`release`: the page read, the draft given up, the field left). Taken over only when
    /// it was surely off: on already, or not readable, it's left alone. All on one serial queue, in the order asked; who
    /// wants it is counted at once, under `lock`.
    static func wake(pid: pid_t) {
        guard !FocusedField.isOwn(pid) else { return }
        lock.lock()
        wanted[pid, default: 0] += 1
        lock.unlock()
        queue.async {
            guard wantedNow(pid), !owned.contains(pid), !leftAlone.contains(pid) else { return }
            boundCalls()
            let app = AXUIElementCreateApplication(pid)
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(app, enhanced, &value) == .success, let on = value as? Bool else {
                leftAlone.insert(pid)  // can't tell: not ours to change
                return
            }
            guard !on else {
                leftAlone.insert(pid)  // VoiceOver or another assistive app has it on
                return
            }
            owned.insert(pid)
            remember()
            AXUIElementSetAttributeValue(app, enhanced, kCFBooleanTrue)
            log.notice("page context: the page's accessibility tree asked for")
        }
    }

    static func releaseThenExit(pid: pid_t, status: Int32) -> Never {
        release(pid: pid)
        // swiftlint:disable:next blocking_call - the command-line process's main thread: no run loop to keep running, and the release runs in the background
        Thread.sleep(forTimeInterval: 0.3)
        exit(status)
    }

    /// One `wake` less; with nobody wanting it any more, `AXEnhancedUserInterface` is off again if `wake` turned it on.
    static func release(pid: pid_t) {
        lock.lock()
        wanted[pid] = max((wanted[pid] ?? 0) - 1, 0)
        lock.unlock()
        queue.async {
            guard !wantedNow(pid) else { return }
            leftAlone.remove(pid)
            guard owned.contains(pid) else { return }
            boundCalls()
            // Set's result says nothing (-25208 even when it works): read back, tried twice; still on, it stays recorded
            // for `releaseLeftOver`.
            if turnOff(pid) || turnOff(pid) {
                owned.remove(pid)
                remember()
            } else {
                log.error("page context: the page's accessibility tree didn't turn off; tried again at the next launch")
            }
        }
    }

    /// Turned on by an earlier run that ended before turning it off (a crash, a reinstall): off again, for the
    /// processes that are still of an app whose page tree is woken so (`ChromiumApps.Known.wakesWithEnhancedUserInterface`:
    /// Chrome for `@agent`, any Chromium browser or web view host for the window in front: `FrontContextReader`). At
    /// launch.
    static func releaseLeftOver() {
        let pids = (UserDefaults.standard.array(forKey: ownedKey) as? [Int]) ?? []
        guard !pids.isEmpty else { return }
        UserDefaults.standard.removeObject(forKey: ownedKey)
        queue.async {
            boundCalls()
            for pid in pids.map(pid_t.init) where NSRunningApplication(processIdentifier: pid).map({
                AllInOneIMEInputController.chromiumApps.wakesWithEnhancedUserInterface($0.bundleIdentifier)
            }) == true {
                _ = turnOff(pid)
                log.notice("page context: the page's accessibility tree turned off again (left on by an earlier run)")
            }
        }
    }

    private static let enhanced = "AXEnhancedUserInterface" as CFString
    private static let ownedKey = "pageContextChromeTreeOn"
    private static let queue = DispatchQueue(label: "AllInOneIME.pageTree")
    private static let lock = NSLock()
    /// How many want each process's page tree (under `lock`); which ones `wake` turned it on for, and which it leaves alone
    /// (on `queue` only).
    nonisolated(unsafe) private static var wanted: [pid_t: Int] = [:]
    nonisolated(unsafe) private static var owned: Set<pid_t> = []
    nonisolated(unsafe) private static var leftAlone: Set<pid_t> = []

    /// Off, and read back: whether it reads off now.
    private static func turnOff(_ pid: pid_t) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetAttributeValue(app, enhanced, kCFBooleanFalse)
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(app, enhanced, &value) == .success && (value as? Bool) == false
    }

    /// Every Accessibility call of this process waits 0.25 s at most (set on the system-wide element).
    static func boundCalls() { AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.25) }

    private static func wantedNow(_ pid: pid_t) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return (wanted[pid] ?? 0) > 0
    }

    /// The processes it's on for, kept for `releaseLeftOver`. On `queue`.
    private static func remember() {
        if owned.isEmpty { UserDefaults.standard.removeObject(forKey: ownedKey) } else { UserDefaults.standard.set(owned.map(Int.init), forKey: ownedKey) }
    }

    /// The process of `app` when it's the one in front (the app being typed in).
    static func runningPID(_ app: String) -> pid_t? {
        guard let front = NSWorkspace.shared.frontmostApplication, front.bundleIdentifier == app else { return nil }
        return front.processIdentifier
    }

    // MARK: Reading

    /// The page in front in `pid`'s focused window; nil when there is none (or it isn't built in time) or the focus is in
    /// a password field. Out of time while reading it: what was read by then. `pointer`: the mouse location, top-left
    /// origin (only the main thread may read it, hence passed in). Run it off the main thread.
    static func read(pid: pid_t, pointer: CGPoint) -> PageContext? {
        try? readPage(pid: pid, pointer: pointer, budget: budget, windowFocus: nil)
    }

    /// A missing page may leave the window readable. A privacy refusal must stop the whole read, even if the
    /// focus moves again. For a window read, keep checking the field that authorized it (`windowFocus`)
    /// and take the window's title where the web area tells none (Safari).
    static func readPage(pid: pid_t, pointer: CGPoint, budget: TimeInterval, windowFocus: AXUIElement?) throws -> PageContext? {
        guard !FocusedField.isOwn(pid) else { throw FrontContextRefusal.privateField }
        let deadline = Date().addingTimeInterval(budget)
        boundCalls()
        let app = AXUIElementCreateApplication(pid)
        var focused: AXUIElement?
        var web: AXUIElement?
        // A page tree not built yet has no children: asked again a few times.
        while true {
            focused = try checkedFocus(app, expected: windowFocus)
            web = focused.flatMap { outermostWebArea(above: $0, deadline: deadline) }
                ?? element(app, kAXFocusedWindowAttribute).flatMap { find("AXWebArea", in: $0, deadline: deadline) }
            if let web, !children(web).isEmpty { break }
            guard Date().addingTimeInterval(0.3) < deadline else { return nil }
            Thread.sleep(forTimeInterval: 0.3)
        }
        guard let web else { return nil }
        // Just built, the tree may not say where the focus is yet: asked once more (a password field is still none).
        if focused.flatMap({ outermostWebArea(above: $0, deadline: deadline) }) == nil {
            for _ in 0..<5 where Date().addingTimeInterval(0.1) < deadline {
                if let now = try checkedFocus(app, expected: windowFocus), outermostWebArea(above: now, deadline: deadline) != nil {
                    focused = now
                    break
                }
                Thread.sleep(forTimeInterval: 0.1)
            }
        }
        let window = element(app, kAXFocusedWindowAttribute)
        let viewport = window.flatMap(frame)
        // The focused element counts only inside this page (not the address bar), an iframe's too; else the one under
        // the pointer.
        var focusPath: [AXUIElement] = []
        if let focused, outermostWebArea(above: focused, deadline: deadline).map({ CFEqual($0, web) }) == true {
            var current: AXUIElement? = focused
            while let element = current, !CFEqual(element, web), focusPath.count < 200 {
                focusPath.append(element)
                current = parent(element)
            }
        }
        var hit: AXUIElement?
        if focusPath.isEmpty {
            AXUIElementCopyElementAtPosition(app, Float(pointer.x), Float(pointer.y), &hit)
        }
        var snapshot = Snapshot(focusPath: focusPath, focused: focusPath.first, pointer: hit, viewport: viewport, deadline: deadline)
        let page = snapshot.node(web)  // out of time: what was read by then
        _ = try checkedFocus(app, expected: windowFocus ?? focused)
        let milliseconds = String(format: "%.0f", (budget - deadline.timeIntervalSinceNow) * 1000)
        let selection = focusPath.first.flatMap { string($0, kAXSelectedTextAttribute) } ?? string(web, kAXSelectedTextAttribute)
        let windowTitle = windowFocus != nil ? window.flatMap { string($0, kAXTitleAttribute) } : nil
        let title = FrontWindowNodes.pageTitle(web: string(web, kAXTitleAttribute), window: windowTitle)
        // A message box's thread is read again whole (`whole`): a long mail's start, scrolled away above the reply box.
        var whole: (node: PageNode?, count: Int, ended: String) = (nil, 0, "none")
        let context = PageContext.make(page: page, url: string(web, "AXURL") ?? "", title: title, selection: selection,
                                       viewport: viewport) { hops in
            whole = self.whole(hops, web: web, focusPath: focusPath, deadline: deadline)
            return whole.node
        }
        _ = try checkedFocus(app, expected: windowFocus ?? focused)
        // Counts only, never text: whether a read came too soon after the tree was woken (few elements, the focus not
        // in it yet) or ran out of time, and whether a message box's thread was taken (and read whole).
        let ended = snapshot.cutShort ?? "all read", focus = focusPath.isEmpty ? "not in the page" : "in the page"
        log.notice("page context: \(snapshot.count) elements read in \(milliseconds, privacy: .public) ms (\(ended, privacy: .public)), focus \(focus, privacy: .public), thread \(context.thread?.count ?? 0) chars, read whole: \(whole.count) elements (\(whole.ended, privacy: .public))")
        return context
    }

    /// The node `hops` levels above the box (on `focusPath`, the way read to it; the page `web`), read again whole, what
    /// is scrolled out of view too: Chrome keeps it in the tree, the first read takes only what's on screen (the core asks
    /// only where that read left something out of view before the box in that node: `PageContext.takesWhole`). A budget
    /// of its own (`wholeBudget`), bounded by the first read's end. With the elements read and how it ended, for the log.
    private static func whole(_ hops: Int, web: AXUIElement, focusPath: [AXUIElement],
                              deadline: Date) -> (node: PageNode?, count: Int, ended: String) {
        guard hops <= focusPath.count else { return (nil, 0, "none") }
        let element = hops == focusPath.count ? web : focusPath[hops]
        var full = Snapshot(focusPath: focusPath, focused: focusPath.first, pointer: nil, viewport: nil,
                            deadline: min(deadline, Date().addingTimeInterval(wholeBudget)))
        let node = full.node(element)
        return (node, full.count, full.cutShort ?? "all read")
    }

    /// Check each new focus while the tree is being built, including one outside the web area.
    static func checkedFocus(_ app: AXUIElement, expected: AXUIElement?) throws -> AXUIElement? {
        guard !SecureInput.isOn else { throw FrontContextRefusal.privateField }
        guard let focused = element(app, kAXFocusedUIElementAttribute) else {
            if expected != nil { throw FrontContextRefusal.privateField }
            return nil
        }
        if let expected, !CFEqual(focused, expected) { throw FrontContextRefusal.privateField }
        switch FrontContextReader.passwordState(focused) {
        case false: return focused
        case true: throw FrontContextRefusal.passwordField
        case nil: throw FrontContextRefusal.privateField
        }
    }

    /// The page's elements as `PageNode`s: only those inside the viewport, plus the way to the focused field; with no
    /// viewport, all of them (a message box's thread read whole).
    private struct Snapshot {
        let focusPath: [AXUIElement]
        let focused: AXUIElement?
        let pointer: AXUIElement?
        let viewport: CGRect?
        let deadline: Date
        var count = 0
        /// Why it stopped before reading every visible element: the element limit, or out of time.
        var cutShort: String?
        static let limit = PageContextReader.elementLimit
        static let names = [kAXRoleAttribute, kAXSubroleAttribute, kAXTitleAttribute, kAXDescriptionAttribute,
                            kAXValueAttribute, "AXPlaceholderValue", "AXDOMIdentifier", "AXInvalid", "AXRequired",
                            kAXPositionAttribute, kAXSizeAttribute] as [CFString]

        mutating func node(_ element: AXUIElement) -> PageNode {
            count += 1
            var values: CFArray?
            AXUIElementCopyMultipleAttributeValues(element, Self.names as CFArray, [], &values)
            let all = (values as? [Any]) ?? []
            func text(_ index: Int) -> String? {
                guard index < all.count else { return nil }
                if let text = all[index] as? String {
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    return trimmed.isEmpty ? nil : trimmed
                }
                return nil
            }
            func flag(_ index: Int) -> Bool {
                guard index < all.count else { return false }
                if let bool = all[index] as? Bool { return bool }
                return (all[index] as? String) == "true"
            }
            var frame: CGRect?
            // A failed attribute comes back as an AXValue of the error type: only a point and a size make a frame.
            if all.count > 10, CFGetTypeID(all[9] as CFTypeRef) == AXValueGetTypeID(), CFGetTypeID(all[10] as CFTypeRef) == AXValueGetTypeID() {
                let position = unsafeDowncast(all[9] as CFTypeRef, to: AXValue.self), extent = unsafeDowncast(all[10] as CFTypeRef, to: AXValue.self)  // checked just above
                var origin = CGPoint.zero, size = CGSize.zero
                if AXValueGetType(position) == .cgPoint, AXValueGetType(extent) == .cgSize,
                   AXValueGetValue(position, .cgPoint, &origin), AXValueGetValue(extent, .cgSize, &size) {
                    frame = CGRect(origin: origin, size: size)
                }
            }
            var node = PageNode(role: text(0) ?? "", subrole: text(1), label: nil, value: nil, placeholder: text(5),
                                domID: text(6), invalid: flag(7), required: flag(8),
                                focused: focused.map { CFEqual($0, element) } ?? false,
                                pointer: pointer.map { CFEqual($0, element) } ?? false, frame: frame)
            if !node.isPassword { node.value = text(4) }
            if node.isField {
                node.label = text(2) ?? PageContextReader.element(element, "AXTitleUIElement").flatMap { string($0, kAXValueAttribute) }
                    ?? text(3) ?? node.placeholder
                return node  // a field's children are its own text
            }
            node.label = text(2) ?? text(3)
            if ["AXButton", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXMenuButton"].contains(node.role) { return node }
            for child in PageContextReader.children(element) {
                guard count < Self.limit, Date() < deadline else {
                    cutShort = count < Self.limit ? "out of time" : "element limit"
                    break
                }
                let onFocusPath = focusPath.contains { CFEqual($0, child) }
                // Off screen: Chrome pins those to the window's edge with a height of 1 or less. Only its place is kept (no
                // role, no text): where it lies before a message box, the core asks for the box's thread read whole.
                if !onFocusPath, let viewport, let frame = PageContextReader.frame(child), frame.height <= 1 || !frame.intersects(viewport) {
                    node.children.append(PageNode(role: "", frame: frame))
                    continue
                }
                node.children.append(self.node(child))
            }
            return node
        }
    }

    // MARK: Accessibility helpers

    static func element(_ element: AXUIElement, _ name: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success, let value,
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (unsafeDowncast(value, to: AXUIElement.self))  // checked just above
    }

    static func string(_ element: AXUIElement, _ name: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success, let value else { return nil }
        if let url = value as? URL { return url.absoluteString }
        guard let text = value as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func children(_ element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success else { return [] }
        return (value as? [AXUIElement]) ?? []
    }

    static func parent(_ element: AXUIElement) -> AXUIElement? { self.element(element, kAXParentAttribute) }

    static func frame(_ element: AXUIElement) -> CGRect? {
        var position: CFTypeRef?, size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &position) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &size) == .success,
              let position, let size, CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero, extent = CGSize.zero
        AXValueGetValue(unsafeDowncast(position, to: AXValue.self), .cgPoint, &origin)  // checked just above
        AXValueGetValue(unsafeDowncast(size, to: AXValue.self), .cgSize, &extent)
        return CGRect(origin: origin, size: extent)
    }

    /// The page `element` is in: the outermost web area above it (an iframe is a web area of its own, inside the page).
    static func outermostWebArea(above element: AXUIElement, deadline: Date) -> AXUIElement? {
        var current: AXUIElement? = element
        var found: AXUIElement?
        var hops = 0
        while let candidate = current, hops < 200, Date() < deadline {
            if string(candidate, kAXRoleAttribute) == "AXWebArea" { found = candidate }
            current = parent(candidate)
            hops += 1
        }
        return found
    }

    /// The first element with `role` below `element` (depth first, not too deep, not past `deadline`).
    static func find(_ role: String, in element: AXUIElement, depth: Int = 0, deadline: Date) -> AXUIElement? {
        if string(element, kAXRoleAttribute) == role { return element }
        guard depth < 25, Date() < deadline else { return nil }
        for child in children(element) {
            if let found = find(role, in: child, depth: depth + 1, deadline: deadline) { return found }
        }
        return nil
    }
}
