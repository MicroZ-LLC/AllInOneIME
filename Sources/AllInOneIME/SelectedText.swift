import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import ApplicationServices
import InputMethodKit

enum SelectedText {
    static let maxRead = FieldReading.maxSelection

    @MainActor
    static func mayBeUntold(in client: IMKTextInput?, chromium: Bool) -> Bool {
        guard AXIsProcessTrusted() else { return false }
        guard let client, !chromium else { return true }
        let range = client.selectedRange()
        return range.location == NSNotFound || range.length == NSNotFound
    }

    static func focusedElement(in app: String?, chromium: Bool) -> AXUIElement? {
        guard let element = FocusedField.element(in: app, chromium: chromium) ?? FocusedField.systemWideElement(of: app),
              FrontContextReader.isNoPassword(element) else { return nil }
        return element
    }

    static func readWithAccessibility(in app: String?, chromium: Bool) -> String? {
        focusedElement(in: app, chromium: chromium).flatMap(selectedText(of:))
    }

    static func readInBrowser(_ app: String) -> String? {
        guard let pid = FocusedField.process(of: app), pid != getpid() else { return nil }
        PageContextReader.wake(pid: pid)
        defer { PageContextReader.release(pid: pid) }
        let deadline = ProcessInfo.processInfo.systemUptime + FrontContextReader.wokenBudget
        PageContextReader.boundCalls()
        // swiftlint:disable:next ax_element_outside_readers - another process's: `pid != getpid()` above
        let application = AXUIElementCreateApplication(pid)
        guard let focused = FrontContextReader.builtFocus(application, by: deadline),
              FrontContextReader.passwordState(focused, by: deadline) == false, !SecureInput.isOn else { return nil }
        return selectedText(of: focused)
    }

    private static let pageFieldBudget: TimeInterval = 5
    private static let pageHoldsBudget: TimeInterval = 3

    private static func tellsPage(_ app: String) -> Bool { ChromiumApps.isBrowser(app) || FrontContextReader.wakesTree(app) }

    static func pageField(in app: String?) -> PageField? {
        guard let app, tellsPage(app) else { return nil }
        let deadline = ProcessInfo.processInfo.systemUptime + pageFieldBudget
        return inPage(app) { page in
            guard let field = FrontContextReader.builtFocus(page, by: deadline) else { return .untold }
            return switch FrontContextReader.passwordState(field, by: deadline) {
            case true?: .password
            case false?: .text
            case nil: .untold
            }
        } ?? .untold
    }

    static func pageHolds(_ text: PlacedText, in app: String?) -> Bool? {
        guard let app, AllInOneIMEInputController.chromiumApps.isChromium(app) else { return nil }
        guard !FieldInfo(app: app).tellsNoField else { return false }
        let deadline = ProcessInfo.processInfo.systemUptime + pageHoldsBudget
        return inPage(app) { page in
            while let field = FrontContextReader.builtFocus(page, by: deadline), FrontContextReader.isNoPassword(field, by: deadline) {
                if let before = TextBeforeCaret.read(from: field, length: text.readLength), text.ends(before) { return true }
                guard ProcessInfo.processInfo.systemUptime + 0.1 < deadline else { return false }
                // swiftlint:disable:next blocking_call - the reader's own thread, never the main one
                Thread.sleep(forTimeInterval: 0.1)
            }
            return false
        } ?? false
    }

    private static func inPage<Told>(_ app: String, _ read: (AXUIElement) -> Told) -> Told? {
        guard AXIsProcessTrusted(), !SecureInput.isOn, let pid = FocusedField.process(of: app),
              let page = FocusedField.application(pid) else { return nil }
        let wakes = AllInOneIMEInputController.chromiumApps.wakesWithEnhancedUserInterface(app)
        if wakes { PageContextReader.wake(pid: pid) }
        defer { if wakes { PageContextReader.release(pid: pid) } }
        PageContextReader.boundCalls()
        if !wakes, FrontContextReader.wakesTree(app) { _ = FocusedField.element(in: app, chromium: true) }
        return read(page)
    }

    static func keepPageAwake(_ app: String?, while busy: @MainActor () -> Bool) async {
        guard let app, AllInOneIMEInputController.chromiumApps.wakesWithEnhancedUserInterface(app), AXIsProcessTrusted(),
              let pid = FocusedField.process(of: app) else { return }
        PageContextReader.wake(pid: pid)
        defer { PageContextReader.release(pid: pid) }
        while await busy() { try? await Task.sleep(for: .milliseconds(100)) }
    }

    private static func selectedText(of element: AXUIElement) -> String? {
        if let range = selectedRange(of: element), range.length > maxRead {
            log.notice("selection not read (AX): \(range.length) UTF-16 units, more than \(maxRead)")
            return nil
        }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &value) == .success,
              let text = value as? String, !text.isEmpty, text.utf16.count <= maxRead else { return nil }
        if Composer.Selection.isNone(text) { log.notice("selection read (AX): only blanks, \(text.utf16.count) UTF-16 units") }
        return text
    }

    static func selectedRange(of element: AXUIElement) -> CFRange? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        return AXValueGetValue(unsafeDowncast(value, to: AXValue.self), .cfRange, &range) ? range : nil
    }
}

extension AllInOneIMEInputController {
    @MainActor
    func readSelectionAfterKey(id: Int, in target: IMKTextInput?) {
        let (box, app) = (WeakBox(self), target?.bundleIdentifier())
        let chromium = wakesTree(app)
        DispatchQueue.global(qos: .userInitiated).async {
            let text = if let app, ChromiumApps.isBrowser(app) {
                SelectedText.readInBrowser(app)
            } else {
                SelectedText.readWithAccessibility(in: app, chromium: chromium)
            }
            if let text { log.notice("selection read (AX, after the key, \(text.count) characters)") }
            let selection = text.map { Composer.Selection(text: $0) }
            DispatchQueue.main.async { MainActor.assumeIsolated { box.value?.received(.selection(selection, id: id)) } }
        }
    }
}
