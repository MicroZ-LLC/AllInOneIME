import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct CommandTile: View {
    let id: String
    let look: CommandTileLook
    let isChosen: Bool
    let focused: Bool
    let compact: Bool
    let remove: (() -> Void)?
    let choose: () -> Void
    @State private var pointedAt = false

    private var iconSize: CGFloat { compact ? 40 : 48 }
    private var topPadding: CGFloat { compact ? 6 : 9 }

    var body: some View {
        Button(action: choose) { label }
            .buttonStyle(.plain)
            .focusable(false)
            .help([look.title, look.nameBelow, look.summary, look.badge == .none ? "" : look.state ?? ""].filter { !$0.isEmpty }.joined(separator: "\n"))
            .accessibilityLabel([look.title, look.nameBelow, look.state ?? ""].filter { !$0.isEmpty }
                .joined(separator: tr("，", ", ", key: "pluginLibrary.comma")))
            .accessibilityAddTraits(isChosen ? .isSelected : [])
            .accessibilityIdentifier(id)
            .accessibilityActions { if let remove { Button(tr("移除…", "Remove…"), action: remove) } }
            .overlay(alignment: .top) {
                if pointedAt, let remove {
                    TileTrash {
                        pointedAt = false
                        remove()
                    }
                    .offset(x: -iconSize / 2 + 1, y: max(0, topPadding - TileTrash.size / 2 + 1))
                }
            }
            .onHover { pointedAt = $0 }
    }

    private var label: some View {
        VStack(spacing: compact ? 4 : 6) {
            LightTile(look.icon, size: iconSize).opacity(look.faded ? 0.5 : 1)
                .overlay(alignment: .topTrailing) { TileBadge(badge: look.badge) }
            Text(look.title).font(.callout).lineLimit(2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, topPadding).padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
        .background(isChosen ? Color.settingsChosen(dark: 0.16) : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            if isChosen, focused {
                RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.settingsAccent, lineWidth: 2)
            }
        }
        .contentShape(Rectangle())
    }
}

private struct TileTrash: View {
    static let size: CGFloat = 20

    let remove: () -> Void

    var body: some View {
        Button(action: remove) {
            Image(systemName: "trash.fill").font(.system(size: 9.5, weight: .bold)).foregroundStyle(.white)
                .frame(width: Self.size, height: Self.size)
                .background(Color(.sRGB, red: 0.84, green: 0.2, blue: 0.17), in: Circle())
                .overlay(Circle().strokeBorder(Color.settingsBase, lineWidth: 1.5).padding(-1.5))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .help(tr("移除…", "Remove…"))
        .accessibilityHidden(true)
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
        Image(systemName: symbol).font(.system(size: 9, weight: .bold)).foregroundStyle(Color.settingsBase)
            .frame(width: 17, height: 17)
            .background(color, in: Circle())
            .overlay(Circle().strokeBorder(Color.settingsBase, lineWidth: 1.5).padding(-1.5))
            .offset(x: 6, y: -6)
            .accessibilityHidden(true)
    }
}
