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

    static func writable(_ edits: [AIConfig.Edit], _ config: Config, signedIn: Bool) -> (edits: [AIConfig.Edit], signsIn: Bool) {
        var changed = config
        AIConfig.apply(edits, to: &changed)
        guard edits.contains(.autocomplete(true)), changed.provider == .hosted, !signedIn || cloudState().signedOut else { return (edits, false) }
        return (edits.filter { $0 != .autocomplete(true) }, true)
    }

    static func turnOnAgain() {
        guard LiveConfig.current.provider == .hosted else { return }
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
        let kept = config?.ai.agent == nil ? asking.first : asking.last
        return indices.filter { $0 == kept || !asking.contains($0) }.map { self[$0] }
    }
}
