import AllInOneIMECore
import AllInOneIMEMac
import ApplicationServices
import Foundation
import InputMethodKit

/// What is right before the caret of the field being typed in, read with Accessibility for the session's late read of
/// what is before a run (`SessionOutput.readBeforeRun`): should ⌫ take the run out again, the magic key and digit
/// punctuation go by it (the core's `LastTyped.beforeRun`). The focused element of the app typed in, as the password
/// check finds it (`FocusedField.element(in:chromium:)`; else the system-wide one where it is that app's), only where it
/// is surely no password field (`FrontContextReader.isNoPassword`: one that can't be told is refused) with secure input
/// off; its caret (`kAXSelectedTextRangeAttribute`, nothing selected) and the string of the two characters before it
/// (`kAXStringForRangeParameterizedAttribute`), never more of its text. Nil where it can't be read: Accessibility not
/// allowed, no element, a password field or one whose kind can't be told, something selected, no answer (a quarter of a
/// second at most per call). Nothing of it is logged.
enum TextBeforeCaret {
    /// How many characters (UTF-16 units, as Accessibility counts) before the caret are read: the run's first one, in the
    /// field by then, and the one before it. Fewer only where the caret is that near the field's start.
    static let length = 2

    /// The characters before the caret of the focused field of `app` (a bundle id: the app being typed in; `chromium`: an
    /// Electron app with a tree to wake, `wakesTree`). Any thread but the main one: it waits on the app.
    static func read(in app: String?, chromium: Bool) -> String? {
        guard let element = FocusedField.element(in: app, chromium: chromium) ?? FocusedField.systemWideElement(of: app),
              FrontContextReader.isNoPassword(element),
              // The focus may have gone to a password prompt since the key: secure input is asked again.
              !SecureInput.isOn,
              let caret = SelectedText.selectedRange(of: element), caret.length == 0, caret.location >= 0 else { return nil }
        var range = CFRange(location: max(0, caret.location - length), length: min(caret.location, length))
        guard range.length > 0 else { return "" }  // at the field's start: nothing before the caret
        var text: CFTypeRef?
        guard let parameter = AXValueCreate(.cfRange, &range),
              AXUIElementCopyParameterizedAttributeValue(element, kAXStringForRangeParameterizedAttribute as CFString,
                                                         parameter, &text) == .success,
              let told = text as? String else { return nil }
        // Fewer characters than asked would be taken for the field's start: none rather than a wrong one.
        return told.utf16.count == range.length ? told : nil
    }
}

extension AllInOneIMEInputController {
    /// `SessionOutput.readBeforeRun`: the two characters before the caret of the field the session asked about
    /// (`TextBeforeCaret`), read off the main thread once the key that asked is done (the app types the run's first
    /// character only once the input method has answered it), and handed back for the read (`id`) and the focus it was
    /// asked in (`SessionEvent.beforeRun`; nil: not read). No key waits for it: one that comes before the answer makes
    /// the session drop it, and the keys do what they did before it was read. Never while secure input is on, nor of the
    /// self-test's harness field (the focused element is never the harness's): nil.
    @MainActor
    func readBeforeRun(id: Int, focus: Int, in client: IMKTextInput?) {
        let box = WeakBox(self)
        let told: @Sendable (String?) -> Void = { text in
            DispatchQueue.main.async { MainActor.assumeIsolated { box.value?.received(.beforeRun(text, id: id, focus: focus)) } }
        }
        guard passwordField == nil, !services.secureInputActive() else { return told(nil) }
        let app = (client ?? clientOverride ?? self.client())?.bundleIdentifier()
        let chromium = wakesTree(app)
        DispatchQueue.main.async {
            DispatchQueue.global(qos: .userInitiated).async { told(TextBeforeCaret.read(in: app, chromium: chromium)) }
        }
    }
}
