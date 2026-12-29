import AllInOneIMECore
import SwiftUI

struct PluginFilterMenu: View {
    @Binding var filter: PluginFilter
    let count: Int
    let categories: [PluginCategory]

    var body: some View {
        if count >= CommandsLayout.filtersFrom {
            Picker(tr("显示", "Show", key: "pluginLibrary.filter"), selection: $filter) {
                Text(tr("全部", "All")).tag(PluginFilter.all)
                Text(tr("已安装", "Installed")).tag(PluginFilter.installed)
                Divider()
                ForEach(categories, id: \.self) { category in
                    Text(category.title).tag(PluginFilter.category(category))
                }
            }
            .pickerStyle(.menu).labelsHidden().fixedSize()
        }
    }
}

struct CommandsProblems: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        if let error = model.libraryError {
            HStack(alignment: .firstTextBaseline) {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Color.errorText).fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                Spacer()
                Button(tr("重试", "Retry")) { model.refreshLibrary() }.disabled(model.libraryBusy)
            }
        }
        if let error = model.saveError { Text(error).foregroundStyle(Color.errorText).fixedSize(horizontal: false, vertical: true) }
        if let error = model.pluginError { Text(error).foregroundStyle(Color.errorText).fixedSize(horizontal: false, vertical: true) }
    }
}

struct ScriptsLinkBlock: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject private var sources = ExtensionSourceController.shared
    let whenUpdates: Bool
    let open: () -> Void

    init(model: SettingsModel, whenUpdates: Bool, open: @escaping () -> Void) { (self.model, self.whenUpdates, self.open) = (model, whenUpdates, open) }

    var body: some View {
        let updates = sources.updateCount(for: model.config.extensionSources)
        if (updates > 0) == whenUpdates {
            SettingsLinkRow(title: SettingsPage.scripts.title, note: nil, value: updates > 0 ? ExtensionSourceText.updates(updates) : nil, open: open)
                .padding(.horizontal, BlockLayout.rowPadding).padding(.vertical, 13).blockGround()
        }
    }
}

struct CommandsBelowTiles<Extensions: View>: View {
    @ObservedObject var model: SettingsModel
    let contents: CommandsContents
    let query: String
    let actions: CommandActions
    @ViewBuilder let extensions: (String) -> Extensions

    init(model: SettingsModel, contents: CommandsContents, query: String, actions: CommandActions, @ViewBuilder extensions: @escaping (String) -> Extensions) {
        (self.model, self.contents, self.query, self.actions, self.extensions) = (model, contents, query, actions, extensions)
    }

    var body: some View {
        if query.isEmpty { below } else { found }
    }

    @ViewBuilder private var below: some View {
        if model.libraryEntries == nil, let fetch = model.libraryFetchTitle {
            Button(fetch) { model.refreshLibrary() }.disabled(model.libraryBusy)
        }
        ScriptsLinkBlock(model: model, whenUpdates: false, open: actions.scripts)
        if !model.config.customCommands.isEmpty { OwnCommandsFooter(config: model.config) }
        note(tr("插件库里的插件都经过审核和签名；点「浏览插件库…」或「刷新插件库」时才会联网（\(model.libraryHost)）。",
                "Library plugins are reviewed and signed; the library is fetched only when you click Browse Library… or Refresh Library (\(model.libraryHost))."))
    }

    @ViewBuilder private var found: some View {
        let scripts = model.hasExtensions(matching: query)
        if scripts { extensions(query) }
        if contents.shelf.tiles.isEmpty, !scripts {
            Text(tr("没有找到「\(query)」", "Nothing found for “\(query)”")).font(.headline)
            Text(tr("也可以自己写一个命令。", "You can also make your own command.")).foregroundStyle(Color.quietText)
            Button(AddCommand.title, action: actions.add).disabled(!model.canSave)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 12)).foregroundStyle(Color.quietText).fixedSize(horizontal: false, vertical: true)
    }
}

extension SettingsModel {
    func matches(_ command: ScriptCommand, _ query: String) -> Bool {
        CommandShelf.matches([config.commandPrefix + (extensionNames[command.id] ?? command.name), command.title, command.description ?? ""], query: query)
    }

    func matches(_ bundle: ExtensionBundle, _ query: String) -> Bool {
        CommandShelf.matches([bundle.title, bundle.name], query: query)
            || extensionIndex.commands.contains { $0.source.bundleName == bundle.name && matches($0, query) }
    }

    func hasExtensions(matching query: String) -> Bool {
        extensionIndex.bundles.contains { matches($0, query) } || extensionIndex.commands.contains { matches($0, query) }
    }
}
