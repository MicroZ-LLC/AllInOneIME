import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct PanelSettingsGear: View {
    let panel: FloatingPanel
    @State private var hovering = false
    @State private var look = Look()

    private struct Look {
        var seesThrough = CandidateView.seesThrough
        var moves = !CandidateView.reducesMotion
    }

    private static let displayOptions = NSWorkspace.shared.notificationCenter
        .publisher(for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)

    var body: some View {
        Button(PanelAccessibility.settingsLabel) { panel.click { SettingsWindow.shared.show(activating: true) } }
            .buttonStyle(GearStyle(ring: look.seesThrough, moves: look.moves, open: hovering))
            .onHover { hovering = $0 }
            .onReceive(Self.displayOptions) { _ in look = Look() }
            .accessibilityLabel(PanelAccessibility.settingsLabel)
            .help(PanelAccessibility.settingsLabel)
    }
}

private struct GearStyle: ButtonStyle {
    let ring: Bool
    let moves: Bool
    let open: Bool

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        if ring {
            RingGear(moves: moves, open: open, pressed: configuration.isPressed)
        } else {
            Image(systemName: "gearshape").font(.system(size: 13, weight: .medium)).foregroundStyle(Color.panelQuiet)
                .frame(width: SettingsRing.side, height: SettingsRing.side)
                .contentShape(Circle()).hoverHighlight(Circle())
        }
    }
}

private struct RingGear: View {
    let moves: Bool
    let open: Bool
    let pressed: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let word = CandidateView.settingsWord, size = SettingsRingView.size(for: word)
        Color.clear.frame(width: SettingsRing.side, height: SettingsRing.side)
            .overlay(alignment: .trailing) {
                RingPicture(word: word, dark: scheme == .dark, moves: moves, open: open, pressed: pressed)
                    .frame(width: size.width, height: size.height).offset(x: SettingsRing.room).allowsHitTesting(false)
            }
            .contentShape(OpenButton(width: open ? SettingsRingView.openWidth(word) : SettingsRing.side))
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
    let moves: Bool
    let open: Bool
    let pressed: Bool

    final class Coordinator {
        var pressed = false
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> SettingsRingView { SettingsRingView(frame: .zero) }

    func updateNSView(_ ring: SettingsRingView, context: Context) {
        ring.show(word, dark: dark, moves: moves)
        ring.open(open)
        if pressed, !context.coordinator.pressed { ring.press() }
        context.coordinator.pressed = pressed
    }
}
