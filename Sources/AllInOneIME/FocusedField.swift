import AllInOneIMEMac
import AppKit
import os

enum FocusedField {
    static func isOwn(_ pid: pid_t) -> Bool { pid == getpid() }

    static func isOwn(app: String?) -> Bool { app.map(FrontContextReader.isOwn) ?? false }

    static var ownAppInFront: Bool { NSRunningApplication.current.isActive || ownWindowKey.withLock { $0 } }

    private static let ownWindowKey = OSAllocatedUnfairLock(initialState: false)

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

    @MainActor private static var keyObservers: [NSObjectProtocol] = []

    static func element() -> AXUIElement? {
        guard AXIsProcessTrusted(), !ownAppInFront else { return nil }
        return FocusedElementRead.read(ownPID: getpid(), focusedApplication: focusedApplication) {
            focusedElement(of: AXUIElementCreateApplication($0))
        }
    }

    private static func focusedApplication() -> pid_t? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.25)
        var application: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedApplicationAttribute as CFString, &application) == .success,
              let application, CFGetTypeID(application) == AXUIElementGetTypeID() else { return nil }
        var pid: pid_t = 0
        return AXUIElementGetPid(unsafeDowncast(application, to: AXUIElement.self), &pid) == .success ? pid : nil
    }

    private static func focusedElement(of root: AXUIElement) -> AXUIElement? {
        AXUIElementSetMessagingTimeout(root, 0.25)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(root, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = unsafeDowncast(focused, to: AXUIElement.self)
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success, !isOwn(pid) else { return nil }
        AXUIElementSetMessagingTimeout(element, 0.25)
        return element
    }

    static func element(in app: String?) -> AXUIElement? {
        guard AXIsProcessTrusted(), let pid = process(of: app), !isOwn(pid) else { return nil }
        return FocusedElementRead.read(ownPID: getpid(), focusedApplication: { pid }) {
            focusedElement(of: AXUIElementCreateApplication($0))
        }
    }

    static func element(in app: String?, chromium: Bool) -> AXUIElement? {
        guard chromium, AXIsProcessTrusted(), !SecureInput.isOn, let running = running(app), !isOwn(running.processIdentifier)
        else { return element(in: app) }
        let deadline = wake(running) + wakeTime
        let application = AXUIElementCreateApplication(running.processIdentifier)
        while true {
            if let element = focusedElement(of: application) { return element }
            guard ProcessInfo.processInfo.systemUptime + 0.04 < deadline else { return nil }
            // swiftlint:disable:next blocking_call - the callers' own thread, never the main one
            Thread.sleep(forTimeInterval: 0.04)
        }
    }

    static let wakeTime: TimeInterval = 0.5
    private static let woken = OSAllocatedUnfairLock(initialState: [pid_t: (launched: Date?, at: TimeInterval)]())

    private static func wake(_ app: NSRunningApplication) -> TimeInterval {
        let (pid, launched, start) = (app.processIdentifier, app.launchDate, ProcessInfo.processInfo.systemUptime)
        let before = woken.withLock { woken -> TimeInterval? in
            if let wake = woken[pid], wake.launched == launched { return wake.at }
            woken[pid] = (launched, start)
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

    static func process(of app: String?) -> pid_t? { running(app)?.processIdentifier }

    static func application(_ pid: pid_t) -> AXUIElement? { isOwn(pid) ? nil : AXUIElementCreateApplication(pid) }

    private static func running(_ app: String?) -> NSRunningApplication? {
        guard let app, !app.isEmpty else { return nil }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: app)
        if let active = running.first(where: \.isActive) { return active }
        return running.count == 1 ? running.first : nil
    }

    static func systemWideElement(of app: String?) -> AXUIElement? {
        guard !isOwn(app: app), let element = element() else { return nil }
        guard let pid = process(of: app) else { return element }
        guard !isOwn(pid) else { return nil }
        var told: pid_t = 0
        return AXUIElementGetPid(element, &told) == .success && told == pid ? element : nil
    }

    static func accessibilityCaretOffset(in app: String?) -> Int? { element(in: app).flatMap(caretOffset) }

    private static func caretOffset(of element: AXUIElement) -> Int? {
        var subrole: CFTypeRef?
        switch AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole) {
        case .success where subrole as? String != kAXSecureTextFieldSubrole as String: break
        case .noValue, .attributeUnsupported: break
        default: return nil
        }
        var selected: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &selected) == .success,
              let selected, CFGetTypeID(selected) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(unsafeDowncast(selected, to: AXValue.self), .cfRange, &range),
              range.location >= 0, range.length == 0 else { return nil }
        return range.location
    }

    private static let smallestBox = CGSize(width: 40, height: 12)
    private static let mostUnseen = 64

    private static func hidesItsText(_ element: AXUIElement) -> Bool? {
        var classes: CFTypeRef?
        switch AXUIElementCopyAttributeValue(element, "AXDOMClassList" as CFString, &classes) {
        case .success: return (classes as? [String])?.contains("native-edit-context") == true
        case .noValue, .attributeUnsupported: return false
        default: return nil
        }
    }

    static func tellsEmpty(in app: String?) -> Bool? {
        guard let element = element(in: app), let caret = caretOffset(of: element) else { return nil }
        guard caret == 0 else { return false }
        var characters: CFTypeRef?, value: CFTypeRef?
        guard hidesItsText(element) == false, let box = frame(of: element, top: 0)?.size,
              AXUIElementCopyAttributeValue(element, kAXNumberOfCharactersAttribute as CFString, &characters) == .success,
              let count = characters as? Int else { return nil }
        guard count <= mostUnseen, box.width >= smallestBox.width, box.height >= smallestBox.height else { return false }
        guard count > 0 else { return true }
        guard AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &value) == .success, let text = value as? String else { return nil }
        return text.unicodeScalars.allSatisfy { $0.properties.isWhitespace || $0.properties.isDefaultIgnorableCodePoint }
    }

    static func isSecure(in app: String?) -> Bool? {
        guard let element = element(in: app) else { return nil }
        var subrole: CFTypeRef?
        switch AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole) {
        case .success: return subrole as? String == kAXSecureTextFieldSubrole as String
        case .noValue, .attributeUnsupported: return false
        default: return nil
        }
    }

    static func identity(in app: String? = nil, chromium: Bool = false) -> FieldRead {
        guard !isOwn(app: app) else { return FieldRead(field: nil, told: false) }
        guard let element = chromium ? element(in: app, chromium: true) ?? systemWideElement(of: app) : element() else {
            return FieldRead(field: nil, told: false)
        }
        var role: CFTypeRef?, subrole: CFTypeRef?
        let roleRead = AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
        let subroleRead = AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole)
        var pid: pid_t = 0
        let process = AXUIElementGetPid(element, &pid) == .success ? pid : nil
        return FieldRead(field: identity(of: element, role: (roleRead, role), subrole: (subroleRead, subrole), process: process),
                         told: true, place: place(of: element))
    }

    static func place(of element: AXUIElement) -> FieldPlace {
        func text(_ element: AXUIElement, _ attribute: String) -> String? {
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
            return value as? String
        }
        var window: CFTypeRef?
        let read = AXUIElementCopyAttributeValue(element, kAXWindowAttribute as CFString, &window)
        let title = read == .success && window.map(CFGetTypeID) == AXUIElementGetTypeID()
            ? window.flatMap { text(unsafeDowncast($0, to: AXUIElement.self), kAXTitleAttribute) } : nil
        let labels = [kAXTitleAttribute, kAXDescriptionAttribute, kAXPlaceholderValueAttribute].compactMap { text(element, $0) }
        return FieldPlace(window: title, label: labels.filter { !$0.isEmpty }.joined(separator: "\n"))
    }

    static func identity(of element: CFTypeRef, role: (AXError, CFTypeRef?), subrole: (AXError, CFTypeRef?),
                         process: pid_t? = nil) -> FieldIdentity? {
        guard role.0 == .success, let told = role.1 as? String, textRoles.contains(told) else { return nil }
        let isOneLine = told != kAXTextAreaRole as String
        switch subrole.0 {
        case .success:
            return FieldIdentity(element: element, secure: subrole.1 as? String == kAXSecureTextFieldSubrole as String, process: process,
                                 isOneLine: isOneLine)
        case .noValue, .attributeUnsupported: return FieldIdentity(element: element, secure: false, process: process, isOneLine: isOneLine)
        default: return nil
        }
    }

    private static let textRoles: Set<String> = [kAXTextFieldRole as String, kAXTextAreaRole as String, kAXComboBoxRole as String]

    @MainActor
    static var screenTop: CGFloat { NSScreen.screens.first?.frame.maxY ?? 0 }

    static func frame(top: CGFloat) -> NSRect? {
        element().flatMap { frame(of: $0, top: top) }
    }

    @MainActor
    static func ownFrame() -> NSRect? {
        guard let window = NSApp.keyWindow, let editor = window.firstResponder as? NSTextView else { return nil }
        let field = editor.isFieldEditor ? editor.delegate as? NSView ?? editor : editor
        return window.convertToScreen(field.convert(field.visibleRect.intersection(field.bounds), to: nil))
    }

    private static func frame(of element: AXUIElement, top: CGFloat) -> CGRect? {
        var position: CFTypeRef?, size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &position) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &size) == .success,
              let position, let size else { return nil }
        return appKitFrame(position: position, size: size, top: top)
    }

    private static func appKitFrame(position: CFTypeRef, size: CFTypeRef, top: CGFloat) -> CGRect? {
        guard CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero, extent = CGSize.zero
        guard AXValueGetValue(unsafeDowncast(position, to: AXValue.self), .cgPoint, &origin), AXValueGetValue(unsafeDowncast(size, to: AXValue.self), .cgSize, &extent),
              extent.width > 0, extent.height > 0 else { return nil }
        return PanelAnchor.appKit(CGRect(origin: origin, size: extent), top: top)
    }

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

    static func windowFrame(pid: pid_t, top: CGFloat, timeout: Float = 0.05) -> (frame: CGRect?, timedOut: Bool)? {
        guard AXIsProcessTrusted(), !isOwn(pid) else { return nil }
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, timeout)
        var found: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(application, kAXFocusedWindowAttribute as CFString, &found)
        guard error == .success, let found, CFGetTypeID(found) == AXUIElementGetTypeID() else {
            return (nil, error == .cannotComplete)
        }
        let window = unsafeDowncast(found, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(window, timeout)
        return (frame(of: window, top: top), false)
    }

    static func caret(pid: pid_t, page: Bool, top: CGFloat, timeout: Float = 0.05,
                      budget: TimeInterval = 0.1) -> PanelAnchor.Accessibility? {
        guard AXIsProcessTrusted(), !isOwn(pid) else { return nil }
        let deadline = ProcessInfo.processInfo.systemUptime + budget
        var read = PanelAnchor.Accessibility()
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
            return (unsafeDowncast(found, to: AXUIElement.self))
        }
        func rect(_ found: CFTypeRef?) -> CGRect? {
            guard let found, CFGetTypeID(found) == AXValueGetTypeID() else { return nil }
            var told = CGRect.zero
            return AXValueGetValue(unsafeDowncast(found, to: AXValue.self), .cgRect, &told) ? PanelAnchor.appKit(told, top: top) : nil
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
            if AXValueGetValue(unsafeDowncast(selected, to: AXValue.self), .cfRange, &range) {
                read.caret = PanelAnchor.accessibilityCaret(location: range.location, length: range.length) { bounds(focused, $0, $1) }
            }
        }
        if page {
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
