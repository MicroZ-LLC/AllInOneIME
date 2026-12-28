enum CloudAutocompleteBlockHarness {
    static let swift = #"""

@MainActor
enum BlockChild {
    static let help = "What Autocomplete (Beta) does", more = "More settings for Autocomplete (Beta)"
    static let pressable: [NSAccessibility.Role] = [.button, .menuButton, .popUpButton, .link]
    static let size = NSSize(width: 600, height: 200)

    static let withAReason = [
        Place(name: "signedOut", signedIn: false),
        Place(name: "offSignedOut", on: false, agreed: false, signedIn: false),
        Place(name: "revoked", revoked: true),
        Place(name: "bedrockSignedOut", provider: .bedrock, on: false, agreed: false, signedIn: false),
        Place(name: "cliSignedOut", provider: .bedrock, on: false, agreed: false, signedIn: false, cli: true),
        Place(name: "notAgreed", agreed: false),
        Place(name: "bedrockNotAgreed", provider: .bedrock, agreed: false),
        Place(name: "usedUp", usedUp: true),
    ]
    static let switched = [
        Place(name: "on"), Place(name: "bedrockOn", provider: .bedrock), Place(name: "cliOn", provider: .bedrock, cli: true),
        Place(name: "appleOn", provider: .apple), Place(name: "usedUp", usedUp: true),
    ]

    static func pressables(_ shown: Shown) -> [String] {
        let labels = Shown.nodes(shown.window).compactMap { node -> String? in
            guard let role = Shown.ax(node, "accessibilityRole") as? String, pressable.contains(where: { $0.rawValue == role }) else { return nil }
            return Shown.words(node).first ?? "no name"
        }
        return Set(labels).sorted()
    }

    static func use(_ key: String, _ place: Place, _ act: (Shown) -> Bool) {
        let model = SignInChild.begin(place), signIns = SignInPage.opened
        var went = 0
        let block = Shown(AutocompleteBlock(model: model) { went += 1 }, size)
        let before = SignInChild.file
        emit("\(key).before", block.state)
        emit("\(key).used", "\(act(block))")
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        emit("\(key).went", "\(went)")
        emit("\(key).signIns", "\(SignInPage.opened - signIns) \(model.accountBusy)")
        emit("\(key).untouched", "\(SignInChild.file == before)")
        emit("\(key).saved", "\(SignInChild.saved.autocomplete) \(SignInChild.saved.cloudAutocompleteAllowed)")
        block.close()
        let again = Shown(AutocompleteBlock(model: model) {}, size)
        emit("\(key).again", again.state)
        again.close()
    }

    static func reasons(_ place: Place) {
        let key = "block.\(place.name)"
        let model = SignInChild.begin(place), block = Shown(AutocompleteBlock(model: model) {}, size)
        let found = pressables(block)
        emit("\(key).pressables", found.joined(separator: "\u{1E}"))
        emit("\(key).switches", "\(block.window.contentView.map(PlacesChild.views)?.filter { $0 is NSSwitch }.count ?? 0)")
        emit("\(key).page", PlacesChild.page(model).joined(separator: "\u{1E}"))
        block.close()
        for label in found where label != help { use("\(key).press.\(label)", place) { $0.press(label) } }
        use("\(key).switch", place) { $0.clickSwitch() }
    }

    static func typing(_ label: String) {
        let place = Place(name: "", on: false, agreed: false, signedIn: false)
        let kept = SignInChild.begin(place)
        defer { withExtendedLifetime(kept) {} }
        let model = SettingsModel(configURL: Config.defaultURL, persists: false)
        PlacesChild.pump(5) { model.autocompleteState.reason == .signIn }
        let settings = Shown(SettingsView(model: model, page: .common, assistant: AssistantModel()), NSSize(width: 900, height: 1400))
        func onItsPage() -> Bool { !settings.buttons(SignInChild.settingsWord).isEmpty && settings.buttons(more).isEmpty }
        let (signIns, before) = (SignInPage.opened, SignInChild.file)
        emit("typing.\(label).before", "\(onItsPage())")
        emit("typing.\(label).pressed", "\(settings.press(label))")
        PlacesChild.pump(5) { onItsPage() }
        emit("typing.\(label).after", "\(onItsPage())")
        emit("typing.\(label).signIns", "\(SignInPage.opened - signIns)")
        emit("typing.\(label).untouched", "\(SignInChild.file == before)")
        settings.close()
    }

    static func run() {
        DoctorSession.probe = { _ in Doctor.Facts() }
        for place in withAReason { reasons(place) }
        for place in switched { use("blockOff.\(place.name)", place) { $0.clickSwitch() } }
        for place in switched where !place.usedUp {
            let off = Place(name: "", provider: place.provider, on: false, agreed: false, cli: place.cli)
            use("blockOn.\(place.name)", off) { $0.clickSwitch() }
        }
        for label in ["Sign In", more] { typing(label) }
    }
}

"""#
}
