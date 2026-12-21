import AllInOneIMECore
import AppKit

extension CandidateView {
    func layoutPills(_ candidates: String) -> (pills: [(frame: NSRect, label: String, text: String)], width: CGFloat) {
        let hint = model.candidatesHint.map { Metrics.trailingGap + Self.hintWidth($0) } ?? 0
        var x: CGFloat = 0
        var out: [(frame: NSRect, label: String, text: String)] = []
        for item in candidates.components(separatedBy: "   ") where !item.isEmpty {
            let parts = item.split(separator: " ", maxSplits: 1)
            let (label, text) = parts.count == 2 ? (String(parts[0]), String(parts[1])) : ("", item)
            let reserved = ceil(CGFloat(RowMagnification.peak) * Self.pillWidth(label: label, text: text))
            let width = Metrics.pillInsetX * 2 + reserved
            let start = out.isEmpty ? 0 : x + Metrics.pillGap
            guard out.isEmpty || start + width + hint <= Metrics.maxTextWidth else { break }
            out.append((NSRect(x: start, y: 0, width: width, height: Metrics.pillHeight), label, text))
            x = start + width
        }
        return (out, x + hint)
    }

    static func pillText(label: String, text: String, labelColor: NSColor) -> NSAttributedString {
        let out = NSMutableAttributedString()
        if !label.isEmpty {
            out.append(NSAttributedString(string: label, attributes: [.font: Fonts.pillLabel, .foregroundColor: labelColor]))
            out.append(NSAttributedString(string: " ", attributes: [.font: Fonts.pillLabel, .kern: 1.5]))
        }
        out.append(NSAttributedString(string: text, attributes: [.font: Fonts.pill, .foregroundColor: NSColor.labelColor]))
        return out
    }

    var pillFocus: CGFloat? { model.candidates == nil ? nil : pillMotion.position(at: Self.magnifyClock()) }

    func pillScale(_ index: Int) -> CGFloat { Self.magnification(of: index, at: pillFocus) }

    var pillSelectionFrame: NSRect? {
        guard model.candidates != nil, pills.indices.contains(model.candidatesHighlighted) else { return nil }
        return pills[model.candidatesHighlighted].frame
    }

    func pillParts(_ index: Int) -> MagnifiedParts? {
        guard pills.indices.contains(index) else { return nil }
        let pill = pills[index], scale = pillScale(index)
        let size = pillContentSize(pill)
        let shown = Self.scaled(Self.centred(size, in: pill.frame), by: scale)
        return MagnifiedParts(scale: scale, primary: shown, baseline: shown.minY + scale * Fonts.pill.ascender, keycap: nil,
                              description: nil, descriptionText: nil, action: nil)
    }

    private func pillContentSize(_ pill: (frame: NSRect, label: String, text: String)) -> NSSize {
        NSSize(width: Self.pillWidth(label: pill.label, text: pill.text), height: ceil(Fonts.pill.ascender - Fonts.pill.descender))
    }

    func drawPills(in frame: NSRect, dark: Bool) {
        let lineInset = Metrics.padding + Metrics.rowInsetX
        for (index, pill) in pills.enumerated() {
            let highlighted = index == model.candidatesHighlighted
            if highlighted {
                drawSelection(pill.frame, radius: 8)
            } else {
                NSColor.labelColor.withAlphaComponent(dark ? 0.08 : 0.05).setFill()
                NSBezierPath(roundedRect: pill.frame, xRadius: 8, yRadius: 8).fill()
            }
            let text = Self.pillText(label: pill.label, text: pill.text, labelColor: highlighted ? ink : palette.pillNumber)
            let content = Self.centred(pillContentSize(pill), in: pill.frame)
            Self.scaling(pillScale(index), about: NSPoint(x: pill.frame.midX, y: pill.frame.midY)) { text.draw(at: content.origin) }
        }
        if let hint = model.candidatesHint, let first = pills.first {
            let width = Self.hintWidth(hint)
            drawHint(hint, at: NSPoint(x: bounds.width - lineInset - width, y: first.frame.midY), dark: dark)
        }
        let y = side == .below ? frame.maxY + (Metrics.rowInsetY - Metrics.stripGap) / 2 : frame.minY - (Metrics.rowInsetY - Metrics.stripGap) / 2
        Self.hairline(y: y - 0.25, from: lineInset, to: bounds.width - lineInset)
    }
}
