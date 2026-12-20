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
/// secure input, never a field not surely told to be no password field. Only how it was read and how long it is go to the
/// log, never the text.
enum SelectedText {
    /// The longest selection read, in UTF-16 units (`FieldReading.maxSelection`): a longer one isn't read.
    static let maxRead = FieldReading.maxSelection

    /// Whether a selection the text input protocol didn't tell may be there all the same, for Accessibility to read
    /// (`readWithAccessibility`, after the key: `FieldContext.selectionFollows`): this app may use Accessibility, and the
    /// field told no range, or is a Chromium or Electron app's (`chromium`; not a web view host's: `fieldReading`), which
    /// often reports none with one. A field that told its caret is believed: nothing is selected there.
    @MainActor
    static func mayBeUntold(in client: IMKTextInput?, chromium: Bool) -> Bool {
        guard AXIsProcessTrusted() else { return false }
        guard let client, !chromium else { return true }
        let range = client.selectedRange()
        return range.location == NSNotFound || range.length == NSNotFound
    }

    /// The focused element of the app typed in (`app`, a bundle id: `FocusedField.element(in:chromium:)`; an Electron
    /// app with a tree to wake, `chromium`, its tree woken and, just woken, waited for: Obsidian tells
    /// none until then), else the system-wide one where it is that app's (`FocusedField.systemWideElement(of:)`: as the
    /// focus goes from one app to another it may be the app's before), if Accessibility may be used (a quarter of a
    /// second at most per call), only where it is surely no password field (`FrontContextReader.isNoPassword`, asked
    /// after the wake, as `readInBrowser` asks it): one whose role or subrole gets no answer is refused, in every app
    /// alike. The session may ask for the selection where the field's password state is still unknown (an app whose
    /// tree the shell wakes: an Electron app, a web view host), or the focus may have moved since it was told. The
    /// characters before the caret are read of it too (`TextBeforeCaret`).
    static func focusedElement(in app: String?, chromium: Bool) -> AXUIElement? {
        guard let element = FocusedField.element(in: app, chromium: chromium) ?? FocusedField.systemWideElement(of: app),
              FrontContextReader.isNoPassword(element) else { return nil }
        return element
    }

    /// The selected text (`kAXSelectedTextAttribute`) of the focused element of `app` (`focusedElement(in:chromium:)`),
    /// no longer than `maxRead`; nil for nothing but blanks (`Composer.Selection.isNone`). Off the main thread: after
    /// the "@" key (up to five calls of a quarter of a second each, and `FocusedField.wakeTime` at most for the tree of
    /// an Electron app just woken).
    static func readWithAccessibility(in app: String?, chromium: Bool) -> String? {
        focusedElement(in: app, chromium: chromium).flatMap(selectedText(of:))
    }

    /// The selected text of the focused field of `app`, a Chromium browser, whose page tells no field until its tree is
    /// woken (its password check answers unknown then: `FieldInfo.chromiumBrowser`): woken as the window in front's read
    /// wakes it (`FrontContextReader.read`), the field waited for as the tree is built (`builtFocus`), read only once it
    /// is told no password field with secure input off, and the page let go after. Off the main thread: up to
    /// `FrontContextReader.wokenBudget`.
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

    /// The selected text of `element` (`readWithAccessibility`'s rule).
    private static func selectedText(of element: AXUIElement) -> String? {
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

    /// The selected range `element` tells (`kAXSelectedTextRangeAttribute`; an empty one: the caret), nil where it tells
    /// none. Also where the characters before the caret are read (`TextBeforeCaret`).
    static func selectedRange(of element: AXUIElement) -> CFRange? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        return AXValueGetValue(unsafeDowncast(value, to: AXValue.self), .cfRange, &range) ? range : nil  // checked just above
    }
}

extension AllInOneIMEInputController {
    /// The selection only Accessibility tells (`SessionOutput.readSelection`), read off the main thread once the "@" key is
    /// answered (the app answers it on its own main thread, free once the key is), of the app `target` is a field of (an
    /// Electron app with a tree to wake, `wakesTree`, woken: `SelectedText.readWithAccessibility`; a Chromium browser's
    /// page woken and its field told no password field first: `SelectedText.readInBrowser`), and
    /// handed back to the session as read `id` (`SessionEvent.selection`): a key parked for it is done then, and one that
    /// settled it as none dropped it. Only how long it is is logged. A web view host (Microsoft Teams) is read as any
    /// other app, as before 0.7.9: its page tree is woken only by a read of the window in front (`FrontContextReader`),
    /// never by a key.
    @MainActor
    func readSelectionAfterKey(id: Int, in target: IMKTextInput?) {
        let (box, app) = (WeakBox(self), target?.bundleIdentifier())
        let chromium = wakesTree(app)
        DispatchQueue.global(qos: .userInitiated).async {
            // A Chromium browser's field: told no password field only once its page is woken (`readInBrowser`).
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
