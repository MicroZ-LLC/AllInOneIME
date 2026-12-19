import AllInOneIMECore
import InputMethodKit

extension AllInOneIMEInputController {
    /// The keyboard layout told to the field, and the menu bar icon set to match it.
    @MainActor
    func applyKeyboardLayoutAndMenuBarMark(client target: IMKTextInput?) {
        applyKeyboardLayout(client: target)
        // The menu bar icon shows Code's mark while the field being typed in is in Code.
        if Self.activeController === self { MenuBarIcon.shared.setCode(composer.coding ? composer.messages.codeMode : nil) }
    }
}
