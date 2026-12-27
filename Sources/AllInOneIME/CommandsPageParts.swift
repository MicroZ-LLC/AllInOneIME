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
    let library: Bool

    var body: some View {
        if library, let error = model.libraryError {
            HStack(alignment: .firstTextBaseline) {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Color.errorText).fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                Spacer()
                Button(tr("重试", "Retry")) { model.refreshLibrary() }.disabled(model.libraryBusy)
            }
        }
        if let error = model.pluginError { Text(error).foregroundStyle(Color.errorText).fixedSize(horizontal: false, vertical: true) }
    }
}

enum CommandsBlock: Hashable {
    case suggestions, scriptExtensions, extensionSources

    init?(_ spot: SettingsSpot) {
        switch spot {
        case .suggestions, .suggestionsInsert, .appInserts: self = .suggestions
        case .scriptExtensions: self = .scriptExtensions
        case .extensionSources: self = .extensionSources
        default: return nil
        }
    }
}

struct CommandsBelowTiles<Extensions: View>: View {
    @ObservedObject var model: SettingsModel
    let contents: CommandsContents
    let tab: CommandShelf.Tab
    let query: String
    let add: () -> Void
    @ViewBuilder let extensions: (String) -> Extensions

    var body: some View {
        if query.isEmpty { ofTab } else { found }
    }

    @ViewBuilder private var ofTab: some View {
        switch tab {
        case .plugins:
            if contents.shelf.tiles.isEmpty, model.libraryEntries != nil {
                note(tr("插件库里暂时没有这个版本能用的插件。", "The library has no plugins for this version yet."))
            }
            if model.libraryEntries == nil, let fetch = model.libraryFetchTitle {
                Button(fetch) { model.refreshLibrary() }.disabled(model.libraryBusy)
            }
            note(tr("插件库里的插件都经过审核和签名；点「浏览插件库…」或「刷新插件库」时才会联网（\(model.libraryHost)）。",
                    "Library plugins are reviewed and signed; the library is fetched only when you click Browse Library… or Refresh Library (\(model.libraryHost))."))
        case .builtin: EmptyView()
        case .mine:
            if contents.shelf.tiles.isEmpty {
                Text(tr("还没有自己的命令：写一个，就能像自带的一样用。", "No commands of your own yet: make one, and use it like the built-in ones."))
                    .fixedSize(horizontal: false, vertical: true)
                AddCommandButton(add: add).disabled(!model.canSave)
            } else {
                OwnCommandsFooter(config: model.config)
            }
            extensions("")
        }
    }

    @ViewBuilder private var found: some View {
        let scripts = model.hasExtensions(matching: query)
        if scripts { extensions(query) }
        if contents.shelf.tiles.isEmpty, !scripts {
            Text(tr("没有找到「\(query)」", "Nothing found for “\(query)”")).font(.headline)
            Text(tr("也可以自己写一个命令。", "You can also make your own command.")).foregroundStyle(Color.quietText)
            Button(AddCommand.title, action: add).disabled(!model.canSave)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(Color.quietText).fixedSize(horizontal: false, vertical: true)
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
