import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct PluginShelfView: View {
    struct TileUnderHeading: Hashable { var id: String }

    let shelf: PluginShelf
    let chosen: String?
    let trigger: String
    let icon: (PluginShelf.Item) -> IconToken
    let focused: Bool
    let compact: Bool
    let choose: (String) -> Void

    private var tileSize: CGFloat { compact ? 40 : 48 }

    private static let headingHeight: CGFloat = 28

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: PluginShelfGrid.cellWidth), spacing: PluginShelfGrid.spacing, alignment: .top)],
                  alignment: .leading, spacing: 8, pinnedViews: .sectionHeaders) {
            part(tr("已安装", "Installed"), shelf.installed)
            part(tr("可以安装", "Available", key: "pluginLibrary.available"), shelf.available)
        }
    }

    static func reveal(_ id: String, _ proxy: ScrollViewProxy) {
        proxy.scrollTo(id)
        DispatchQueue.main.async { proxy.scrollTo(TileUnderHeading(id: id)) }
    }

    @ViewBuilder private func part(_ title: String, _ items: [PluginShelf.Item]) -> some View {
        if !items.isEmpty {
            Section {
                ForEach(items) { item in
                    tile(item).background { Color.clear.padding(.top, -Self.headingHeight - 8).id(TileUnderHeading(id: item.id)) }
                }
            } header: {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, minHeight: Self.headingHeight, maxHeight: Self.headingHeight, alignment: .leading)
                    .background(Color(nsColor: .textBackgroundColor))
            }
        }
    }

    private func tile(_ item: PluginShelf.Item) -> some View {
        let isChosen = item.id == chosen
        return Button { choose(item.id) } label: {
            VStack(spacing: compact ? 4 : 6) {
                LightTile(icon(item), size: tileSize).overlay(alignment: .topTrailing) { if item.hasUpdate { UpdateBadge() } }
                Text(item.title).font(.callout).lineLimit(2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Text(trigger + item.id).font(.caption).lineLimit(1).foregroundStyle(Color.quietText)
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
        .help([item.title, PanelPresenter.withTrigger(item.summary, trigger), item.hasUpdate ? stateName(item) : nil]
            .compactMap { $0 }.joined(separator: "\n"))
        .id(item.id)
        .accessibilityLabel([item.title, trigger + item.id, stateName(item)].compactMap { $0 }.joined(separator: tr("，", ", ", key: "pluginLibrary.comma")))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func stateName(_ item: PluginShelf.Item) -> String? {
        switch item.state {
        case .available: return nil
        case .installed: return tr("已安装", "Installed")
        case .update: return tr("有更新", "Update available")
        case .local: return tr("本地插件", "Local plugin")
        case .unsupported: return PluginStageView.needsNewerApp
        }
    }
}

private struct UpdateBadge: View {
    var body: some View {
        Image(systemName: "arrow.up").font(.system(size: 9, weight: .bold)).foregroundStyle(Color(nsColor: .textBackgroundColor))
            .frame(width: 17, height: 17)
            .background(Color.accentText, in: Circle())
            .overlay(Circle().strokeBorder(Color(nsColor: .textBackgroundColor), lineWidth: 1.5).padding(-1.5))
            .offset(x: 6, y: -6)
            .accessibilityHidden(true)
    }
}

extension PluginShelf.Item {
    var hasUpdate: Bool { if case .update = state { true } else { false } }
}

extension PluginIndex.Entry {
    var iconToken: IconToken {
        let kind: IconToken.Builtin = type == PluginManifest.PluginType.link.rawValue ? .link : .plugin
        return IconToken(icon.map { .symbol($0, fallback: kind) } ?? .builtin(kind), color: IconToken.Color.named(color) ?? .pink)
    }
}
