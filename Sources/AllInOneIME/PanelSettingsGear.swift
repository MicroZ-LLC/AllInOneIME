import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct PanelSettingsGear: View {
    let panel: FloatingPanel
    @State private var hovering = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button { panel.click { SettingsWindow.shared.show(activating: true) } } label: { picture }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .accessibilityLabel(PanelAccessibility.settingsLabel)
            .help(PanelAccessibility.settingsLabel)
    }

    @ViewBuilder
    private var picture: some View {
        if CandidateView.seesThrough {
            let word = CandidateView.settingsWord, size = SettingsRingView.size(for: word)
            Color.clear.frame(width: SettingsRing.side, height: SettingsRing.side)
                .overlay(alignment: .trailing) {
                    RingPicture(word: word, dark: scheme == .dark, open: hovering)
                        .frame(width: size.width, height: size.height).offset(x: SettingsRing.room).allowsHitTesting(false)
                }
                .contentShape(OpenButton(width: hovering ? SettingsRingView.openWidth(word) : SettingsRing.side))
        } else {
            Image(systemName: "gearshape").font(.system(size: 13, weight: .medium)).foregroundStyle(Color.panelQuiet)
                .frame(width: SettingsRing.side, height: SettingsRing.side)
                .contentShape(Circle()).hoverHighlight(Circle())
        }
    }
}

private struct OpenButton: Shape {
    let width: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(roundedRect: CGRect(x: rect.maxX - width, y: rect.minY, width: width, height: rect.height), cornerRadius: rect.height / 2)
    }
}

private struct RingPicture: NSViewRepresentable {
    let word: String
    let dark: Bool
    let open: Bool

    func makeNSView(context: Context) -> SettingsRingView { SettingsRingView(frame: .zero) }

    func updateNSView(_ ring: SettingsRingView, context: Context) {
        ring.show(word, dark: dark, moves: !CandidateView.reducesMotion)
        ring.open(open)
    }
}
