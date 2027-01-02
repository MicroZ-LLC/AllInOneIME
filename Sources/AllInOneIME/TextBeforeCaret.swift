import AllInOneIMECore
import AllInOneIMEMac
import ApplicationServices
import Foundation
import InputMethodKit

enum TextBeforeCaret {
    static let length = 2

    static func read(in app: String?, chromium: Bool) -> String? {
        SelectedText.focusedElement(in: app, chromium: chromium).flatMap { read(from: $0, length: length) }
    }

    static func read(from element: AXUIElement, length: Int) -> String? {
        guard !SecureInput.isOn,
              let caret = SelectedText.selectedRange(of: element), caret.length == 0, caret.location >= 0 else { return nil }
        var range = CFRange(location: max(0, caret.location - length), length: min(caret.location, length))
        guard range.length > 0 else { return "" }
        var text: CFTypeRef?
        guard let parameter = AXValueCreate(.cfRange, &range),
              AXUIElementCopyParameterizedAttributeValue(element, kAXStringForRangeParameterizedAttribute as CFString,
                                                         parameter, &text) == .success,
              let told = text as? String else { return nil }
        return told.utf16.count == range.length ? told : nil
    }
}

extension AllInOneIMEInputController {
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
