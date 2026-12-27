import AllInOneIMECore
import AppKit

extension AutocompleteSwitch {
    static var words: Autocomplete.Words { Autocomplete.Words(language: UIText.language) }

    static func lineItems(_ shown: Shown, _ config: Config) -> [NSMenuItem] {
        let reason = shown.reason.map { [words.reason($0)] } ?? []
        return (reason + words.destinationLines(config)).map(lineItem) + (shown.reason == .signIn ? [signInItem] : [])
    }

    private static func lineItem(_ text: String) -> NSMenuItem {
        let line = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        line.isEnabled = false
        line.indentationLevel = 1
        return line
    }

    private static var signInItem: NSMenuItem {
        let item = NSMenuItem(
            title: tr("登录…", "Sign In…"), action: #selector(AllInOneIMEInputController.signInForAutocomplete(_:)), keyEquivalent: "")
        item.indentationLevel = 1
        return item
    }

    static func writable(_ edits: [AIConfig.Edit], _ config: Config, signedIn: Bool) -> (edits: [AIConfig.Edit], signsIn: Bool) {
        guard edits.contains(.autocomplete(true)), !signedIn || cloudState().signedOut else { return (edits, false) }
        return (edits.filter { $0 != .autocomplete(true) }, true)
    }

    static func turnOnAgain() {
        if cloudState().signedOut { openSignIn() } else { write(true, notify: nil) }
    }

    static func showSignIn() {
        guard Bundle.main.bundleIdentifier != nil else { return log.error("no sign-in outside the app") }
        SettingsWindow.shared.show(page: SettingsSpot.autocomplete.page, spot: .autocomplete, activating: true)
        SettingsWindow.shared.settings.signInAtTheSwitch()
    }
}

extension [Doctor.Finding] {
    func askingOnceToSignIn(_ config: Config?) -> [Doctor.Finding] {
        let asking = indices.filter { self[$0].fix == .openKeyField(.hosted) }
        let kept = config?.ai == .provider(.hosted) ? asking.first : asking.last
        return indices.filter { $0 == kept || !asking.contains($0) }.map { self[$0] }
    }
}
