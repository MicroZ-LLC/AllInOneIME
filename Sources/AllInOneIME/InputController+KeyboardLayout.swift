import AllInOneIMECore
import InputMethodKit

extension AllInOneIMEInputController {
    @MainActor
    func applyKeyboardLayoutAndMenuBarMark(client target: IMKTextInput?) {
        applyKeyboardLayout(client: target)
        if Self.activeController === self { MenuBarIcon.shared.setCode(composer.coding ? composer.messages.codeMode : nil) }
    }
}
