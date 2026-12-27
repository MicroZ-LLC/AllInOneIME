import AllInOneIMECore
import SwiftUI

struct CommandActions {
    var add: () -> Void
    var edit: (CustomCommand) -> Void
    var remove: (CustomCommand) -> Void
    var removeRefused: (CustomCommand.Refused) -> AnyView
    var settings: (Command) -> (() -> Void)?
    var languages: () -> Void
}

extension SettingsView {
    var commandsPage: some View {
        PluginLibraryPage(model: model, actions: commandActions, banners: commandBanners) {
            Form { SuggestionsSection(model: model) }.modifier(FormInPage())
        } extensions: { query in
            VStack(alignment: .leading, spacing: 0) {
                Form {
                    Section { scriptExtensionRows(matching: query) } header: { CommandsHeader(.scriptExtensions, shown: model.spot) }
                        .disabled(!model.canSave)
                }
                .modifier(FormInPage()).id(CommandsBlock.scriptExtensions)
                if query.isEmpty {
                    Form { ExtensionSourcesSection(model: model, disclosure: $foldersAndSources, folders: AnyView(extensionFolderRows)) }
                        .modifier(FormInPage()).id(CommandsBlock.extensionSources)
                }
            }
        }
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
                       edit: edit, remove: { commandToDelete = $0 }, removeRefused: { AnyView(removeRefusedButton($0)) }, settings: builtinSettings,
                       languages: { open(.common, SettingsRoute(), spot: .outputLanguages) })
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
        content.formStyle(.grouped).scrollContentBackground(.hidden).scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, -20)
    }
}

struct CommandsHeader: View {
    let spot: SettingsSpot
    let shown: SettingsSpot?

    init(_ spot: SettingsSpot, shown: SettingsSpot?) { (self.spot, self.shown) = (spot, shown) }

    var body: some View {
        Text(spot.title).font(.headline).foregroundStyle(.primary).padding(.top, 6).accessibilityAddTraits(.isHeader)
            .settingsRow(spot, shown: shown)
    }
}
