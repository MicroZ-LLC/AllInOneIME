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
    let choose: (CommandShelf.Tile) -> Void

    private var tileSize: CGFloat { compact ? 40 : 48 }

    private static let headingHeight: CGFloat = 28, spacing: CGFloat = 8

    var body: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: PluginShelfGrid.cellWidth), spacing: PluginShelfGrid.spacing, alignment: .top)],
            alignment: .leading, spacing: Self.spacing, pinnedViews: .sectionHeaders
        ) {
            ForEach(shelf.sections, id: \.heading) { section in part(section) }
        }
    }

    static func reveal(_ tile: CommandShelf.Tile, _ proxy: ScrollViewProxy) {
        proxy.scrollTo(tile.id)
        DispatchQueue.main.async { proxy.scrollTo(TileUnderHeading(id: tile.id)) }
    }

    private func part(_ section: CommandShelf.Section) -> some View {
        Section {
            ForEach(section.tiles) { tile in
                view(of: tile).background {
                    Color.clear.padding(.top, -Self.headingHeight - Self.spacing).id(TileUnderHeading(id: tile.id))
                }
            }
        } header: {
            Text(section.heading.title).font(.headline).accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, minHeight: Self.headingHeight, maxHeight: Self.headingHeight, alignment: .leading)
                .background { Color(nsColor: .textBackgroundColor).padding(.bottom, -Self.spacing) }
        }
    }

    private func view(of tile: CommandShelf.Tile) -> some View {
        let (isChosen, look) = (tile == chosen, look(tile))
        return Button {
            choose(tile)
        } label: {
            VStack(spacing: compact ? 4 : 6) {
                LightTile(look.icon, size: tileSize).opacity(look.faded ? 0.5 : 1)
                    .overlay(alignment: .topTrailing) { TileBadge(badge: look.badge) }
                Text(look.title).font(.callout).lineLimit(2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                if !look.nameBelow.isEmpty { Text(look.nameBelow).font(.caption).lineLimit(1).foregroundStyle(Color.quietText) }
            }
            .padding(.vertical, compact ? 6 : 9).padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .background(isChosen ? Color.primary.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                if isChosen, focused {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .help([look.title, look.summary, look.badge == .none ? "" : look.state ?? ""].filter { !$0.isEmpty }.joined(separator: "\n"))
        .id(tile.id)
        .accessibilityLabel(
            [look.title, look.nameBelow, look.state ?? ""].filter { !$0.isEmpty }
                .joined(separator: tr("，", ", ", key: "pluginLibrary.comma"))
        )
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

private struct TileBadge: View {
    let badge: CommandTileLook.Badge

    var body: some View {
        switch badge {
        case .none: EmptyView()
        case .update: mark("arrow.up", Color.accentText)
        case .warning: mark("exclamationmark", Color.warningText)
        }
    }

    private func mark(_ symbol: String, _ color: Color) -> some View {
        Image(systemName: symbol).font(.system(size: 9, weight: .bold)).foregroundStyle(Color(nsColor: .textBackgroundColor))
            .frame(width: 17, height: 17)
            .background(color, in: Circle())
            .overlay(Circle().strokeBorder(Color(nsColor: .textBackgroundColor), lineWidth: 1.5).padding(-1.5))
            .offset(x: 6, y: -6)
            .accessibilityHidden(true)
    }
}

extension CommandShelf.Heading {
    var title: String {
        switch self {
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
