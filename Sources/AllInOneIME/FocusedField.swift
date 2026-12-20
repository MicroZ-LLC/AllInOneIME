import AllInOneIMEMac
import AppKit
import os

/// The focused element as Accessibility tells it, where this app may use Accessibility already (never asked for here): a
/// quarter of a second at most per call. Nil where it can't be told: not allowed, nothing focused, no answer in time.
enum FocusedField {
    /// Whether `pid` is this input method's own process (its AI window, Settings in it, its panels): never asked through
    /// Accessibility. Asked of this process, Accessibility runs in it, on the asking thread, inside SwiftUI's view graph,
    /// and the main thread waits on SwiftUI's lock meanwhile (the AI window froze, 2026-12-13). Any thread.
    static func isOwn(_ pid: pid_t) -> Bool { pid == getpid() }

    /// Whether `app` (a bundle id: the app being typed in) is this input method's own (`FrontContextReader.isOwn`): a
    /// panel's field, the dashboard's search, may be focused without making this app the active one, and the system-wide
    /// focused element asked then is this process's own. Refused before any call is made. Any thread.
    static func isOwn(app: String?) -> Bool { app.map(FrontContextReader.isOwn) ?? false }

    /// Whether this input method's own app is the one in front (its AI window), or one of its windows is the key one
    /// without that (a nonactivating panel's field: the dashboard's search): the system-wide focused element is its own
    /// then (`isOwn`). Any thread (`NSRunningApplication` is thread-safe; `ownWindowKey` is kept by the main thread).
    static var ownAppInFront: Bool { NSRunningApplication.current.isActive || ownWindowKey.withLock { $0 } }

    /// Whether one of this app's windows is the key window, as the main thread last saw it (`trackOwnKeyWindow`).
    private static let ownWindowKey = OSAllocatedUnfairLock(initialState: false)

    /// Keeps `ownWindowKey` as windows become and stop being key: set at once when one becomes key, told again on the
    /// main queue's next turn when one resigns (another may be becoming key just then). Once, at launch.
    @MainActor
    static func trackOwnKeyWindow() {
        let center = NotificationCenter.default
        keyObservers = [center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { _ in
            ownWindowKey.withLock { $0 = true }
        }, center.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { _ in
            DispatchQueue.main.async {
                let key = MainActor.assumeIsolated { NSApp.keyWindow != nil }
                ownWindowKey.withLock { $0 = key }
            }
        }]
    }

    /// The observers `trackOwnKeyWindow` keeps for the app's life.
    @MainActor private static var keyObservers: [NSObjectProtocol] = []

    static func element() -> AXUIElement? {
        guard AXIsProcessTrusted(), !ownAppInFront else { return nil }
        // Through the application's own element, its pid refused if it is ours at the read itself: `ownAppInFront` above
        // is the main thread's last word, outrun by a panel of ours becoming key during the read (#362).
        return FocusedElementRead.read(ownPID: getpid(), focusedApplication: focusedApplication) {
            focusedElement(of: AXUIElementCreateApplication($0))
        }
    }

    /// The pid of the application in front just now, as the system-wide element tells it: its focused application, never
    /// its focused element (asked of this process when the focus is one of its own windows' fields). Nil: none told, or
    /// no answer in time.
    private static func focusedApplication() -> pid_t? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.25)
        var application: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedApplicationAttribute as CFString, &application) == .success,
              let application, CFGetTypeID(application) == AXUIElementGetTypeID() else { return nil }
        var pid: pid_t = 0
        return AXUIElementGetPid(unsafeDowncast(application, to: AXUIElement.self), &pid) == .success ? pid : nil  // type checked above
    }

    /// The focused element the application `root` tells (never the system-wide element), a quarter of a second at most.
    /// Nil where the element told is this process's own (`isOwn`: a panel's field focused without making this app the
    /// active one, the dashboard's search field): nothing further is asked of it.
    private static func focusedElement(of root: AXUIElement) -> AXUIElement? {
        AXUIElementSetMessagingTimeout(root, 0.25)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(root, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = unsafeDowncast(focused, to: AXUIElement.self)  // checked just above
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success, !isOwn(pid) else { return nil }  // no message to the app
        AXUIElementSetMessagingTimeout(element, 0.25)
        return element
    }

    /// The focused element of `app` (a bundle id: the app being typed in), asked of that app itself as `caret` asks
    /// it, never of whichever app is in front just now: as the focus goes from one app to another, the system-wide
    /// focused element may still be the app's before, and what it says isn't this field's. Nil where it can't be told:
    /// `element`'s reasons, no app told, or none running by that id.
    static func element(in app: String?) -> AXUIElement? {
        guard AXIsProcessTrusted(), let pid = process(of: app), !isOwn(pid) else { return nil }
        return FocusedElementRead.read(ownPID: getpid(), focusedApplication: { pid }) {
            focusedElement(of: AXUIElementCreateApplication($0))
        }
    }

    /// `element(in:)` where `app` is an Electron app with a tree to wake (`chromium`: the input controller's
    /// `wakesTree`), whose tree Electron builds only for an assistive app (Obsidian's focused element is nil
    /// until then, its own and the system-wide one): the tree woken first (`wake`) and, while the app tells no element,
    /// asked again every 40 ms only until it has had `wakeTime` since it was woken. A tree woken before that tells none
    /// (no field focused) is asked once: no read waits on it again (an "@" parks the keys after it until it is read).
    /// Anywhere else `element(in:)`. Never woken while secure input is on. Never on the main thread: it may wait.
    static func element(in app: String?, chromium: Bool) -> AXUIElement? {
        guard chromium, AXIsProcessTrusted(), !SecureInput.isOn, let running = running(app), !isOwn(running.processIdentifier)
        else { return element(in: app) }
        let deadline = wake(running) + wakeTime
        let application = AXUIElementCreateApplication(running.processIdentifier)
        while true {
            if let element = focusedElement(of: application) { return element }
            guard ProcessInfo.processInfo.systemUptime + 0.04 < deadline else { return nil }
            // The callers' own thread, never the main one (the password-field check, the selection read after a key,
            // `DraftKeeper`'s reads).
            // swiftlint:disable:next blocking_call - the callers' own thread, never the main one
            Thread.sleep(forTimeInterval: 0.04)
        }
    }

    /// How long a tree just woken (`wake`) is waited for: Obsidian's tells its focused element within a moment.
    static let wakeTime: TimeInterval = 0.5
    /// Each process whose tree was woken (`wake`): when it was launched (a pid used again by another process is another
    /// app's, woken again) and when its tree was woken, by the system's uptime (while being woken: when that started).
    private static let woken = OSAllocatedUnfairLock(initialState: [pid_t: (launched: Date?, at: TimeInterval)]())

    /// Wakes the accessibility tree of `app`, an Electron app (never a Chromium browser's, a CEF app's or WeChat's:
    /// `wakesTree`): `AXManualAccessibility` set on its application element, Electron's switch for an assistive app
    /// (what VoiceOver's `AXEnhancedUserInterface` does, without resizing its windows). Once per process, left on for
    /// its life; a read while it is being woken waits for it with no second set. Kept as woken once the set returned, unless no answer came in time (the app busy): the
    /// next read wakes it again. When it was woken (the system's uptime). Any thread but the main one (the app may take
    /// a while to answer).
    private static func wake(_ app: NSRunningApplication) -> TimeInterval {
        let (pid, launched, start) = (app.processIdentifier, app.launchDate, ProcessInfo.processInfo.systemUptime)
        let before = woken.withLock { woken -> TimeInterval? in
            if let wake = woken[pid], wake.launched == launched { return wake.at }
            woken[pid] = (launched, start)  // being woken: a read meanwhile sets nothing
            return nil
        }
        if let before { return before }
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, 0.25)
        let result = AXUIElementSetAttributeValue(application, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        log.notice("an Electron app's accessibility tree asked for (AXManualAccessibility: \(result.rawValue, privacy: .public))")
        let done = ProcessInfo.processInfo.systemUptime
        woken.withLock { woken in woken[pid] = result == .cannotComplete ? nil : (launched, done) }
        return done
    }

    /// The process of `app` (a bundle id) that is typed in: the active one of those running by that id, else the only
    /// one (a panel that doesn't make its app the active one: a launcher's). Nil: none told, none running, or several
    /// with none of them active (which one is typed in can't be told). Any thread.
    static func process(of app: String?) -> pid_t? { running(app)?.processIdentifier }

    /// The running app `process(of:)` tells. Any thread (`NSRunningApplication` is thread-safe).
    private static func running(_ app: String?) -> NSRunningApplication? {
        guard let app, !app.isEmpty else { return nil }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: app)
        if let active = running.first(where: \.isActive) { return active }
        return running.count == 1 ? running.first : nil
    }

    /// The system-wide focused element (`element()`), only where it is of the process typing in `app` (a bundle id:
    /// `process(of:)`) tells: as the focus goes from one app to another it may still be the app's before, whose field
    /// isn't this one. Where no process is found for `app` (none told, none running by that id), as it is: there is
    /// nothing to check it against. Any thread.
    static func systemWideElement(of app: String?) -> AXUIElement? {
        guard !isOwn(app: app), let element = element() else { return nil }
        guard let pid = process(of: app) else { return element }
        guard !isOwn(pid) else { return nil }
        var told: pid_t = 0
        return AXUIElementGetPid(element, &told) == .success && told == pid ? element : nil  // no message to the app
    }

    /// How many characters are before the caret in the focused field of `app`: the start of its selected range, as the
    /// application itself tells it (`element(in:)`: never our own process, a quarter of a second at most). Never the length
    /// of the field's value: an empty box of a web view host holds a placeholder there. Nil where it can't be told, and for a
    /// password field (`AXSecureTextField`, or a subrole that can't be read): its number is never read, so none is logged.
    /// Any thread.
    static func accessibilityCaretOffset(in app: String?) -> Int? {
        guard let element = element(in: app) else { return nil }
        var subrole: CFTypeRef?
        switch AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole) {
        case .success where subrole as? String != kAXSecureTextFieldSubrole as String: break
        case .noValue, .attributeUnsupported: break  // no subrole: no password field
        default: return nil
        }
        var selected: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &selected) == .success,
              let selected, CFGetTypeID(selected) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(unsafeDowncast(selected, to: AXValue.self), .cfRange, &range),  // type checked above
              range.location >= 0 else { return nil }
        return range.location
    }

    /// Whether the focused element of `app` (a bundle id: the app being typed in, `element(in:)`) is a password field
    /// (`AXSecureTextField`): one whose app doesn't turn secure event input on for it, or not yet (a web page's, a field
    /// of the app's own drawing). Nil where it can't be told (`element(in:)`'s, and a read of its subrole that fails: no
    /// answer in time, the element gone), never false then; one that has no subrole is none.
    /// Any thread (`readPasswordField` asks off the main one).
    static func isSecure(in app: String?) -> Bool? {
        guard let element = element(in: app) else { return nil }
        var subrole: CFTypeRef?
        switch AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole) {
        case .success: return subrole as? String == kAXSecureTextFieldSubrole as String
        case .noValue, .attributeUnsupported: return false
        default: return nil
        }
    }

    /// Which element it is, for telling a field again once it lost the focus (`DraftKeeper`): only a text field or area
    /// (a page whose app doesn't tell its fields has the whole page focused: no field is told from another there), and
    /// whether it is a password field. In an Electron app with a tree to wake (`app`, `chromium`),
    /// the app's own focused element, its tree woken (`element(in:chromium:)`: Obsidian's never shows up as the
    /// system-wide one), else the system-wide one where it is that app's (`systemWideElement(of:)`); anywhere else the
    /// system-wide one. Its field is nil where it can't be told (`element`'s, its role not read, or its subrole as
    /// `isSecure` has it: never "no password field" then); whether any element was told at all (`FieldRead.told`) tells
    /// none told (Obsidian's tree asleep) from one told that is no field. Any thread but the main one.
    static func identity(in app: String? = nil, chromium: Bool = false) -> FieldRead {
        guard !isOwn(app: app) else { return FieldRead(field: nil, told: false) }
        guard let element = chromium ? element(in: app, chromium: true) ?? systemWideElement(of: app) : element() else {
            return FieldRead(field: nil, told: false)
        }
        var role: CFTypeRef?, subrole: CFTypeRef?
        let roleRead = AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
        let subroleRead = AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole)
        var pid: pid_t = 0
        let process = AXUIElementGetPid(element, &pid) == .success ? pid : nil  // no message to the app
        return FieldRead(field: identity(of: element, role: (roleRead, role), subrole: (subroleRead, subrole), process: process),
                         told: true)
    }

    /// `identity`, of `element` (of the app `process`) by what the reads of its role and subrole told.
    static func identity(of element: CFTypeRef, role: (AXError, CFTypeRef?), subrole: (AXError, CFTypeRef?),
                         process: pid_t? = nil) -> FieldIdentity? {
        guard role.0 == .success, let told = role.1 as? String, textRoles.contains(told) else { return nil }
        switch subrole.0 {
        case .success:
            return FieldIdentity(element: element, secure: subrole.1 as? String == kAXSecureTextFieldSubrole as String, process: process)
        case .noValue, .attributeUnsupported: return FieldIdentity(element: element, secure: false, process: process)
        default: return nil
        }
    }

    private static let textRoles: Set<String> = [kAXTextFieldRole as String, kAXTextAreaRole as String, kAXComboBoxRole as String]

    /// The main screen's top in AppKit's coordinates, where Accessibility's start (y down): asked on the main thread, for
    /// the reads made off it (`top`).
    @MainActor
    static var screenTop: CGFloat { NSScreen.screens.first?.frame.maxY ?? 0 }

    /// Its frame on the screen, in AppKit's coordinates (`top`: `screenTop`). Any thread.
    static func frame(top: CGFloat) -> NSRect? {
        element().flatMap { frame(of: $0, top: top) }
    }

    /// `element`'s frame (its position and size, a call each), in AppKit's coordinates. Nil: either not told, or no size.
    private static func frame(of element: AXUIElement, top: CGFloat) -> CGRect? {
        var position: CFTypeRef?, size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &position) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &size) == .success,
              let position, let size else { return nil }
        return appKitFrame(position: position, size: size, top: top)
    }

    /// The frame an element's `position` and `size` tell (AXValues), in AppKit's coordinates (`top`: the main screen's
    /// height). Nil: not AXValues, or no size.
    private static func appKitFrame(position: CFTypeRef, size: CFTypeRef, top: CGFloat) -> CGRect? {
        guard CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero, extent = CGSize.zero
        guard AXValueGetValue(unsafeDowncast(position, to: AXValue.self), .cgPoint, &origin), AXValueGetValue(unsafeDowncast(size, to: AXValue.self), .cgSize, &extent),  // checked
              extent.width > 0, extent.height > 0 else { return nil }
        return PanelAnchor.appKit(CGRect(origin: origin, size: extent), top: top)
    }

    // MARK: The caret, for a panel

    /// The frame of `app`'s frontmost window as the window server lists it (no Accessibility: Chrome's can take longer
    /// than a key may wait), in AppKit's coordinates: its first ordinary window (layer 0) from the front. Nil: `app` not
    /// the one in front, no window listed.
    static func listedWindowFrame(in app: String) -> CGRect? {
        guard let pid = PageContextReader.runningPID(app),
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return nil }
        for window in windows where (window[kCGWindowOwnerPID as String] as? pid_t) == pid
            && (window[kCGWindowLayer as String] as? Int) == 0 {
            guard let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds), rect.width > 100, rect.height > 100 else { continue }
            return PanelAnchor.appKit(rect, top: NSScreen.screens.first?.frame.maxY ?? 0)
        }
        return nil
    }

    /// The frame of the focused window of the app `pid` runs (the one in front: `PageContextReader.runningPID`), in
    /// AppKit's coordinates (`top`: `screenTop`; `PanelAnchor.Memory.learnWindow`): two calls, each waiting `timeout` at
    /// most. Nil: Accessibility not allowed (never asked for here), no window told. Any thread (the panel's anchor reads
    /// it off the main one).
    static func windowFrame(pid: pid_t, top: CGFloat, timeout: Float = 0.05) -> (frame: CGRect?, timedOut: Bool)? {
        guard AXIsProcessTrusted(), !isOwn(pid) else { return nil }
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, timeout)
        var found: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(application, kAXFocusedWindowAttribute as CFString, &found)
        guard error == .success, let found, CFGetTypeID(found) == AXUIElementGetTypeID() else {
            return (nil, error == .cannotComplete)
        }
        let window = unsafeDowncast(found, to: AXUIElement.self)  // checked just above
        AXUIElementSetMessagingTimeout(window, timeout)
        return (frame(of: window, top: top), false)
    }

    /// What Accessibility tells of the caret in the focused element of the app `pid` runs (the one in front:
    /// `PageContextReader.runningPID`), where its field told the panel no rect to trust
    /// (`PanelAnchor`): its bounds (`AXSelectedTextRange` and `AXBoundsForRange`: the caret, the selection's last
    /// character where there is one), the focused window's frame and, with `page`, the frame of the outermost web area
    /// above it (the page: a walk up to the window). In AppKit's coordinates. Each call waits `timeout` at most and
    /// all of them `budget`: one that gets no answer in time ends the read (`timedOut`). Nil: Accessibility not allowed
    /// (never asked for here), nothing focused, a password field. Never during secure input (the caller's to check).
    /// `top`: `screenTop`. Any thread (the panel's anchor reads it off the main one).
    static func caret(pid: pid_t, page: Bool, top: CGFloat, timeout: Float = 0.05,
                      budget: TimeInterval = 0.1) -> PanelAnchor.Accessibility? {
        guard AXIsProcessTrusted(), !isOwn(pid) else { return nil }
        let deadline = ProcessInfo.processInfo.systemUptime + budget
        var read = PanelAnchor.Accessibility()
        // Every element asked waits `timeout` at most (set on each: the system-wide element's would be every call's).
        func value(_ element: AXUIElement, _ name: String, _ parameter: CFTypeRef? = nil) -> CFTypeRef? {
            if !read.timedOut, ProcessInfo.processInfo.systemUptime >= deadline { read.timedOut = true }
            guard !read.timedOut else { return nil }
            AXUIElementSetMessagingTimeout(element, timeout)
            var value: CFTypeRef?
            let error = parameter.map { AXUIElementCopyParameterizedAttributeValue(element, name as CFString, $0, &value) }
                ?? AXUIElementCopyAttributeValue(element, name as CFString, &value)
            if error == .cannotComplete { read.timedOut = true }
            return error == .success ? value : nil
        }
        func child(_ element: AXUIElement, _ name: String) -> AXUIElement? {
            guard let found = value(element, name), CFGetTypeID(found) == AXUIElementGetTypeID() else { return nil }
            return (unsafeDowncast(found, to: AXUIElement.self))  // checked just above
        }
        func rect(_ found: CFTypeRef?) -> CGRect? {
            guard let found, CFGetTypeID(found) == AXValueGetTypeID() else { return nil }
            var told = CGRect.zero
            return AXValueGetValue(unsafeDowncast(found, to: AXValue.self), .cgRect, &told) ? PanelAnchor.appKit(told, top: top) : nil  // checked
        }
        func frame(_ element: AXUIElement) -> CGRect? {
            guard let position = value(element, kAXPositionAttribute), let size = value(element, kAXSizeAttribute) else { return nil }
            return appKitFrame(position: position, size: size, top: top)
        }
        func bounds(_ element: AXUIElement, _ location: Int, _ length: Int) -> CGRect? {
            var range = CFRange(location: location, length: length)
            guard location >= 0, let parameter = AXValueCreate(.cfRange, &range) else { return nil }
            return rect(value(element, kAXBoundsForRangeParameterizedAttribute, parameter))
        }

        let application = AXUIElementCreateApplication(pid)
        guard let focused = child(application, kAXFocusedUIElementAttribute) else { return read.timedOut ? read : nil }
        if value(focused, kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole as String { return nil }
        if let window = child(focused, kAXWindowAttribute) ?? child(application, kAXFocusedWindowAttribute) {
            read.window = frame(window)
        }
        if let selected = value(focused, kAXSelectedTextRangeAttribute), CFGetTypeID(selected) == AXValueGetTypeID() {
            var range = CFRange()
            if AXValueGetValue(unsafeDowncast(selected, to: AXValue.self), .cfRange, &range) {  // checked just above
                read.caret = PanelAnchor.accessibilityCaret(location: range.location, length: range.length) { bounds(focused, $0, $1) }
            }
        }
        if page {
            // The outermost one: an iframe (Google Docs types into one) is a web area of its own, inside the page.
            var current: AXUIElement? = focused
            for _ in 0..<40 {
                guard let node = current else { break }
                let role = value(node, kAXRoleAttribute) as? String
                if role == kAXWindowRole as String { break }
                if role == "AXWebArea", let area = frame(node) { read.page = area }
                current = child(node, kAXParentAttribute)
            }
        }
        return read
    }
}
