import AllInOneIMECore
import AllInOneIMEMac
import AppKit

extension CandidateView {
    static var settingsWord: String { tr("设置", "Settings") }

    static var settingsPlaced: (@MainActor (CandidateView) -> Void)?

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
        ring.reachChanged = { [weak self] in self?.needsDisplay = true }
        addSubview(ring)
        return ring
    }

    func placeLights() {
        placeLight()
        placeRing()
    }

    func placeRing() {
        Self.settingsPlaced?(self)
        guard let ring = ringView else { return }
        guard let button = settingsFrame else { return ringShown(false) }
        ring.alphaValue = keptFooter == nil ? 1 : KeptCommandPanel.footerAlpha
        guard !ring.isHidden else { return ring.still() }
        ring.frame = SettingsRingView.frame(for: Self.settingsWord, button: button)
        ring.show(Self.settingsWord, dark: isDark, moves: keptFooter == nil && !Self.reducesMotion)
        ring.open(hoveredSettings)
    }

    var openSettingsFrame: NSRect? {
        guard showsRing, hoveredSettings, let button = settingsFrame else { return settingsFrame }
        let width = SettingsRingView.openWidth(Self.settingsWord)
        return NSRect(x: button.midX + SettingsRing.side / 2 - width, y: button.minY, width: width, height: button.height).union(button)
    }

    func drawFooterBesideSettings(dark: Bool) {
        guard showsRing, let reach = ringView?.reach, reach > 0, let button = settingsFrame, let context = NSGraphicsContext.current?.cgContext else {
            return drawFooter(dark: dark)
        }
        context.saveGState()
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        drawFooter(dark: dark)
        Self.erase(in: context, from: button.minX - reach, to: button.maxX, over: button.minY...button.maxY)
        context.endTransparencyLayer()
        context.restoreGState()
    }

    private static func erase(in context: CGContext, from left: CGFloat, to right: CGFloat, over rows: ClosedRange<CGFloat>) {
        let shades = [CGColor(gray: 0, alpha: 0), CGColor(gray: 0, alpha: 1)] as CFArray
        guard let fade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceGray(), colors: shades, locations: nil) else { return }
        let start = left - SettingsRing.fade
        context.clip(to: CGRect(x: start, y: rows.lowerBound, width: right - start, height: rows.upperBound - rows.lowerBound))
        context.setBlendMode(.destinationOut)
        context.drawLinearGradient(fade, start: CGPoint(x: start, y: 0), end: CGPoint(x: left, y: 0), options: .drawsAfterEndLocation)
    }

    func settingsHoverChanged() {
        needsDisplay = true
        placeRing()
    }
}
