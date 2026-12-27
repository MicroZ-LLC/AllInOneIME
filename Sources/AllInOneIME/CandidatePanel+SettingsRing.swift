import AllInOneIMECore
import AllInOneIMEMac
import AppKit

extension CandidateView {
    static var settingsWord: String { tr("设置", "Settings") }

    var ringView: SettingsRingView? { subviews.lazy.compactMap { $0 as? SettingsRingView }.first }

    var showsRing: Bool { ringView?.isHidden == false }

    func ringShown(_ shown: Bool) {
        guard shown, settingsFrame != nil else {
            if showsRing { needsDisplay = true }
            ringView?.removeFromSuperview()
            hoveredSettings = false
            return
        }
        let ring = ringView ?? addRing()
        ring.isHidden = !Self.seesThrough
        needsDisplay = true
        placeRing()
    }

    private func addRing() -> SettingsRingView {
        let ring = SettingsRingView(frame: .zero)
        ring.displayOptionsChanged = { [weak self] in self?.ringShown(true) }
        addSubview(ring)
        return ring
    }

    func placeLights() {
        placeLight()
        placeRing()
    }

    func placeRing() {
        guard let ring = ringView else { return }
        guard let button = settingsFrame else { return ringShown(false) }
        guard !ring.isHidden else { return ring.still() }
        ring.frame = SettingsRingView.frame(for: Self.settingsWord, button: button)
        ring.show(Self.settingsWord, dark: isDark, moves: !Self.reducesMotion)
        ring.open(hoveredSettings)
    }

    var openSettingsFrame: NSRect? {
        guard showsRing, hoveredSettings, let button = settingsFrame else { return settingsFrame }
        let width = SettingsRingView.openWidth(Self.settingsWord)
        return NSRect(x: button.midX + SettingsRing.side / 2 - width, y: button.minY, width: width, height: button.height).union(button)
    }

    func settingsHoverChanged() {
        needsDisplay = true
        placeRing()
    }
}
