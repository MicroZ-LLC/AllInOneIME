import AllInOneIMEMac
import AppKit
import QuartzCore

extension GhostView {
    private static func struckOut(_ text: String, _ attributes: [NSAttributedString.Key: Any]) -> NSMutableAttributedString {
        let string = NSMutableAttributedString(string: text, attributes: attributes)
        for wrong in TypingFixLine.struckOut(in: text) {
            string.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: NSRange(wrong, in: text))
        }
        return string
    }

    static func fading(_ text: String, _ attributes: [NSAttributedString.Key: Any]) -> NSAttributedString {
        let string = struckOut(text, attributes)
        guard let ink = attributes[.foregroundColor] as? NSColor, CandidateView.seesThrough else { return string }
        let count = text.count
        for (index, at) in text.indices.enumerated() {
            let share = PanelLight.suggestionShare(index, of: count)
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
