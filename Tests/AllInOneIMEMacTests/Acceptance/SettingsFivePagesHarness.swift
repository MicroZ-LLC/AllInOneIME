enum SettingsFivePagesHarness {
    static let swift = #"""

extension NamesChild {
    static func atDefaults(_ change: (inout Config) -> Void = { _ in }) -> SettingsModel {
        model { config in
            config.appProfiles = [:]
            change(&config)
        }
    }

    static func hiddenAtDefault() {
        let hidden: [(spot: SettingsSpot, page: SettingsPage, change: (inout Config) -> Void)] = [
            (.textReplacements, .language, { $0.textReplacements = false }),
            (.suggestionsInsert, .scripts, { $0.suggestionsInsert = .title }),
            (.appInserts, .scripts, { config in
                var profile = AppProfile()
                profile.insertChoice = .insert(.title)
                config.appProfiles["com.example.editor"] = profile
            }),
        ]
        let chinese = Input.language(.chinese)
        for (spot, page, change) in hidden {
            for state in ["default", "searched", "changed"] {
                let model = state == "changed" ? atDefaults(change) : atDefaults()
                if state == "searched" { model.point(at: spot, search: spot.title) }
                show("hidden.\(spot.rawValue).\(state)", SettingsView(model: model, page: page, inputTab: chinese, assistant: AssistantModel()))
            }
        }
        show("defaults.advanced", SettingsView(model: atDefaults(), page: .advanced, assistant: AssistantModel()))
    }

    static func press(_ start: String, in window: NSWindow, then place: String) {
        let before = settled(window)
        let buttons = nodes([window]).filter { node in role(node) == .button && words(node).contains { $0.hasPrefix(start) } }
        guard let pressed = buttons.first else { return tell(place, ["no button: " + start]) }
        _ = pressed.perform(NSSelectorFromString("accessibilityPerformPress"))
        tell(place, settled(window, after: before))
    }

    static func walk() {
        let model = atDefaults(), back = language == "en" ? "Back to " : "返回", colon = language == "en" ? ": " : "："
        let common = window(SettingsView(model: model, page: .common, assistant: AssistantModel()), visible: true)
        press(InputLinkRow.title(.language(.chinese), model.config) + colon, in: common, then: "walk.chinese")
        press((language == "en" ? "Dictionaries" : "词库") + colon, in: common, then: "walk.words")
        press(back, in: common, then: "walk.words.back")
        press(back, in: common, then: "walk.chinese.back")
        close(common)
        let general = window(SettingsView(model: atDefaults(), page: .general, assistant: AssistantModel()), visible: true)
        press(language == "en" ? "This Week" : "本周", in: general, then: "walk.week")
        press(back, in: general, then: "walk.week.back")
        close(general)
        for page in SettingsPage.allCases where page.parent != nil && ![.language, .words, .week].contains(page) {
            let nested = window(SettingsView(model: atDefaults(), page: page, assistant: AssistantModel()), visible: true)
            tell("walk.\(page.rawValue)", settled(nested))
            press(back, in: nested, then: "walk.\(page.rawValue).back")
            close(nested)
        }
    }
}

"""#
}
