import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct TileAction {
    var title: String
    var run: () -> Void

    static func remove(asks: Bool, _ run: @escaping () -> Void) -> TileAction {
        TileAction(title: asks ? tr("移除…", "Remove…") : tr("移除", "Remove"), run: run)
    }

    static func addBack(_ run: @escaping () -> Void) -> TileAction { TileAction(title: tr("加回来", "Add Back"), run: run) }
}

struct CommandTile: View {
    let look: CommandTileLook
    let isChosen: Bool
    let focused: Bool
    let compact: Bool
    let action: TileAction?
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
            .accessibilityActions { if let action { Button(action.title, action: action.run) } }
            .overlay(alignment: .top) {
                if pointedAt, let action { TileActionPill(action: action).padding(.top, topPadding + iconSize - TileActionPill.height * 0.75) }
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

private struct TileActionPill: View {
    static let height: CGFloat = 20

    let action: TileAction

    var body: some View {
        Button(action: action.run) {
            Text(action.title).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(Color.settings { $0 ? .init(hex: 0x17181F) : .init(hex: 0xFFFFFF) })
                .padding(.horizontal, 9).frame(height: Self.height)
                .background(Color.settings { $0 ? .init(hex: 0xF4F3FA) : .init(hex: 0x2B2C3A) }, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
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
