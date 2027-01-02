import AllInOneIMECore
import AppKit

final class PanelNewDot: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        NewMark.color.setFill()
        NSBezierPath(ovalIn: bounds).fill()
    }
}

extension CandidateView {
    func placeNewDot() {
        let shown = subviews.lazy.compactMap { $0 as? PanelNewDot }.first
        guard let button = settingsFrame, !NewFeatures.shared.marked.isEmpty else {
            shown?.removeFromSuperview()
            return
        }
        let dot = shown ?? PanelNewDot()
        dot.frame = NSRect(x: button.maxX - 9, y: button.minY + 1, width: 8, height: 8)
        dot.alphaValue = keptFooter == nil ? 1 : KeptCommandPanel.footerAlpha
        if subviews.last !== dot { addSubview(dot) }
    }
}
