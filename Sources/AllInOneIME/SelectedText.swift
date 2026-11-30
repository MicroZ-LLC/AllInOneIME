import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import ApplicationServices
import InputMethodKit

/// The text selected in the field when an @ command starts on it (`Composer.selection`), and where it is.
///
/// Read with the text input protocol (`FieldReading.selection`, the Mac library's): the client's `selectedRange()` and the
/// text in it (`attributedSubstring`), which Cocoa (NSTextView), WebKit and most fields answer. Chromium and Electron apps
/// often report no selection there: then the Accessibility API's selected text of the focused element of the app typed
/// in, after the key, only if this app may use it already (`AXIsProcessTrusted`; never asked from here). Never during
/// secure input, never a secure text field. Only how it was read and how long it is go to the log, never the text.
enum SelectedText {
    /// The longest selection read, in UTF-16 units (`FieldReading.maxSelection`): a longer one isn't read.
    static let maxRead = FieldReading.maxSelection

    /// Whether a selection the text input protocol didn't tell may be there all the same, for Accessibility to read
    /// (`readWithAccessibility`, after the key: `FieldContext.selectionFollows`): this app may use Accessibility, and the
    /// field told no range, or is a Chromium or Electron app's (`chromium`), which often reports none with one. A field
    /// that told its caret is believed: nothing is selected there.
    @MainActor
    static func mayBeUntold(in client: IMKTextInput?, chromium: Bool) -> Bool {
        guard AXIsProcessTrusted() else { return false }
        guard let client, !chromium else { return true }
        let range = client.selectedRange()
        return range.location == NSNotFound || range.length == NSNotFound
    }

    /// The focused element of the app typed in (`app`, a bundle id: `FocusedField.element(in:chromium:)`; one built on
    /// Chromium or Electron with a tree to wake, `chromium`, its tree woken and, just woken, waited for: Obsidian tells
    /// none until then), else the system-wide one where it is that app's (`FocusedField.systemWideElement(of:)`: as the
    /// focus goes from one app to another it may be the app's before), if Accessibility may be used (a quarter of a
    /// second at most per call), unless it is a password field.
    private static func focusedElement(in app: String?, chromium: Bool) -> AXUIElement? {
        guard let element = FocusedField.element(in: app, chromium: chromium) ?? FocusedField.systemWideElement(of: app)
        else { return nil }
        var subrole: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole) == .success,
           subrole as? String == kAXSecureTextFieldSubrole as String { return nil }
        return element
    }

    /// The selected text (`kAXSelectedTextAttribute`) of the focused element of `app` (`focusedElement(in:chromium:)`),
    /// no longer than `maxRead`; nil for nothing but blanks (`Composer.Selection.isNone`). Off the main thread: after
    /// the "@" key (up to four calls of a quarter of a second each, and `FocusedField.wakeTime` at most for a tree of an
    /// app built on Chromium or Electron just woken).
    static func readWithAccessibility(in app: String?, chromium: Bool) -> String? {
        guard let element = focusedElement(in: app, chromium: chromium) else { return nil }
        // How long first: a huge selection isn't read at all.
        if let range = selectedRange(of: element), range.length > maxRead {
            log.notice("selection not read (AX): \(range.length) UTF-16 units, more than \(maxRead)")
            return nil
        }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &value) == .success,
              let text = value as? String, !text.isEmpty, text.utf16.count <= maxRead else { return nil }
        // Slack's empty message field tells "\n", all of it selected.
        guard !Composer.Selection.isNone(text) else {
            log.notice("selection not read (AX): only blanks, \(text.utf16.count) UTF-16 units")
            return nil
        }
        return text
    }

    private static func selectedRange(of element: AXUIElement) -> CFRange? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        return AXValueGetValue(value as! AXValue, .cfRange, &range) ? range : nil  // checked just above
    }
}

extension AllInOneIMEInputController {
    /// The selection only Accessibility tells (`SessionOutput.readSelection`), read off the main thread once the "@" key is
    /// answered (the app answers it on its own main thread, free once the key is), of the app `target` is a field of (one
    /// built on Chromium or Electron with a tree to wake, `wakesTree`, woken: `SelectedText.readWithAccessibility`), and
    /// handed back to the session as read `id` (`SessionEvent.selection`): a key parked for it is done then, and one that
    /// settled it as none dropped it. Only how long it is is logged.
    @MainActor
    func readSelectionAfterKey(id: Int, in target: IMKTextInput?) {
        let (box, app) = (WeakBox(self), target?.bundleIdentifier())
        let chromium = wakesTree(app)
        DispatchQueue.global(qos: .userInitiated).async {
            let text = SelectedText.readWithAccessibility(in: app, chromium: chromium)
            if let text { log.notice("selection read (AX, after the key, \(text.count) characters)") }
            let selection = text.map { Composer.Selection(text: $0) }
            DispatchQueue.main.async { MainActor.assumeIsolated { box.value?.received(.selection(selection, id: id)) } }
        }
    }
}
