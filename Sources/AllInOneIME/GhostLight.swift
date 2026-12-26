import AllInOneIMEMac
import AppKit
import QuartzCore

@MainActor
final class GhostLight {
    private var panel: NSPanel?
    private var shows = false
    private let view = PanelLightView(frame: .zero)

    init() {
        view.displayOptionsChanged = { [weak self] in self?.followDisplayOptions() }
    }

    private func followDisplayOptions() {
        if !CandidateView.seesThrough { return hide() }
        if CandidateView.reducesMotion { view.still() }
    }

    func show(caret: NSRect, around text: NSRect, field: NSRect?, typed: String, below overlay: NSWindow) {
        guard CandidateView.seesThrough, !GhostOverlay.invisible else { return hide() }
        let spill = (caret.height * 0.5).rounded(), lead: CGFloat = 8
        var area = NSRect(x: caret.minX - lead, y: caret.minY - spill, width: max(text.width, caret.height * 5) + lead, height: caret.height + 2 * spill)
        if let field, field.intersects(area) { area = area.intersection(field) }
        let window = panel ?? Self.makePanel(view)
        panel = window
        window.level = overlay.level
        window.setFrame(area, display: false)
        let place = PanelLightView.Place(caret: CGRect(x: caret.minX - area.minX, y: area.maxY - caret.maxY, width: 2, height: caret.height),
                                         reach: .suggesting, ground: .page)
        view.show(place, in: NSRect(origin: .zero, size: area.size), typed: typed, moves: !CandidateView.reducesMotion)
        if !shows, !CandidateView.reducesMotion { view.arrive() }
        shows = true
        resurface(below: overlay)
    }

    func resurface(below overlay: NSWindow) {
        if shows { panel?.order(.below, relativeTo: overlay.windowNumber) }
    }

    func hide() {
        shows = false
        view.still()
        panel?.orderOut(nil)
    }

    private static func makePanel(_ view: NSView) -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = CandidatePanel.behavior
        panel.contentView = NSView()
        panel.contentView?.addSubview(view)
        return panel
    }
}

extension GhostView {
    static func fading(_ text: String, _ attributes: [NSAttributedString.Key: Any]) -> NSAttributedString {
        let string = NSMutableAttributedString(string: text, attributes: attributes)
        guard let ink = attributes[.foregroundColor] as? NSColor, CandidateView.seesThrough else { return string }
        for (index, at) in text.indices.enumerated() {
            let share = PanelLight.suggestionShare(index, of: text.count)
            string.addAttribute(.foregroundColor, value: ink.withAlphaComponent(share), range: NSRange(at...at, in: text))
        }
        return string
    }

    func emerge() {
        wantsLayer = true
        guard let layer, !CandidateView.reducesMotion else { return }
        let reveal = CAGradientLayer()
        reveal.frame = layer.bounds
        (reveal.startPoint, reveal.endPoint) = (CGPoint(x: 0, y: 0.5), CGPoint(x: 1, y: 0.5))
        reveal.colors = [CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 0)]
        reveal.locations = [1, 1.4]
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak layer, weak reveal] in
            if layer?.mask === reveal { layer?.mask = nil }
        }
        let sweep = CABasicAnimation(keyPath: "locations")
        sweep.fromValue = [-0.4, 0]
        sweep.toValue = [1, 1.4]
        sweep.duration = PanelLight.emerging
        sweep.timingFunction = CAMediaTimingFunction(name: .easeOut)
        reveal.add(sweep, forKey: "emerge")
        layer.mask = reveal
        CATransaction.commit()
    }
}
