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

    private static func selectedText(of element: AXUIElement) -> String? {
        if let range = selectedRange(of: element), range.length > maxRead {
            log.notice("selection not read (AX): \(range.length) UTF-16 units, more than \(maxRead)")
            return nil
        }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &value) == .success,
              let text = value as? String, !text.isEmpty, text.utf16.count <= maxRead else { return nil }
        guard !Composer.Selection.isNone(text) else {
            log.notice("selection not read (AX): only blanks, \(text.utf16.count) UTF-16 units")
            return nil
        }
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
