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
    @Published private(set) var drops: [CGFloat]?
    private(set) lazy var anchor = NSView()
    private var view: MagicKeyBurstView?

    func play(_ face: MagicKeyFace) { play(from: face, to: face) }

    func play(from old: MagicKeyFace, to new: MagicKeyFace) {
        guard let window = anchor.window, window.isVisible else { return }
        let scale = window.backingScaleFactor
        let burst = MagicKeyBurst(from: old.keys(displayScale: scale), to: new.keys(displayScale: scale), changed: old != new,
                                  calm: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        let view = self.view ?? MagicKeyBurstView(over: anchor, dark: anchor.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua) { [weak self] drops in
            self?.drops = drops
            if drops == nil { self?.view = nil }
        }
        self.view = view
        view.play(burst)
    }

    func stop() { view?.stop() }
}

struct MagicKeyStage<Keys: View>: View {
    @ObservedObject var show: MagicKeyShow
    @ViewBuilder let keys: Keys

    var body: some View {
        keys.environment(\.keyDrops, show.drops).environment(\.keyChangesInBurst, true).background { Anchor(view: show.anchor) }
    }

    private struct Anchor: NSViewRepresentable {
        let view: NSView

        func makeNSView(context: Context) -> NSView { view }
        func updateNSView(_ view: NSView, context: Context) {}
    }
}
