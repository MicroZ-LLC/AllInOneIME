import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

// The menu bar panel's parts, shared by its list (`FloatingPanelView`) and its widgets (`PanelWidgetsView`): one look
// for a row under the pointer, one swipe to remove, one kind of icon, one glass.

/// The panel's glass, the system's own like the candidate panel's: Liquid Glass on macOS 26 (Clear or
/// Tinted, as set in Appearance), a frosted material before; both solid with Reduce Transparency.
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
        view.state = .active  // the window is never key: keep it frosted, not flat gray
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}

/// A soft highlight under the pointer.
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

    /// A list row: the whole row is clickable and lights up under the pointer, its text where it was.
    func rowHover() -> some View {
        padding(.horizontal, 5).padding(.vertical, 2)
            .contentShape(Rectangle())
            .hoverHighlight(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .padding(.horizontal, -5).padding(.vertical, -2)
    }

    /// A row of `panel`'s that two fingers swipe to the left, to its 「移除」 button (or, far enough, away at once); the
    /// right-click menu and VoiceOver remove it too. It slides away into `margin`, the room around it in its card.
    func swipeable(_ row: PanelRow, in panel: FloatingPanel, scheme: ColorScheme, margin: CGFloat = 5) -> some View {
        let offset = panel.swipedRow == row ? panel.swipeOffset : 0
        let label = tr("移除", "Remove")
        let gap = max(0, -offset - 6)
        return self
            .offset(x: offset)
            .background(alignment: .trailing) {
                if gap > 0 {
                    Button { panel.dismiss(row) } label: {
                        Text(label).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                            .lineLimit(1).fixedSize()
                            .opacity(min(1, gap / 44))
                            .frame(width: gap)
                            .frame(maxHeight: .infinity)
                            .background(Color.red.opacity(scheme == .dark ? 0.75 : 0.85))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, -5)
                    .accessibilityHidden(true)
                }
            }
            // Slid away into the card's margin, not over the next card; the hover highlight still shows.
            .padding(.horizontal, margin).padding(.vertical, 2)
            .clipShape(Rectangle())
            .padding(.horizontal, -margin).padding(.vertical, -2)
            .onHover { panel.hover(row, $0) }
            .contextMenu { Button(label) { panel.dismiss(row) } }
            .accessibilityAction(named: label) { panel.dismiss(row) }
    }
}

/// A symbol drawn white on a colored rounded square, like the command list's icons.
struct IconView: View {
    let icon: CandidateView.Icon
    var size: CGFloat = 18

    var body: some View {
        Image(systemName: icon.symbol)
            .font(.system(size: size * 0.55, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.25, style: .continuous).fill(Color(nsColor: icon.color)))
            .accessibilityHidden(true)
    }
}

/// "AllInOneIME 0.7.0 is available": a click opens Settings → About, where Update is.
struct PanelUpdateNotice: View {
    let update: UpdateManifest
    let panel: FloatingPanel

    var body: some View {
        Button { panel.click { SettingsWindow.shared.show(page: .about) } } label: {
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
