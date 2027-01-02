import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct WeekAndSettings: View {
    @ObservedObject var panel: FloatingPanel
    let gap: CGFloat
    var openSettings: @MainActor () -> Void = { SettingsWindow.shared.show(activating: true) }
    @State var pointing = false
    @State private var look = GearLook()

    private static let displayOptions = NSWorkspace.shared.notificationCenter
        .publisher(for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)

    var body: some View {
        HStack(spacing: gap) {
            if let week = panel.weekStats {
                WeekWidget(panel: panel, row: week).mask { besidePill }
            } else {
                Spacer(minLength: 0)
            }
            PanelSettingsGear(panel: panel, look: look, open: openSettings, hovering: $pointing)
        }
        .onReceive(Self.displayOptions) { _ in look = GearLook() }
    }

    private var besidePill: some View {
        let open = pointing && look.seesThrough, (x1, y1, x2, y2) = SettingsRing.easing
        let covered = SettingsRingView.openWidth(CandidateView.settingsWord) - SettingsRing.side - gap
        return HStack(spacing: 0) {
            Rectangle()
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: open ? SettingsRing.fade : 0)
            Color.clear.frame(width: open ? covered : 0)
        }
        .animation(look.moves ? .timingCurve(x1, y1, x2, y2, duration: SettingsRing.opening) : nil, value: open)
        .id(look.moves)
    }
}

@MainActor
struct GearLook {
    var seesThrough = CandidateView.seesThrough
    var moves = !CandidateView.reducesMotion
}

struct PanelSettingsGear: View {
    let panel: FloatingPanel
    let look: GearLook
    let open: @MainActor () -> Void
    @Binding var hovering: Bool
    @ObservedObject var news = NewFeatures.shared

    var body: some View {
        Button(PanelAccessibility.settingsLabel) { panel.click { open() } }
            .buttonStyle(GearStyle(ring: look.seesThrough, moves: look.moves, open: hovering))
            .onHover { hovering = $0 }
            .overlay(alignment: .topTrailing) { if !news.marked.isEmpty { NewDot().offset(x: 1, y: -1).allowsHitTesting(false) } }
            .accessibilityLabel(NewMark.spoken(PanelAccessibility.settingsLabel, !news.marked.isEmpty))
            .help(PanelAccessibility.settingsLabel)
            .padding(.leading, look.seesThrough && hovering ? SettingsRing.side - SettingsRingView.openWidth(CandidateView.settingsWord) : 0)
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
        Color.clear.frame(width: open ? SettingsRingView.openWidth(word) : SettingsRing.side, height: SettingsRing.side)
            .overlay(alignment: .trailing) {
                RingPicture(word: word, dark: scheme == .dark, moves: moves, open: open, pressed: pressed)
                    .frame(width: size.width, height: size.height).offset(x: SettingsRing.room).allowsHitTesting(false)
            }
            .contentShape(Capsule())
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
