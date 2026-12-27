import AllInOneIMECore
import SwiftUI

enum CommandsFocus: Hashable { case search, field, shelf }

enum PluginFilter: Hashable {
    case all, installed, category(PluginCategory)

    func shows(_ addon: CommandShelf.NamedAddon) -> Bool {
        switch self {
        case .all: return true
        case .installed: return addon.installed
        case let .category(category): return addon.category == category
        }
    }
}

enum CommandsLayout {
    static let compactBelow: CGFloat = 560
    static let filtersFrom = 12
    static let space = "commandTiles"
}

struct CommandsShown {
    var query = ""
    var typed = ""
    var settings = false
    var run: PluginStageModel.Run?

    @MainActor static var forImage = CommandsShown()
}

@MainActor
struct CommandsContents {
    let model: SettingsModel
    let everything: PluginShelf
    let plugins: PluginShelf
    let shelf: CommandShelf

    init(model: SettingsModel, query: String, filter: PluginFilter) {
        self.model = model
        everything = Self.plugins(model, query: "", filter: .all)
        plugins = Self.plugins(model, query: query, filter: query.isEmpty ? filter : .all)
        let trigger = model.config.commandPrefix
        let unloaded = model.skippedPlugins.map { CommandShelf.Named(.unloaded($0.folder), words: [$0.folder]) }
        let addons = Addon.all.map { addon in
            CommandShelf.NamedAddon(
                name: addon.id, installed: model.config.hasAddon(addon.id), category: addon.category,
                words: CommandShelf.searchWords(ofBuiltin: addon.id) + [
                    BuiltinText.title(of: addon.command), UIText.summary(addon.command),
                ])
        }
        let shownAddons = addons.filter { !query.isEmpty || filter.shows($0) }
        let builtins = Command.included.map { command in
            CommandShelf.Named(
                .builtin(command.name),
                words: CommandShelf.searchWords(ofBuiltin: command.name)
                    + [trigger + BuiltinText.name(of: command, in: model), BuiltinText.title(of: command), UIText.summary(command)])
        }
        let own = model.config.customCommands.map { command in
            CommandShelf.Named(
                .own(command.name), words: [command.shownName(trigger: trigger), command.summary ?? "", UIText.customKind(command)])
        }
        let refused = model.config.refusedCustomCommands.enumerated().map { index, command in
            CommandShelf.Named(.refused(index), words: [trigger + (command.name ?? "")])
        }
        shelf = CommandShelf.build(
            tab: model.commandsPlace.tab, query: query, plugins: plugins, unloaded: filter == .all ? unloaded : [],
            addons: shownAddons, builtins: builtins, own: own + refused)
    }

    private static func plugins(_ model: SettingsModel, query: String, filter: PluginFilter) -> PluginShelf {
        let category: PluginCategory? = if case let .category(category) = filter { category } else { nil }
        return PluginShelf.build(
            installed: model.plugins, entries: model.libraryEntries ?? [], status: model.libraryStatus,
            chinese: UIText.chinese, language: UIText.language, query: query, category: category, installedOnly: filter == .installed)
    }

    var categories: [PluginCategory] {
        let present = Set(everything.items.compactMap(\.category) + Addon.all.map(\.category))
        return PluginCategory.allCases.filter(present.contains)
    }

    var pluginCount: Int { everything.items.count + Addon.all.count }

    var demo: CommandShelf.Tile? {
        (plugins.available.first { item in item.samples.contains { $0.result != nil } } ?? plugins.available.first
            ?? plugins.installed.first)
            .map { .plugin($0.id) }
    }

    func item(_ tile: CommandShelf.Tile) -> PluginShelf.Item? {
        guard case let .plugin(name) = tile else { return nil }
        return everything.items.first { $0.id == name }
    }

    func plugin(_ tile: CommandShelf.Tile) -> InstalledPlugin? {
        guard case let .plugin(name) = tile else { return nil }
        return model.plugins.first { $0.name == name }
    }

    func own(_ name: String) -> CustomCommand? { model.config.customCommands.first { $0.name == name } }

    func refused(_ index: Int) -> CustomCommand.Refused? {
        let refused = model.config.refusedCustomCommands
        return refused.indices.contains(index) ? refused[index] : nil
    }

    func reason(_ folder: String) -> String {
        tr("没有加载：", "Not loaded: ") + (model.skippedPlugins.first { $0.folder == folder }?.reason ?? "")
    }

    func look(_ tile: CommandShelf.Tile) -> CommandTileLook {
        let trigger = model.config.commandPrefix
        switch tile {
        case .plugin:
            return item(tile).map { look(of: $0, plugin(tile)) } ?? CommandTileLook(icon: ReasonStage<EmptyView>.icon, title: tile.id)
        case let .addon(name):
            guard let command = Addon.named(name)?.command else { return CommandTileLook(icon: AddCommandStage.icon, title: name) }
            return CommandTileLook(
                icon: IconToken.command(command), title: BuiltinText.title(of: command), name: trigger + name,
                summary: BuiltinText.line(on: command, nil, in: model),
                state: model.config.hasAddon(name) ? tr("已安装", "Installed") : nil)
        case let .unloaded(folder):
            return CommandTileLook(icon: ReasonStage<EmptyView>.icon, title: folder, state: reason(folder), badge: .warning)
        case let .builtin(name):
            guard let command = Command.builtins.first(where: { $0.name == name }) else {
                return CommandTileLook(icon: AddCommandStage.icon, title: name)
            }
            let preset = BuiltinText.preset(of: command, in: model), removed = preset?.deleted == true
            return CommandTileLook(
                icon: IconToken.command(command), title: BuiltinText.title(of: command),
                name: trigger + BuiltinText.name(of: command, in: model), summary: BuiltinText.summary(of: command, preset, in: model),
                state: removed ? tr("已移除", "Removed") : nil, faded: removed)
        case .add: return CommandTileLook(icon: AddCommandStage.icon, title: AddCommand.title)
        case let .own(name):
            guard let command = own(name) else { return CommandTileLook(icon: AddCommandStage.icon, title: name) }
            let warns = OwnCommandStage.needsAttention(command, model.config)
            return CommandTileLook(
                icon: IconToken.custom(command), title: PluginTitle.of(name: name, summary: command.summary),
                name: command.shownName(trigger: trigger), summary: UIText.customKind(command),
                state: warns ? tr("需要处理", "Needs attention") : nil, badge: warns ? .warning : .none)
        case let .refused(index):
            let name = refused(index)?.name ?? "?"
            return CommandTileLook(
                icon: ReasonStage<EmptyView>.icon, title: name, name: trigger + name, state: tr("没有加载", "Not loaded"), badge: .warning)
        }
    }

    private func look(of item: PluginShelf.Item, _ plugin: InstalledPlugin?) -> CommandTileLook {
        let icon =
            plugin.map(IconToken.plugin) ?? model.libraryEntries?.first { $0.name == item.id }?.iconToken
            ?? IconToken(.plugin, color: .pink)
        let trigger = model.config.commandPrefix
        return CommandTileLook(
            icon: icon, title: item.title, name: trigger + item.id, summary: PanelPresenter.withTrigger(item.summary, trigger),
            state: item.stateName, badge: item.hasUpdate ? .update : .none)
    }
}

extension PluginShelf {
    var items: [Item] { installed + available }
}

extension PluginShelf.Item {
    var hasUpdate: Bool { if case .update = state { true } else { false } }

    @MainActor var stateName: String? {
        switch state {
        case .available: return nil
        case .installed: return tr("已安装", "Installed")
        case .update: return tr("有更新", "Update available")
        case .local: return tr("本地插件", "Local plugin")
        case .unsupported: return PluginStageView.needsNewerApp
        }
    }
}

extension PluginCategory {
    var title: String {
        switch self {
        case .calculate: return tr("计算", "Calculate")
        case .lookup: return tr("查询", "Look up")
        case .text: return tr("文字", "Text")
        case .developer: return tr("开发", "Developer")
        case .post: return tr("发布", "Post")
        }
    }
}
