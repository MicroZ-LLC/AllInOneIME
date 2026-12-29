import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct CommandTileLook {
    enum Badge { case none, update, warning }

    var icon: IconToken
    var title: String
    var name = ""
    var summary = ""
    var state: String?
    var badge = Badge.none
    var faded = false

    var nameBelow: String { Self.nameBelow(name, title: title) }

    static func nameBelow(_ name: String, title: String) -> String { name.caseInsensitiveCompare(title) == .orderedSame ? "" : name }
}

struct CommandTiles: View {
    private struct TileUnderHeading: Hashable { var id: String }

    let shelf: CommandShelf
    let chosen: CommandShelf.Tile?
    let look: (CommandShelf.Tile) -> CommandTileLook
    let focused: Bool
    let compact: Bool
    var spot: SettingsSpot?
    let remove: (CommandShelf.Tile) -> (() -> Void)?
    let choose: (CommandShelf.Tile) -> Void

    private static let headingHeight: CGFloat = 28, spacing: CGFloat = 8

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: PluginShelfGrid.cellWidth), spacing: PluginShelfGrid.spacing, alignment: .top)],
                  alignment: .leading, spacing: Self.spacing) {
            ForEach(shelf.sections, id: \.heading) { section in part(section) }
        }
        .id(Self.top)
    }

    private static let top = "commandTiles.top"

    static func reveal(_ section: CommandShelf.Section, in shelf: CommandShelf, _ proxy: ScrollViewProxy) {
        if section == shelf.sections.first { return proxy.scrollTo(top, anchor: .top) }
        if let tile = section.tiles.first { reveal(tile, proxy) }
    }

    static func reveal(_ tile: CommandShelf.Tile, _ proxy: ScrollViewProxy) {
        proxy.scrollTo(tile.id)
        DispatchQueue.main.async { proxy.scrollTo(TileUnderHeading(id: tile.id)) }
    }

    static func section(for spot: SettingsSpot?, in shelf: CommandShelf) -> CommandShelf.Section? {
        guard let spot, [.customCommands, .plugins].contains(spot) else { return nil }
        let wanted: [CommandShelf.Heading] = spot == .plugins ? [.available, .plugins, .installed] : [.removable, .mine]
        return wanted.lazy.compactMap { heading in shelf.sections.first { $0.heading == heading } }.first ?? shelf.sections.first
    }

    private func part(_ section: CommandShelf.Section) -> some View {
        Section {
            ForEach(section.tiles) { tile in
                view(of: tile).background { Color.clear.padding(.top, -Self.headingHeight - Self.spacing).id(TileUnderHeading(id: tile.id)) }
            }
        } header: {
            heading(section).frame(maxWidth: .infinity, minHeight: Self.headingHeight, maxHeight: Self.headingHeight, alignment: .leading)
        }
    }

    @ViewBuilder private func heading(_ section: CommandShelf.Section) -> some View {
        let title = Text(section.heading.title).font(.headline).accessibilityAddTraits(.isHeader)
        if let spot, Self.section(for: spot, in: shelf)?.heading == section.heading {
            title.settingsRow(spot, shown: spot).padding(.leading, 6)
        } else {
            title
        }
    }

    private func view(of tile: CommandShelf.Tile) -> some View {
        CommandTile(look: look(tile), isChosen: tile == chosen, focused: focused, compact: compact, remove: remove(tile)) { choose(tile) }
            .id(tile.id)
    }
}

extension CommandShelf.Heading {
    var title: String {
        switch self {
        case .removable: return tr("可以移除", "Can be removed", key: "commands.removable")
        case .fixed: return tr("自带，不能移除", "Built in, can't be removed", key: "commands.fixed")
        case .installed: return tr("已安装", "Installed")
        case .available: return tr("可以安装", "Available", key: "pluginLibrary.available")
        case .plugins: return CommandShelf.Tab.plugins.title
        case .builtin: return CommandShelf.Tab.builtin.title
        case .mine: return CommandShelf.Tab.mine.title
        }
    }
}

extension CommandShelf.Tab {
    var title: String {
        switch self {
        case .plugins: return tr("插件", "Plugins")
        case .builtin: return tr("自带", "Built-in", key: "commands.builtin")
        case .mine: return tr("我的命令", "My Commands", key: "commands.mine")
        }
    }
}

extension PluginIndex.Entry {
    var iconToken: IconToken {
        let kind: IconToken.Builtin = type == PluginManifest.PluginType.link.rawValue ? .link : .plugin
        return IconToken(icon.map { .symbol($0, fallback: kind) } ?? .builtin(kind), color: IconToken.Color.named(color) ?? .pink)
    }
}
