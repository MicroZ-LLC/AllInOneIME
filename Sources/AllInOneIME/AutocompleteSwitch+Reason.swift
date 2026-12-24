import AllInOneIMECore
import AppKit

extension AutocompleteSwitch {
    static var words: Autocomplete.Words { Autocomplete.Words(language: UIText.language) }

    static func line(_ reason: Autocomplete.Reason?, _ asks: Config?) -> String? {
        let parts = [reason.map(words.reason), asks.flatMap(destination)].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: tr("。", ". "))
    }

    static func lineItems(_ shown: Shown) -> [NSMenuItem] {
        let reason = shown.reason.map { [words.reason($0)] } ?? []
        let destination = shown.fast.map(words.destinationLines) ?? []
        return (reason + destination).map(lineItem) + (shown.reason == .signIn ? [signInItem] : [])
    }

    private static func lineItem(_ text: String) -> NSMenuItem {
        let line = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        line.isEnabled = false
        line.indentationLevel = 1
        return line
    }

    private static var signInItem: NSMenuItem {
        let item = NSMenuItem(title: tr("登录…", "Sign In…"), action: #selector(AllInOneIMEInputController.signInForAutocomplete(_:)), keyEquivalent: "")
        item.indentationLevel = 1
        return item
    }

    static func showSignIn() {
        guard Bundle.main.bundleIdentifier != nil else { return log.error("no sign-in outside the app") }
        SettingsWindow.shared.show(page: SettingsSpot.autocomplete.page, spot: .autocomplete, activating: true)
        SettingsWindow.shared.settings.signInAtTheSwitch()
    }
}
