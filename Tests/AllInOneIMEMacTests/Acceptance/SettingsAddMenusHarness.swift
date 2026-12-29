enum SettingsAddMenusHarness {
    static let swift = #"""

extension NamesChild {
    static func said(_ node: NSObject, _ key: String) -> String? {
        let value = ax(node, key)
        return (value as? String ?? (value as? NSAttributedString)?.string).flatMap { $0.isEmpty ? nil : $0 }
    }

    static func menus(_ window: NSWindow) -> [String] {
        nodes([window]).filter { role($0) == .menuButton }.map { menu in
            let name = said(menu, "accessibilityLabel") ?? said(menu, "accessibilityTitle") ?? "", on = ax(menu, "isAccessibilityEnabled") as? Bool
            return [name, said(menu, "accessibilityHelp") ?? "", on == false ? "off" : "on", said(menu, "accessibilityIdentifier") ?? ""]
                .joined(separator: "\u{1F}")
        }
    }

    static func menus(_ place: String, on page: SettingsPage, _ change: (inout Config) -> Void = { _ in }) {
        let window = window(SettingsView(model: model(change), page: page, assistant: AssistantModel()))
        _ = settled(window)
        inOrder("menus.\(place)", menus(window))
        close(window)
    }

    static func addMenus() {
        for (place, count, code) in [("four", 4, true), ("five", 5, true), ("five.noCode", 5, false)] {
            menus(place, on: .inputs) { config in
                config.setOrder(Array(Language.allCases.prefix(count)))
                config.codingLanguage = code ? "swift" : nil
            }
        }
        for (place, count) in [("into.four", 4), ("into.five", 5)] {
            menus(place, on: .aiCommands) { config in
                config.setOrder(["en", "ja", "ko", "fr", "de"].prefix(count).map { OutputLanguage($0) })
            }
        }
        let spoken = language
        for other in UIText.shipped where ["zh", "ja", "ko"].contains(other.prefix(2)) == (spoken == "zh-Hans") {
            language = other
            speak(other)
            menus("inputs", on: .inputs)
            menus("aiCommands", on: .aiCommands)
        }
        language = spoken
        speak(spoken)
    }
}

"""#
}
