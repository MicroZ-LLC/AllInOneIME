enum OnDeviceModelUntouchedChild {
    static let ways = #"""

    extension P2 {
        final class CountingModel: AppleGuidedBackend, @unchecked Sendable {
            private let lock = NSLock()
            private var members: [String] = []
            private let state: AppleModelAvailability
            var touched: [String] { lock.withLock { members } }

            init(_ state: AppleModelAvailability = .available) { self.state = state }

            private func touch(_ member: String) { lock.withLock { members.append(member) } }

            var availability: AppleModelAvailability {
                touch("availability")
                return state
            }

            var contextSize: Int {
                touch("contextSize")
                return 4096
            }

            var supportedLanguages: Set<String> {
                touch("supportedLanguages")
                return ["en", "zh"]
            }

            func prewarm() { touch("prewarm") }

            func respond(to request: AppleModelRequest) -> AsyncThrowingStream<AppleModelSnapshot, Error> {
                touch("respond")
                return AsyncThrowingStream { $0.finish() }
            }

            func respond(to request: AppleModelRequest, schema: GuidedSchema, tools: [GuidedTool]) async throws -> String {
                touch("respondGuided")
                return "{}"
            }
        }

        static func countingModel(_ state: AppleModelAvailability = .available) -> CountingModel {
            let model = CountingModel(state)
            Platform.current.onDeviceModel = model
            _ = NSApplication.shared
            UIText.choice = "en"
            return model
        }

        static func onDeviceConfig(autocomplete: Bool) -> Config {
            var config = Config.default
            config.uiLanguage = "en"
            config.setOrder([Language.english])
            config.provider = .apple
            config.autocomplete = autocomplete
            config.checkForUpdates = false
            return config
        }

        static func tell(_ model: CountingModel) {
            say("touches", model.touched.count)
            say("members", model.touched.joined(separator: ","))
        }

        static func tell(_ shown: AutocompleteSwitch.Shown) {
            say("on", shown.on)
            say("available", shown.available)
            say("model", shown.model ?? "none")
        }

        static func onDeviceSwitchShownOff() {
            let model = countingModel()
            let config = onDeviceConfig(autocomplete: false)
            write(config, to: home.appendingPathComponent("on-device-config.json"))
            let shown = AutocompleteSwitch.shown(config)
            pump(0.5)
            tell(shown)
            tell(model)
        }

        static func onDeviceLookUpOff() {
            let model = countingModel()
            var config = cli(.openai, autocomplete: false)
            config.checkForUpdates = false
            write(config, to: home.appendingPathComponent("on-device-config.json"))
            var answers = 0
            AutocompleteSwitch.foundAnother = { answers += 1 }
            AutocompleteSwitch.lookUp(config)
            pump(3) { answers > 0 }
            _ = AutocompleteSwitch.shown(config)
            pump(1)
            tell(model)
        }

        static func onDeviceMenuInANoAIApp() {
            let model = countingModel()
            var config = onDeviceConfig(autocomplete: true)
            config.appProfiles["com.example.noai"] = AppProfile(noAI: true)
            write(config, to: home.appendingPathComponent("on-device-config.json"))
            LearnedShared.store = LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
            guard let made = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else {
                print("FAIL no input controller")
                exit(3)
            }
            controller = made
            controller.services.secureInputActive = { false }
            let field = P2Field()
            field.app = "com.example.noai"
            controller.clientOverride = field
            controller.activateServer(field)
            pump(0.5)
            say("app", controller.activeApp ?? "none")
            say("noAI", !LiveConfig.current.allowsAI(in: controller.activeApp))
            say("atActivate", model.touched.joined(separator: ","))
            let menu = controller.menu()
            pump(1)
            say("menu", menu?.items.map(\.title).joined(separator: "|") ?? "none")
            tell(model)
        }

        static func onDeviceSwitchShownOn(_ state: AppleModelAvailability) {
            let model = countingModel(state)
            let config = onDeviceConfig(autocomplete: true)
            write(config, to: home.appendingPathComponent("on-device-config.json"))
            let shown = AutocompleteSwitch.shown(config)
            pump(0.5)
            tell(shown)
            tell(model)
        }

        static func onDeviceSwitchShownForACloudProvider() {
            let model = countingModel()
            var config = onDeviceConfig(autocomplete: true)
            config.provider = .bedrock
            write(config, to: home.appendingPathComponent("on-device-config.json"))
            let shown = AutocompleteSwitch.shown(config)
            pump(0.5)
            tell(shown)
            tell(model)
        }

        static func onDeviceUntouched(_ way: String) -> Bool {
            switch way {
            case "on-device-switch-off": onDeviceSwitchShownOff()
            case "on-device-look-up-off": onDeviceLookUpOff()
            case "on-device-menu-no-ai": onDeviceMenuInANoAIApp()
            case "on-device-switch-on": onDeviceSwitchShownOn(.available)
            case "on-device-switch-on-unavailable": onDeviceSwitchShownOn(.appleIntelligenceNotEnabled)
            case "on-device-switch-cloud": onDeviceSwitchShownForACloudProvider()
            default: return false
            }
            return true
        }
    }
    """#
}
