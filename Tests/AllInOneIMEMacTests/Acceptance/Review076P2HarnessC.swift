extension Review076P2Harness {
    static let swiftC = #"""
        // MARK: Items 23 and 24

        /// A CLI chosen as the AI, `provider` its fast fallback.
        static func cli(_ provider: Provider, autocomplete: Bool = true) -> Config {
            var config = Config.default
            config.uiLanguage = "en"
            config.provider = provider
            config.ai = .cli(.claude)
            config.autocomplete = autocomplete
            return config
        }

        static func useKeys() {
            APIKeys.keychain = keys.store
            Platform.current.onDeviceModel = P2AppleModel()
            _ = NSApplication.shared
            (GhostOverlay.invisible, CandidatePanel.invisible) = (true, true)
            KeyGuard.shared.disabled = true
        }

        /// Item 23: a CLI chosen, autocomplete off, a key in the keychain for the fast fallback: launch, then the input
        /// menu asked for. The keys read (not their attributes) are counted.
        static func menuOff(launch: Bool) {
            useKeys()
            keys.keep(.openai, host: "api.openai.com")
            keys.keep(.hosted, host: HostedService.host ?? "")
            let url = home.appendingPathComponent("off-config.json")
            write(cli(.openai, autocomplete: false), to: url)
            keys.forgetReads()
            if launch {
                LaunchWarmUp.run()
                pump(1.5)
            }
            say("readsAtLaunch", keys.keyReads.joined(separator: ","))
            guard let made = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else {
                print("FAIL no input controller")
                exit(3)
            }
            controller = made
            controller.clientOverride = FakeTextClient()
            let menu = controller.addingAutocomplete(to: NSMenu())
            pump(1.5)
            say("readsAtMenu", keys.keyReads.joined(separator: ","))
            say("menu", menu.items.map(\.title).joined(separator: "|"))
        }

        /// Item 24: a key saved for api.openai.com, the base URL now another host's (a relay): what Settings shows of
        /// it (`SettingsModel.keyState`, `fastConfig`) and where a request goes (`Converter.fastConfig`).
        static func boundKey() {
            useKeys()
            SettingsModel.looksUpKeys = true
            keys.keep(.openai, host: "api.openai.com")
            var config = cli(.openai)
            config.openai.baseURL = "https://relay.example.com/v1"
            let url = home.appendingPathComponent("bound-config.json")
            write(config, to: url)
            let model = SettingsModel(configURL: url, persists: true)
            model.refreshKeys()
            let looked = pump(8) { model.keyState(.openai) != .loading }
            say("looked", looked)
            say("settingsKeySet", model.keyState(.openai).isSet)
            say("settingsReady", model.aiFacts.isReady(.openai, config: model.config))
            say("settingsFast", model.fastConfig?.provider.rawValue ?? "none")
            say("routeFast", sharedConverter.fastConfig(model.config)?.provider.rawValue ?? "none")
            var refused = "none"
            do { _ = try APIKeys.load(.openai, for: "relay.example.com") } catch { refused = String(describing: error) }
            say("requestRefused", refused)
            // The same key with the base URL it was saved for: set and ready everywhere (the control).
            config.openai.baseURL = nil
            write(config, to: url)
            model.reloadIfChanged()
            say("controlSettingsFast", model.fastConfig?.provider.rawValue ?? "none")
            say("controlRouteFast", sharedConverter.fastConfig(model.config)?.provider.rawValue ?? "none")
        }

        static func run(_ way: String) {
            let home = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? ""
            guard !home.isEmpty, URL(fileURLWithPath: NSHomeDirectory()).standardizedFileURL.path
                .hasPrefix(URL(fileURLWithPath: home).standardizedFileURL.path) else {
                print("FAIL home outside the test's folder: \(NSHomeDirectory())")
                exit(3)
            }
            APIKeys.keychain = .inMemory()
            (GhostOverlay.invisible, CandidatePanel.invisible) = (true, true)
            KeyGuard.shared.disabled = true  // no key tap, no pointer monitor: the child's keys are its own
            switch way {
            case "leave": _ = NSApplication.shared; leave()
            case "held-control": _ = NSApplication.shared; heldControl()
            case "held-keys": _ = NSApplication.shared; heldKeysReplayed()
            case "words": words()
            case "config-read": configRead()
            case "copy-back-listed": copyBack(marker: .copyingBack([Provider.openai.rawValue]))
            case "copy-back-done": copyBack(marker: .done)
            case "terminal-rollback": terminalRollbackTimeout()
            case "menu-off": menuOff(launch: true)
            case "menu-only": menuOff(launch: false)
            case "bound-key": boundKey()
            default:
                print("FAIL unknown way \(way)")
                exit(2)
            }
            fflush(stdout)
            _exit(0)
        }
    }

    MainActor.assumeIsolated { P2.run(arguments.first ?? "") }
    """#
}
