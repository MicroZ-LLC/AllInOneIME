import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

struct GlassView: NSViewRepresentable {
    var cornerRadius: CGFloat

    static var isLiquid: Bool {
        if #available(macOS 26.0, *) { return true }
        return false
    }

    func makeNSView(context: Context) -> NSView {
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = cornerRadius
            return glass
        }
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}

private struct HoverHighlight<S: Shape>: ViewModifier {
    let shape: S
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .background(shape.fill(Color.primary.opacity(hovering ? 0.08 : 0)))
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

extension View {
    func hoverHighlight<S: Shape>(_ shape: S) -> some View { modifier(HoverHighlight(shape: shape)) }

    func rowHover() -> some View {
        padding(.horizontal, 5).padding(.vertical, 2)
            .contentShape(Rectangle())
            .hoverHighlight(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .padding(.horizontal, -5).padding(.vertical, -2)
    }

    func swipeable(_ row: PanelRow, in panel: FloatingPanel, scheme: ColorScheme, also other: PanelRowAction? = nil) -> some View {
        let open = panel.swipedRow == row ? max(0, -panel.swipeOffset) : 0
        let label = tr("移除", "Remove")
        let gap = max(0, open - 6)
        return Narrowed(by: open) { self }
            .overlay(alignment: .trailing) {
                if gap > 0 {
                    GeometryReader { proxy in
                        Button { panel.dismiss(row) } label: {
                            Text(label).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                                .lineLimit(1).fixedSize()
                                .opacity(min(1, gap / 44))
                                .frame(width: min(gap, proxy.size.width))
                                .frame(maxHeight: .infinity)
                                .background(Color.red.opacity(scheme == .dark ? 0.75 : 0.85))
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    }
                    .accessibilityHidden(true)
                }
            }
            .onHover { panel.hover(row, $0) }
            .contextMenu {
                if let other { Button(other.label, action: other.act) }
                Button(label) { panel.dismiss(row) }
            }
            .accessibilityAction(named: label) { panel.dismiss(row) }
            .accessibilityActions {
                if let other { Button(other.label, action: other.act) }
            }
    }
}

struct PanelRowAction {
    let label: String
    let act: () -> Void
}

private struct Narrowed: Layout {
    var by: CGFloat

    var animatableData: CGFloat {
        get { by }
        set { by = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let view = subviews.first else { return .zero }
        let width = proposal.width ?? view.sizeThatFits(.unspecified).width
        let height = view.sizeThatFits(ProposedViewSize(width: max(0, width - by), height: proposal.height)).height
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading,
                              proposal: ProposedViewSize(width: max(0, bounds.width - by), height: bounds.height))
    }
}

struct IconView: View {
    let icon: CandidateView.Icon
    var size: CGFloat = 18

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let tone = icon.lightTone(dark: scheme == .dark)
        Image(systemName: icon.symbol)
            .symbolRenderingMode(.monochrome)
            .font(.system(size: size * 0.55, weight: .semibold))
            .foregroundStyle(Color(nsColor: NSColor(tone.ink)))
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.25, style: .continuous).fill(Color(nsColor: NSColor(tone.ground))))
            .accessibilityHidden(true)
    }
}

struct PanelUpdateNotice: View {
    let update: UpdateManifest
    let panel: FloatingPanel

    var body: some View {
        Button { panel.click { SettingsWindow.shared.show(page: .about, activating: true) } } label: {
            HStack(spacing: 6) {
                Image(systemName: "arrow.down.circle.fill").foregroundStyle(Color.accentColor)
                Text(UpdateText.available(update.version)).font(.system(size: 12)).lineLimit(1)
                Spacer(minLength: 4)
                Text(tr("更新…", "Update…")).font(.system(size: 12)).foregroundStyle(Color.accentColor)
            }
            .rowHover()
        }
        .buttonStyle(.plain)
        .accessibilityHint(tr("打开设置里的「关于」", "Opens Settings → About"))
    }
}
