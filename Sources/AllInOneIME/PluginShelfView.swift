import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct PluginShelfView: View {
    let shelf: PluginShelf
    let chosen: String?
    let trigger: String
    let icon: (PluginShelf.Item) -> IconToken
    let focused: Bool
    let choose: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            part(tr("已安装", "Installed"), shelf.installed)
            part(tr("可以安装", "Available", key: "pluginLibrary.available"), shelf.available)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func part(_ title: String, _ items: [PluginShelf.Item]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: PluginShelfGrid.cellWidth), spacing: PluginShelfGrid.spacing)],
                          alignment: .leading, spacing: 8) {
                    ForEach(items) { item in tile(item) }
                }
            }
        }
    }

    private func tile(_ item: PluginShelf.Item) -> some View {
        let isChosen = item.id == chosen
        return Button { choose(item.id) } label: {
            VStack(spacing: 6) {
                LightTile(icon(item), size: 48)
                Text(item.title).font(.callout).lineLimit(1)
                line(item).font(.caption).lineLimit(1)
            }
            .padding(.vertical, 9).padding(.horizontal, 4)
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
        .help(item.title + "\n" + PanelPresenter.withTrigger(item.summary, trigger))
        .id(item.id)
        .accessibilityLabel([item.title, trigger + item.id, stateName(item)].compactMap { $0 }.joined(separator: tr("，", ", ", key: "pluginLibrary.comma")))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    @ViewBuilder private func line(_ item: PluginShelf.Item) -> some View {
        if case .update = item.state {
            Text(tr("有更新", "Update available")).foregroundStyle(Color.updateText)
        } else {
            Text(trigger + item.id).foregroundStyle(Color.quietText)
        }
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

extension Color {
    static let quietText = Color(nsColor: CandidateView.quietText)

    static let updateText = Color(nsColor: NSColor(name: "AllInOneIMEUpdateText") { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0.42, green: 0.69, blue: 1, alpha: 1) : NSColor(srgbRed: 0, green: 0.345, blue: 0.84, alpha: 1)
    })
}

extension PluginIndex.Entry {
    var iconToken: IconToken {
        let kind: IconToken.Builtin = type == PluginManifest.PluginType.link.rawValue ? .link : .plugin
        return IconToken(icon.map { .symbol($0, fallback: kind) } ?? .builtin(kind), color: IconToken.Color.named(color) ?? .pink)
    }
}
