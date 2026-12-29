import AllInOneIMECore
import SwiftUI

struct CommandActions {
    var add: () -> Void
    var edit: (CustomCommand) -> Void
    var remove: (CustomCommand) -> Void
    var removeRefused: (CustomCommand.Refused) -> AnyView
    var askToRemoveRefused: (CustomCommand.Refused) -> Void
    var settings: (Command) -> (() -> Void)?
    var languages: () -> Void
    var scripts: () -> Void
}

extension SettingsView {
    var commandsPage: some View {
        PluginLibraryPage(model: model, actions: commandActions, banners: commandBanners) { query in
            Form { scriptsSection(matching: query) }.modifier(FormInPage())
        }
    }

    @ViewBuilder var scriptsSections: some View {
        SuggestionsSection(model: model)
        scriptsSection(matching: "")
        ExtensionSourcesSection(model: model, disclosure: $foldersAndSources, folders: AnyView(extensionFolderRows))
    }

    private func scriptsSection(matching query: String) -> some View {
        BlockSection { scriptExtensionRows(matching: query) } header: { CommandsHeader(.scriptExtensions, help: SettingsView.scriptsHelp, shown: model.spot) }
            .disabled(!model.canSave)
    }

    private var commandBanners: AnyView? {
        let hasIssue = assistant.issues.contains { SettingsPage.of($0.element.area) == .commands }
        guard model.loadError != nil || hasIssue || assistant.showsChange else { return nil }
        return AnyView(Form {
            loadErrorSection
            ProblemBanners(assistant: assistant, page: .commands)
            ChangeCard(assistant: assistant)
        }.modifier(FormInPage()))
    }

    private var commandActions: CommandActions {
        CommandActions(add: { commandEdit = CommandEdit(index: nil, command: CustomCommand(name: "", type: .run)) },
                       edit: edit, remove: { commandToDelete = $0 }, removeRefused: { AnyView(removeRefusedButton($0)) },
                       askToRemoveRefused: { refusedToDelete = $0 }, settings: builtinSettings,
                       languages: { open(.aiCommands, SettingsRoute(cameFrom: .builtin(Command.translate.name)), spot: .outputLanguages) },
                       scripts: { leave(to: .scripts) })
    }

    private func edit(_ command: CustomCommand) {
        if command.type == .prompt { return open(.aiCommands, SettingsRoute(aiCommand: command.name, cameFrom: .own(command.name))) }
        let others = model.config.customCommands.filter { $0.type != .prompt }
        commandEdit = CommandEdit(index: others.firstIndex { $0.name == command.name }, command: command)
    }

    private func builtinSettings(_ command: Command) -> (() -> Void)? {
        let from = CommandShelf.Tile.builtin(command.name)
        if let preset = command.preset {
            return { open(.aiCommands, SettingsRoute(aiCommand: AICommandRow.presetPrefix + preset.rawValue, cameFrom: from)) }
        }
        switch command {
        case .question: return { open(.aiCommands, SettingsRoute(cameFrom: from), spot: .questionContinueIn) }
        case .agent: return { open(.agent, SettingsRoute(cameFrom: from)) }
        case .note: return { open(.notes, SettingsRoute(cameFrom: from)) }
        default: return nil
        }
    }
}

struct FormInPage: ViewModifier {
    func body(content: Content) -> some View {
        content.formStyle(BlockStackStyle()).fixedSize(horizontal: false, vertical: true)
    }
}

struct CommandsHeader: View {
    let spot: SettingsSpot
    let help: FeatureHelp
    let shown: SettingsSpot?

    init(_ spot: SettingsSpot, help: FeatureHelp, shown: SettingsSpot?) { (self.spot, self.help, self.shown) = (spot, help, shown) }

    var body: some View {
        HStack(spacing: 2) {
            Text(spot.title).font(.system(size: 14, weight: .medium)).foregroundStyle(.primary).accessibilityAddTraits(.isHeader)
            HelpMark(help: help)
        }
        .settingsRow(spot, shown: shown)
    }
}
