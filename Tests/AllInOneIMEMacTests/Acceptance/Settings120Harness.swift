enum Settings120Harness {
    static let swift = #"""

MainActor.assumeIsolated {
    let home = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? ""
    guard !home.isEmpty, Config.defaultURL.standardizedFileURL.path.hasPrefix(URL(fileURLWithPath: home).standardizedFileURL.path) else {
        print("FAIL the config file isn't in the test's home: \(Config.defaultURL.path)")
        exit(3)
    }
    let named = ["common", "ai", "commands", "privacy", "general", "inputs", "candidates", "autocomplete", "voice", "clipboard", "language", "words",
                 "connection", "aiCommands", "agent", "notes", "scripts", "updates", "week", "advanced", "about"]
    let gone = ["more", "inputAndKeys", "suggestions", "interface", "input"]
    let pages = named.compactMap { SettingsPage(rawValue: $0) }
    let places = SettingsPage.allCases
    @MainActor func shown(_ spot: SettingsSpot, _ config: Config) -> Bool { spot.isShown(config) && !spot.isTucked(config) }
    for argument in arguments {
        let parts = argument.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3 else {
            print("FAIL usage: VARIANT<tab>INTERFACE<tab>QUERY, not \(argument)")
            exit(2)
        }
        let (variant, interface, query) = (parts[0], parts[1], parts[2])
        var config = Config.default
        config.setOrder([Language.chinese, .english])
        config.ai = .provider(.hosted)
        switch variant {
        case "fresh": break
        case "englishOnly": config.setOrder([Language.english])
        case "selectionOff": config.useSelection = false
        case "previous": config.appProfiles["com.example.editor"] = AppProfile(typeOut: true)
        case "cli": config.ai = .cli(.claude)
        case "keyed": config.ai = .provider(.anthropic)
        case "bedrock": config.ai = .provider(.bedrock)
        case "jargon": config.jargonFile = "~/team-jargon.txt"
        case "improveOn": config.improveTranslates = true
        case "replacementsOff": config.textReplacements = false
        case "englishReplacementsOff":
            config.setOrder([Language.english])
            config.textReplacements = false
        default:
            print("FAIL no variant \(variant)")
            exit(2)
        }
        config.uiLanguage = interface
        UIText.choice = interface
        switch query {
        case "facts":
            print("FIRST\t\(SettingsView.firstPage.rawValue)")
            print("SIDEBAR\t\(SettingsPage.sidebar.map(\.rawValue).joined(separator: ","))")
            print("PAGES\t\(SettingsPage.allCases.map(\.rawValue).joined(separator: ","))")
            for name in named + gone {
                print("CASE\t\(name)\t\(SettingsPage(rawValue: name) == nil ? 0 : 1)")
            }
            for page in pages {
                print("PARENT\t\(page.rawValue)\t\(page.parent?.rawValue ?? "none")")
            }
            print("SPOTS\t\(SettingsSpot.allCases.map(\.rawValue).joined(separator: ","))")
            for spot in SettingsSpot.allCases {
                print("SPOT\t\(spot.rawValue)\t\(spot.page.rawValue)")
                print("PLACES\t\(spot.rawValue)\t\(places.filter { $0.spots.contains(spot) }.map(\.rawValue).joined(separator: ","))")
            }
            for area in Doctor.Area.allCases {
                print("AREA\t\(area.rawValue)\t\(SettingsPage.of(area).rawValue)")
            }
        case "counts":
            for page in pages {
                print("COUNT\t\(variant)\t\(page.rawValue)\t\(page.spots.filter { shown($0, config) }.count)")
            }
            print("SHOWN\t\(variant)\t\(SettingsSpot.allCases.filter { shown($0, config) }.map(\.rawValue).joined(separator: ","))")
        case "titles":
            for page in pages {
                print("TITLE\t\(interface)\t\(page.rawValue)\t\(page.title)")
            }
        default:
            let typed: String
            if query.hasPrefix("title:") {
                guard let spot = SettingsSpot(rawValue: String(query.dropFirst("title:".count))) else {
                    print("FAIL no row \(query)")
                    exit(2)
                }
                typed = spot.title
            } else {
                typed = query
            }
            let found = SettingsSpot.search(typed, trigger: config.commandTrigger, config: config)
            print("FOUND\t\(variant)\t\(interface)\t\(query)\t\(found.map { $0.rawValue + ":" + $0.page.rawValue }.joined(separator: ","))")
        }
    }
    fflush(stdout)
}
exit(0)
"""#
}
