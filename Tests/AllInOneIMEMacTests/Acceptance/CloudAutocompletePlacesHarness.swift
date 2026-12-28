enum CloudAutocompletePlacesHarness {
    static let swift = places + start

    static let places = #"""

struct Place {
    var name: String
    var provider = Provider.hosted
    var on = true, agreed = true, signedIn = true, cli = false, usedUp = false
    var messages = true, revoked = false

    var cloud: Autocomplete.CloudState { Autocomplete.CloudState(signedOut: revoked, usedUp: usedUp) }
}

@MainActor
enum PlacesChild {
    static let mac = "test-mac-one"
    static let account = #"{"email":"a@example.org","freeLimit":20,"freeRemaining":3,"credits":0,"plan":"free"}"#

    static let places: [Place] = [
        Place(name: "signedOut", signedIn: false),
        Place(name: "offSignedOut", on: false, agreed: false, signedIn: false),
        Place(name: "notAgreed", agreed: false),
        Place(name: "on"),
        Place(name: "off", on: false, agreed: false),
        Place(name: "onWithoutMessages", messages: false),
        Place(name: "usedUp", usedUp: true),
        Place(name: "cliSignedOut", provider: .bedrock, signedIn: false, cli: true),
        Place(name: "cliNotAgreed", provider: .bedrock, agreed: false, cli: true),
        Place(name: "cliOn", provider: .bedrock, cli: true),
        Place(name: "bedrockSignedOut", provider: .bedrock, on: false, agreed: false, signedIn: false),
        Place(name: "bedrockNotAgreed", provider: .bedrock, agreed: false),
        Place(name: "bedrockOn", provider: .bedrock),
        Place(name: "ownSignedOut", provider: .anthropic, signedIn: false),
        Place(name: "appleSignedOut", provider: .apple, signedIn: false),
        Place(name: "appleNotAgreed", provider: .apple, agreed: false),
        Place(name: "appleOn", provider: .apple),
    ]

    static var written = 0

    static func write(_ place: Place, _ language: String) -> Config {
        var config = Config.default
        config.uiLanguage = InterfaceLanguage.setting(for: language)
        config.provider = place.provider
        config.anthropic.model = "claude-haiku-5-5"
        config.agentPageContext = place.messages
        config.redaction.enabled = false
        config.checkForUpdates = false
        config.maxTokens = 3000 + written
        if place.cli { config.ai = .cli(.claude) }
        config.turnAutocomplete(place.on)
        if place.on, !place.agreed { config.cloudAutocompleteMac = nil }
        do {
            try FileManager.default.createDirectory(at: Config.defaultURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(config).write(to: Config.defaultURL)
            written += 1
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_700_000_000 + Double(written))],
                                                  ofItemAtPath: Config.defaultURL.path)
        } catch { stop("no config: \(error)") }
        guard LiveConfig.current.maxTokens == config.maxTokens else { stop("the config wasn't read again") }
        return config
    }

    static func sign(in signedIn: Bool) {
        do {
            if signedIn { try APIKeys.save("test-session-not-a-real-one", for: .hosted) } else { try APIKeys.remove(.hosted) }
        } catch { stop("no keychain of the test's own: \(error)") }
        AutocompleteSwitch.store.cloudAccountChanged()
    }

    static func pump(_ seconds: TimeInterval, until done: () -> Bool) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end, !done() { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
    }

    static func texts(_ value: Any, _ depth: Int = 0) -> [String] {
        func strings(_ value: Any, _ depth: Int) -> [String] {
            if let text = value as? String { return [text] }
            let mirror = Mirror(reflecting: value)
            guard depth < 30, mirror.displayStyle != .class else { return [] }
            return mirror.children.flatMap { strings($0.value, depth + 1) }
        }
        if let text = value as? Text { return [strings(text, 0).joined()] }
        if let note = value as? BlockNote { return [note.text] }
        if let row = value as? AIChosenRow { return texts(row.body, depth + 1) }
        if let row = value as? SettingsLinkRow { return texts(row.body, depth + 1) }
        if let block = value as? AutocompleteBlock { return texts(block.body, depth + 1) }
        if let rows = value as? AISessionRows { return texts(rows.body, depth + 1) }
        if let servers = value as? MCPServersSection { return texts(servers.body, depth + 1) }
        if let row = value as? RestoreDefaultRow { return texts(row.body, depth + 1) }
        if let picker = value as? AWSProfilePicker { return texts(picker.body, depth + 1) }
        if let status = value as? AWSProfileStatusRow { return texts(status.body, depth + 1) }
        if let key = value as? KeyRowContent { return texts(key.body, depth + 1) }
        if let field = value as? BlockField { return texts(field.body, depth + 1) }
        if let title = value as? SectionTitle { return texts(title.body, depth + 1) }
        let mirror = Mirror(reflecting: value)
        guard depth < 80, mirror.displayStyle != .class else { return [] }
        return mirror.children.flatMap { texts($0.value, depth + 1) }
    }

    static func views(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(views) }

    static func block(_ model: SettingsModel) -> AutocompleteBlock {
        AutocompleteBlock(model: model) {}
    }

    static func page(_ model: SettingsModel) -> [String] { texts(SettingsView(model: model, page: .autocomplete).autocompleteSection) }

    static func toggle(_ view: some View) -> String {
        let host = NSHostingView(rootView: view.frame(width: 600, height: 400))
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 600, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        defer { window.close() }
        for case let control as NSControl in views(host) {
            if let toggle = control as? NSSwitch { return "\(toggle.state == .on) \(toggle.isEnabled)" }
        }
        return "no switch"
    }

    static func model(_ place: Place) -> SettingsModel {
        let model = SettingsModel(configURL: Config.defaultURL, persists: false)
        if place.signedIn {
            guard let account = try? JSONDecoder().decode(HostedAccount.self, from: Data(account.utf8)) else { stop("no account") }
            model.account = account
        }
        return model
    }

    static func tell(_ place: Place, _ language: String, _ controller: AllInOneIMEInputController) {
        let key = "\(language).\(place.name)"
        sign(in: place.signedIn)
        AutocompleteSwitch.cloudState = { place.cloud }
        let config = write(place, language), model = model(place)
        let expected = Autocomplete.switchState(config, signedIn: place.signedIn, cloud: place.cloud)
        func shown() -> AutocompleteSwitch.Shown { AutocompleteSwitch.shown(LiveConfig.current) }
        pump(8) { shown().available && shown().reason == expected.reason && shown().on == expected.on }
        emit("\(key).expected", "\(expected.on) \(expected.available)")
        emit("\(key).shown", "\(shown().on) \(shown().available)")
        let menu = controller.addingAutocomplete(to: NSMenu()).items
        emit("\(key).menuSwitch", "\(menu.first?.state == .on) \(menu.first?.isEnabled == true)")
        emit("\(key).menuLines", menu.dropFirst().map { "\($0.isEnabled) \($0.title)" }.joined(separator: "\u{1E}"))
        emit("\(key).menuTips", menu.dropFirst().compactMap(\.toolTip).joined(separator: "\u{1E}"))
        let panel = FloatingPanel(sources: .live)
        panel.setAutocomplete(nil)
        emit("\(key).cardSwitch", "\(panel.autocomplete) \(panel.autocompleteAvailable)")
        emit("\(key).card", texts(AutocompleteWidget(panel: panel).body).joined(separator: "\u{1E}"))
        let section = SettingsView(model: model, page: .autocomplete).autocompleteSection
        emit("\(key).blockSwitch", toggle(block(model)))
        emit("\(key).block", texts(block(model).body).joined(separator: "\u{1E}"))
        emit("\(key).pageSwitch", toggle(Form { section }.formStyle(.grouped)))
        emit("\(key).page", texts(section).joined(separator: "\u{1E}"))
        emit("\(key).ai", texts(SettingsView(model: model, page: .ai).pageContent).joined(separator: "\u{1E}"))
        emit("\(key).connection", texts(SettingsView(model: model, page: .connection).pageContent).joined(separator: "\u{1E}"))
        emit("\(key).privacy", texts(PrivacySection(model: model).body).joined(separator: "\u{1E}"))
    }

    static func consent(_ name: String, _ place: Place, _ act: () -> Void) {
        sign(in: place.signedIn)
        AutocompleteSwitch.cloudState = { Autocomplete.CloudState() }
        let config = write(place, "en")
        let expected = Autocomplete.switchState(config, signedIn: place.signedIn)
        pump(8) { AutocompleteSwitch.shown(LiveConfig.current).available && AutocompleteSwitch.shown(LiveConfig.current).reason == expected.reason }
        act()
        guard let after = try? Config.load(from: Config.defaultURL) else { stop("no config after \(name)") }
        emit("consent.\(name)", "\(after.autocomplete) \(after.cloudAutocompleteAllowed)")
    }

    static func run() {
        guard let controller = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else { stop("no input controller") }
        SettingsModel.looksUpKeys = false
        AutocompleteSwitch.foundAnother = {}
        AutocompleteSwitch.openSignIn = {}
        emit("machine", "\(Platform.current.machineID != nil && Platform.current.machineID == MachineIdentity.syncID())")
        Platform.current.machineID = mac
        Platform.current.secrets = .inMemory()
        for language in ["en", "zh-Hans"] {
            speak(language)
            for place in places { tell(place, language, controller) }
        }
        speak("en")
        let (notAgreed, on, off) = (Place(name: "", agreed: false), Place(name: ""), Place(name: "", on: false, agreed: false))
        let offSignedOut = Place(name: "", on: false, agreed: false, signedIn: false)
        let live = FloatingPanel(sources: .live)
        consent("menuNotAgreed", notAgreed) { controller.toggleAutocomplete(nil) }
        consent("menuOff", off) { controller.toggleAutocomplete(nil) }
        consent("menuOn", on) { controller.toggleAutocomplete(nil) }
        consent("menuSignedOut", offSignedOut) { controller.toggleAutocomplete(nil) }
        consent("cardNotAgreed", notAgreed) { live.setAutocomplete(true) }
        consent("cardOn", on) { live.setAutocomplete(false) }
        consent("cardSignedOut", offSignedOut) { live.setAutocomplete(true) }
        for (name, place) in [("settingsNotAgreed", notAgreed), ("settingsOff", off)] {
            _ = write(place, "en")
            let model = model(place)
            model.setAutocomplete(true)
            emit("consent.\(name)", "\(model.config.autocomplete) \(model.config.cloudAutocompleteAllowed)")
        }
        for (name, agreed) in [("Agreed", true), ("NotAgreed", false)] {
            for (choice, ai) in [("Cloud", AIChoice.provider(.hosted)), ("Bedrock", .provider(.bedrock)), ("CLI", .cli(.claude))] {
                let place = Place(name: "", provider: .anthropic, agreed: agreed)
                _ = write(place, "en")
                let changed = model(place)
                changed.choose(ai)
                emit("consent.aiChanged\(choice)\(name)", "\(changed.config.autocomplete) \(changed.config.cloudAutocompleteAllowed)")
            }
        }
    }
}

"""#

    static let start = #"""

MainActor.assumeIsolated {
    NSApplication.shared.setActivationPolicy(.accessory)
    PlacesChild.run()
}
fflush(stdout)
_exit(0)

"""#
}
