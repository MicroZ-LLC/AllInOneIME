import Foundation
import Testing

struct CommandNamesSourceAcceptanceTests {
    static let folder = MagicKeyNamed.repository.appendingPathComponent("Sources/AllInOneIME")

    static let search = ["SettingsSearchResult.swift": ["SettingsSpot.search(query, trigger: config.commandTrigger, config: config)",
                                                        "let trigger = config.commandTrigger"]]

    static let cardAndRecorder = [
        "SettingsSearch.swift": ["MagicKeyText.cardLine(chord: UIText.magicChord, trigger: UIText.commandTrigger, language: UIText.language)"],
        "MagicKeyCard.swift": ["private var trigger: String { model.config.commandTrigger }", "model.config.commandTrigger = String(word.dropFirst(4))"],
        "MagicKeyDialog.swift": ["guard character != settings.config.commandTrigger || !settings.config.commandTriggerOn else"],
        "MagicKeyRecorderField.swift": ["MagicKeyNames.spoken(settings.config.commandTrigger)", "KeyCap(symbol: settings.config.commandTrigger,"],
    ]

    static let pictures = ["MagicKeyImages.swift": ["model.config.commandTrigger = \"~\""]]

    static let handsItOnWithTheCombination = [
        "SettingsWindow.swift": ["(UIText.commandTrigger, UIText.magicChord) = (model.config.commandTrigger, model.config.magicChord)",
                                 ".onChange(of: model.config.commandTrigger) {",
                                 "Self.actionKeyNote(model.config.actionKey, trigger: model.config.commandTrigger)"],
        "ExtensionSourceCommands.swift": ["(UIText.commandTrigger, UIText.magicChord) = (config.commandTrigger, config.magicChord)"],
        "ClaudeSessionSettings.swift": ["(UIText.commandTrigger, UIText.magicChord) = (config.commandTrigger, config.magicChord)"],
        "CommandListSwitch.swift": ["let trigger = model.config.commandTrigger"],
        "InputController+Composing.swift": ["!composer.commandTrigger.isEmpty", "composer.draft.hasPrefix(composer.commandTrigger)"],
    ]

    static let whenAPageIsNew = ["SettingsPages.swift": ["let key = model.config.magicChord.map { \"\\($0)\" } ?? model.config.commandTrigger"]]

    static let onlyWithoutACombination = [
        "SettingsWindow.swift": [".replacingOccurrences(of: \"@\", with: model.config.commandTrigger)",
                                 ".replacingOccurrences(of: \"@\", with: config.commandTrigger)"],
    ]

    static let menuBarPanelsOwnName = [
        "FloatingPanel.swift": ["var commandTrigger: @MainActor () -> String = { LiveConfig.current.commandPrefix }",
                                "@Published private(set) var commandTrigger = \"@\"", "commandTrigger = sources.commandTrigger()"],
        "PanelWidgetLists.swift": ["trigger: panel.commandTrigger)"],
    ]

    static let allowed = [search, cardAndRecorder, pictures, handsItOnWithTheCombination, whenAPageIsNew, onlyWithoutACombination, menuBarPanelsOwnName]
        .reduce(into: [String: [String]]()) { $0.merge($1, uniquingKeysWith: +) }

    static func lines() throws -> [(file: String, line: String)] {
        try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && !$0.lastPathComponent.hasSuffix("SelfTest.swift") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .flatMap { url in
                try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map { (url.lastPathComponent, $0.trimmingCharacters(in: .whitespaces)) }
            }
    }

    @Test func noFileOfTheAppPutsTheCharacterInFrontOfAName() throws {
        let uses = try Self.lines().filter { SettingsNames.matches($0.line, "\\bcommandTrigger\\b") }
        #expect(uses.count >= 20, "the premise: the uses are found: \(uses.count)")
        for (file, line) in uses {
            let rest = (Self.allowed[file] ?? []).reduce(line) { $0.replacingOccurrences(of: $1, with: "") }
            #expect(!SettingsNames.matches(rest, "\\bcommandTrigger\\b"),
                    "\(file): \(line)\na command is named with commandPrefix, a text about the magic key with triggered(_:)")
        }
    }

    @Test func aFileThatReadsTheCharacterDoesNotJoinItToAName() throws {
        let readers = ["CommandListSwitch.swift", "MagicKeyCard.swift"]
        let code = try Self.lines().filter { readers.contains($0.file) }
        #expect(Set(code.map(\.file)) == Set(readers))
        for (file, line) in code {
            #expect(!SettingsNames.matches(line, "\\btrigger\\s*\\+|\\+\\s*trigger\\b|\\\\\\(trigger\\)"), "\(file): \(line)")
        }
    }
}
