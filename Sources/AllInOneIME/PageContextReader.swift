import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import ApplicationServices

enum PageContextReader {
    static let browsers: Set = ["com.google.Chrome"]
    static let budget: TimeInterval = 3
    static let elementLimit = 6000
    static let wholeBudget: TimeInterval = 2

    static func applies(app: String?, enabled: Bool) -> Bool {
        enabled && app.map(browsers.contains) == true && AXIsProcessTrusted()
    }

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
                leftAlone.insert(pid)
                return
            }
            guard !on else {
                leftAlone.insert(pid)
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

    static func release(pid: pid_t) {
        lock.lock()
        wanted[pid] = max((wanted[pid] ?? 0) - 1, 0)
        lock.unlock()
        queue.async {
            guard !wantedNow(pid) else { return }
            leftAlone.remove(pid)
            guard owned.contains(pid) else { return }
            boundCalls()
            if turnOff(pid) || turnOff(pid) {
                owned.remove(pid)
                remember()
            } else {
                log.error("page context: the page's accessibility tree didn't turn off; tried again at the next launch")
            }
        }
    }

    private static func releaseLeftOver(_ pids: [pid_t], looks: Int) {
        let apps = AllInOneIMEInputController.chromiumApps
        let found = LeftOverPages(
            pids.filter { !owned.contains($0) }, app: { NSRunningApplication(processIdentifier: $0)?.bundleIdentifier },
            wakes: { apps.wakesWithEnhancedUserInterface($0) || ChatAppReaders.wakes($0) },
            unsettled: { apps.isUnsettled($0) }, inUse: wantedNow)
        boundCalls()
        for pid in found.off {
            _ = turnOff(pid)
            log.notice("page context: the page's accessibility tree turned off again (left on by an earlier run)")
        }
        leftOver = Set(found.later)
        remember()
        guard !found.later.isEmpty, looks > 1 else { return }
        queue.asyncAfter(deadline: .now() + ChromiumApps.Known.retry + 1) { releaseLeftOver(found.later, looks: looks - 1) }
    }

    static func releaseLeftOver() {
        let pids = (UserDefaults.standard.array(forKey: ownedKey) as? [Int]) ?? []
        guard !pids.isEmpty else { return }
        queue.async { releaseLeftOver(pids.map(pid_t.init), looks: leftOverLooks) }
    }

    private static let enhanced = "AXEnhancedUserInterface" as CFString
    private static let ownedKey = "pageContextChromeTreeOn"
    private static let leftOverLooks = 5
    private static let queue = DispatchQueue(label: "AllInOneIME.pageTree")
    private static let lock = NSLock()
    nonisolated(unsafe) private static var wanted: [pid_t: Int] = [:]
    nonisolated(unsafe) private static var owned: Set<pid_t> = []
    nonisolated(unsafe) private static var leftAlone: Set<pid_t> = []
    nonisolated(unsafe) private static var leftOver: Set<pid_t> = []

    private static func turnOff(_ pid: pid_t) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetAttributeValue(app, enhanced, kCFBooleanFalse)
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(app, enhanced, &value) == .success && (value as? Bool) == false
    }

    static func boundCalls() { AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.25) }

    private static func wantedNow(_ pid: pid_t) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return (wanted[pid] ?? 0) > 0
    }

    private static func remember() {
        let on = owned.union(leftOver)
        if on.isEmpty {
            UserDefaults.standard.removeObject(forKey: ownedKey)
        } else {
            UserDefaults.standard.set(on.map(Int.init), forKey: ownedKey)
        }
    }

    static func runningPID(_ app: String) -> pid_t? {
        guard let front = NSWorkspace.shared.frontmostApplication, front.bundleIdentifier == app else { return nil }
        return front.processIdentifier
    }

    static func read(pid: pid_t, pointer: CGPoint) -> PageContext? {
        try? readPage(pid: pid, pointer: pointer, budget: budget, windowFocus: nil)
    }

    static func readPage(pid: pid_t, pointer: CGPoint, budget: TimeInterval, windowFocus: AXUIElement?) throws -> PageContext? {
        guard !FocusedField.isOwn(pid) else { throw FrontContextRefusal.privateField }
        let deadline = Date().addingTimeInterval(budget)
        boundCalls()
        let app = AXUIElementCreateApplication(pid)
        var focused: AXUIElement?
        var web: AXUIElement?
        while true {
            focused = try checkedFocus(app, expected: windowFocus)
            web =
                focused.flatMap { outermostWebArea(above: $0, deadline: deadline) }
                ?? element(app, kAXFocusedWindowAttribute).flatMap { find("AXWebArea", in: $0, deadline: deadline) }
            if let web, !children(web).isEmpty { break }
            guard Date().addingTimeInterval(0.3) < deadline else { return nil }
            Thread.sleep(forTimeInterval: 0.3)
        }
        guard let web else { return nil }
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
        let page = snapshot.node(web)
        _ = try checkedFocus(app, expected: windowFocus ?? focused)
        let milliseconds = String(format: "%.0f", (budget - deadline.timeIntervalSinceNow) * 1000)
        let selection = focusPath.first.flatMap { string($0, kAXSelectedTextAttribute) } ?? string(web, kAXSelectedTextAttribute)
        let windowTitle = windowFocus != nil ? window.flatMap { string($0, kAXTitleAttribute) } : nil
        let title = FrontWindowNodes.pageTitle(web: string(web, kAXTitleAttribute), window: windowTitle)
        var whole: (node: PageNode?, count: Int, ended: String) = (nil, 0, "none")
        let context = PageContext.make(
            page: page, url: string(web, "AXURL") ?? "", title: title, selection: selection,
            viewport: viewport
        ) { hops in
            whole = self.whole(hops, web: web, focusPath: focusPath, deadline: deadline)
            return whole.node
        }
        _ = try checkedFocus(app, expected: windowFocus ?? focused)
        let ended = snapshot.cutShort ?? "all read", focus = focusPath.isEmpty ? "not in the page" : "in the page"
        log.notice(
            "page context: \(snapshot.count) elements read in \(milliseconds, privacy: .public) ms (\(ended, privacy: .public)), focus \(focus, privacy: .public), thread \(context.thread?.count ?? 0) chars, read whole: \(whole.count) elements (\(whole.ended, privacy: .public))"
        )
        return context
    }

    private static func whole(
        _ hops: Int, web: AXUIElement, focusPath: [AXUIElement],
        deadline: Date
    ) -> (node: PageNode?, count: Int, ended: String) {
        guard hops <= focusPath.count else { return (nil, 0, "none") }
        let element = hops == focusPath.count ? web : focusPath[hops]
        var full = Snapshot(
            focusPath: focusPath, focused: focusPath.first, pointer: nil, viewport: nil,
            deadline: min(deadline, Date().addingTimeInterval(wholeBudget)))
        let node = full.node(element)
        return (node, full.count, full.cutShort ?? "all read")
    }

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

    private struct Snapshot {
        let focusPath: [AXUIElement]
        let focused: AXUIElement?
        let pointer: AXUIElement?
        let viewport: CGRect?
        let deadline: Date
        var count = 0
        var cutShort: String?
        static let limit = PageContextReader.elementLimit
        static let names =
            [
                kAXRoleAttribute, kAXSubroleAttribute, kAXTitleAttribute, kAXDescriptionAttribute,
                kAXValueAttribute, "AXPlaceholderValue", "AXDOMIdentifier", "AXInvalid", "AXRequired",
                kAXPositionAttribute, kAXSizeAttribute,
            ] as [CFString]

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
            if all.count > 10, CFGetTypeID(all[9] as CFTypeRef) == AXValueGetTypeID(),
                CFGetTypeID(all[10] as CFTypeRef) == AXValueGetTypeID()
            {
                let position = unsafeDowncast(all[9] as CFTypeRef, to: AXValue.self),
                    extent = unsafeDowncast(all[10] as CFTypeRef, to: AXValue.self)
                var origin = CGPoint.zero, size = CGSize.zero
                if AXValueGetType(position) == .cgPoint, AXValueGetType(extent) == .cgSize,
                    AXValueGetValue(position, .cgPoint, &origin), AXValueGetValue(extent, .cgSize, &size)
                {
                    frame = CGRect(origin: origin, size: size)
                }
            }
            var node = PageNode(
                role: text(0) ?? "", subrole: text(1), label: nil, value: nil, placeholder: text(5),
                domID: text(6), invalid: flag(7), required: flag(8),
                focused: focused.map { CFEqual($0, element) } ?? false,
                pointer: pointer.map { CFEqual($0, element) } ?? false, frame: frame)
            if !node.isPassword { node.value = text(4) }
            if node.isField {
                node.label =
                    text(2) ?? PageContextReader.element(element, "AXTitleUIElement").flatMap { string($0, kAXValueAttribute) }
                    ?? text(3) ?? node.placeholder
                return node
            }
            node.label = text(2) ?? text(3)
            if ["AXButton", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXMenuButton"].contains(node.role) { return node }
            for child in PageContextReader.children(element) {
                guard count < Self.limit, Date() < deadline else {
                    cutShort = count < Self.limit ? "out of time" : "element limit"
                    break
                }
                let onFocusPath = focusPath.contains { CFEqual($0, child) }
                if !onFocusPath, let viewport, let frame = PageContextReader.frame(child), frame.height <= 1 || !frame.intersects(viewport)
                {
                    node.children.append(PageNode(role: "", frame: frame))
                    continue
                }
                node.children.append(self.node(child))
            }
            return node
        }
    }

    static func element(_ element: AXUIElement, _ name: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success, let value,
            CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return (unsafeDowncast(value, to: AXUIElement.self))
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
            let position, let size, CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID()
        else { return nil }
        var origin = CGPoint.zero, extent = CGSize.zero
        AXValueGetValue(unsafeDowncast(position, to: AXValue.self), .cgPoint, &origin)
        AXValueGetValue(unsafeDowncast(size, to: AXValue.self), .cgSize, &extent)
        return CGRect(origin: origin, size: extent)
    }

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

    static func find(_ role: String, in element: AXUIElement, depth: Int = 0, deadline: Date) -> AXUIElement? {
        if string(element, kAXRoleAttribute) == role { return element }
        guard depth < 25, Date() < deadline else { return nil }
        for child in children(element) {
            if let found = find(role, in: child, depth: depth + 1, deadline: deadline) { return found }
        }
        return nil
    }
}
