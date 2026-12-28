import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

struct MagicKeyFace: Equatable {
    var chord: KeyShortcut?
    var trigger: String

    @MainActor
    func keys(displayScale: CGFloat) -> [MagicKeyBurst.Key] {
        let height = MagicKeyLayout.cardKeyHeight, weight = KeyCap.weight(size: height, displayScale: displayScale)
        let symbols = chord.map { MagicChord.keys($0, language: UIText.language) } ?? [trigger]
        var left = MagicKeyLayout.platePadding
        return symbols.enumerated().map { index, symbol in
            let isSpace = chord?.usage == 0x2C && index == symbols.count - 1
            let cap = CGRect(x: left, y: MagicKeyLayout.platePadding, width: MagicKeyLayout.keyWidth(height: height, isSpace: isSpace), height: height)
            left = cap.maxX + MagicKeyLayout.keyGap(height: height)
            return MagicKeyBurst.Key(cap: cap, legend: KeyLegend.alone(symbol, keySize: height, width: cap.width, weight: weight).cgPath)
        }
    }
}

@MainActor
final class MagicKeyShow: ObservableObject {
    @Published private(set) var moment: MagicKeyBurst.Moment?
    private(set) lazy var anchor = NSView()
    private(set) lazy var row = MagicKeyRowLight()
    private(set) lazy var stage = MagicKeyStageView()
    private static var last: MagicKeyBurst.Effect?
    private var view: MagicKeyBurstView?

    func play(_ face: MagicKeyFace) { play(from: face, to: face) }

    func play(from old: MagicKeyFace, to new: MagicKeyFace) {
        guard let window = anchor.window, window.isVisible, stage.window === window else { return }
        let scale = window.backingScaleFactor
        let effect = MagicKeyBurst.Effect.next(after: Self.last), keys = new.keys(displayScale: scale)
        let width = (keys.last?.cap.maxX ?? 0) + MagicKeyLayout.platePadding
        let burst = MagicKeyBurst(from: old.keys(displayScale: scale), to: keys, changed: old != new,
                                  calm: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, effect: effect,
                                  reach: row.reach(besidePlateOf: width))
        Self.last = effect
        let dark = anchor.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let view = self.view ?? MagicKeyBurstView(over: anchor, on: stage, row: row, dark: dark) { [weak self] moment in
            self?.moment = moment
            if moment == nil { self?.view = nil }
        }
        self.view = view
        view.play(burst)
    }

    func stop() { view?.stop() }
}

struct MagicKeySpot<Keys: View>: View {
    @ObservedObject var show: MagicKeyShow
    @ViewBuilder let keys: Keys

    var body: some View {
        keys
            .environment(\.keyDrops, show.moment?.drops)
            .environment(\.keyChangesInBurst, true)
            .background { PlacedView(view: show.anchor) }
    }
}

struct MagicKeyWords<Words: View>: View {
    @ObservedObject var show: MagicKeyShow
    @ViewBuilder let words: Words
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        words.overlay {
            if let sweeps = show.moment?.sweeps, !sweeps.isEmpty {
                GeometryReader { place in
                    Color.magicKey { MagicKeyPalette.litText(dark: $0) }
                        .mask { words.environment(\.isLightOnWords, true).buttonStyle(UnlitButtonStyle()) }
                        .mask {
                            ZStack {
                                ForEach(sweeps.indices, id: \.self) { index in
                                    light(sweeps[index], before: place.frame(in: .named(MagicKeyRowSpace.name)).minX, width: place.size.width)
                                }
                            }
                        }
                        .shadow(color: scheme == .dark ? Color.magicKey { MagicKeyPalette.litTextGlow(dark: $0) } : .clear, radius: 4)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }

    private func light(_ sweep: MagicKeyBurst.Sweep, before start: CGFloat, width: CGFloat) -> LinearGradient {
        let first = sweep.stops.first?.offset ?? 0, length = max((sweep.stops.last?.offset ?? 0) - first, 1), from = sweep.front + first - start
        let stops = sweep.stops.map { Gradient.Stop(color: .black.opacity($0.strength), location: ($0.offset - first) / length) }
        return LinearGradient(stops: stops, startPoint: UnitPoint(x: from / max(width, 1), y: 0.5), endPoint: UnitPoint(x: (from + length) / max(width, 1), y: 0.5))
    }
}

private struct UnlitButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.hidden() }
}

private struct PageMagicKeyShow: EnvironmentKey {
    static let defaultValue: MagicKeyShow? = nil
}

extension EnvironmentValues {
    var magicKeyShow: MagicKeyShow? {
        get { self[PageMagicKeyShow.self] }
        set { self[PageMagicKeyShow.self] = newValue }
    }
}

private struct MagicKeyStage: ViewModifier {
    @State private var show = MagicKeyShow()

    func body(content: Content) -> some View {
        content
            .environment(\.magicKeyShow, show)
            .overlay { PlacedView(view: show.stage).allowsHitTesting(false).accessibilityHidden(true) }
    }
}

private enum MagicKeyRowSpace {
    static let name = "magicKeyRow"
}

extension View {
    func magicKeyStage() -> some View { modifier(MagicKeyStage()) }

    func magicKeyRowLight(_ show: MagicKeyShow) -> some View {
        background {
            PlacedView(view: show.row)
                .padding(.horizontal, -MagicKeyRowLight.overhang.width)
                .padding(.vertical, -MagicKeyRowLight.overhang.height)
        }
        .coordinateSpace(.named(MagicKeyRowSpace.name))
    }
}

private final class ClickThroughView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private struct PlacedView: NSViewRepresentable {
    let view: NSView

    func makeNSView(context: Context) -> NSView {
        let place = ClickThroughView()
        view.frame = place.bounds
        view.autoresizingMask = [.width, .height]
        place.addSubview(view)
        return place
    }

    func updateNSView(_ place: NSView, context: Context) {}
}
