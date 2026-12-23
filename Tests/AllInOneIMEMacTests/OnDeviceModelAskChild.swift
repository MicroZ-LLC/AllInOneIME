enum OnDeviceModelAskChild {
    static let ways = #"""

    protocol SwitchBefore {}

    @MainActor extension SwitchBefore {
        static func mayAsk(_ config: Config) -> Bool { true }
        static func lacksModel(_ config: Config, ask: () -> AppleModelAvailability) -> Bool { false }
    }

    extension AutocompleteSwitch: SwitchBefore {}

    extension P2 {
        static func switchedOnWithACLI(_ state: AppleModelAvailability) {
            _ = countingModel(state)
            var config = cli(.apple, autocomplete: false)
            config.checkForUpdates = false
            write(config, to: home.appendingPathComponent("switched-on-config.json"))
            LearnedShared.store = LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
            guard let made = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else {
                print("FAIL no input controller")
                exit(3)
            }
            controller = made
            controller.services.secureInputActive = { false }
            let field = P2Field()
            controller.clientOverride = field
            controller.activateServer(field)
            var answers = 0
            AutocompleteSwitch.foundAnother = { answers += 1 }
            AutocompleteSwitch.lookUp(config)
            say("lookedUp", pump(8) { answers > 0 })
            say("switched", AutocompleteSwitch.set(true, notify: controller))
            say("notice", controller.panelModel().detail ?? "none")
            say("saved", (try? Config.load())?.autocomplete ?? false)
        }

        static func mayAskIn(app: String, global: Bool, own: Bool?, noAI: Bool) {
            _ = countingModel()
            var config = onDeviceConfig(autocomplete: global)
            if own != nil || noAI {
                config.appProfiles[app] = AppProfile(noAI: noAI ? true : nil, autocomplete: own)
            }
            write(config, to: home.appendingPathComponent("may-ask-config.json"))
            LearnedShared.store = LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
            guard let made = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else {
                print("FAIL no input controller")
                exit(3)
            }
            controller = made
            controller.services.secureInputActive = { false }
            let field = P2Field()
            field.app = app
            controller.clientOverride = field
            controller.activateServer(field)
            pump(0.3)
            say("app", AllInOneIMEInputController.activeController?.activeApp ?? "none")
            say("mayAsk", AutocompleteSwitch.mayAsk(config))
        }

        static func lacksModelWithACLI(_ state: AppleModelAvailability) {
            _ = countingModel(state)
            var config = cli(.apple)
            config.checkForUpdates = false
            write(config, to: home.appendingPathComponent("lacks-model-config.json"))
            var answers = 0
            AutocompleteSwitch.foundAnother = { answers += 1 }
            AutocompleteSwitch.lookUp(config)
            say("lookedUp", pump(8) { answers > 0 })
            var asked = 0
            say("lacks", AutocompleteSwitch.lacksModel(config) {
                asked += 1
                return state
            })
        }

        static func lacksModelWithAnOwnProvider(_ provider: Provider) {
            _ = countingModel(.appleIntelligenceNotEnabled)
            var config = onDeviceConfig(autocomplete: true)
            config.provider = provider
            write(config, to: home.appendingPathComponent("lacks-model-config.json"))
            var asked = 0
            say("lacks", AutocompleteSwitch.lacksModel(config) {
                asked += 1
                return .appleIntelligenceNotEnabled
            })
            pump(0.3)
            say("asked", asked)
        }

        static func onDeviceAsked(_ way: String) -> Bool {
            switch way {
            case "may-ask-own-off": mayAskIn(app: "com.example.off", global: true, own: false, noAI: false)
            case "may-ask-own-on": mayAskIn(app: "com.example.on", global: false, own: true, noAI: false)
            case "may-ask-no-ai": mayAskIn(app: "com.example.noai", global: true, own: true, noAI: true)
            case "may-ask-code-editor": mayAskIn(app: "com.microsoft.VSCode", global: true, own: nil, noAI: false)
            case "may-ask-code-editor-own-on": mayAskIn(app: "com.microsoft.VSCode", global: true, own: true, noAI: false)
            case "may-ask-global-on": mayAskIn(app: "com.example.plain", global: true, own: nil, noAI: false)
            case "may-ask-global-off": mayAskIn(app: "com.example.plain", global: false, own: nil, noAI: false)
            case "lacks-model-cli-available": lacksModelWithACLI(.available)
            case "lacks-model-cli-unavailable": lacksModelWithACLI(.appleIntelligenceNotEnabled)
            case "switched-on-cli-available": switchedOnWithACLI(.available)
            case "switched-on-cli-unavailable": switchedOnWithACLI(.appleIntelligenceNotEnabled)
            case "lacks-model-own-apple": lacksModelWithAnOwnProvider(.apple)
            case "lacks-model-own-cloud": lacksModelWithAnOwnProvider(.bedrock)
            default: return false
            }
            return true
        }
    }
    """#
}
