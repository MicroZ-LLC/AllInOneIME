import AllInOneIMECore
import AppKit

extension CandidateView {
    var stripUnderRows: Bool { chatLook != nil && side == .above }

    func layoutPills(_ candidates: String) -> (pills: [(frame: NSRect, label: String, text: String)], width: CGFloat) {
        let hint = model.candidatesHint.map { Metrics.trailingGap + Self.hintWidth($0) } ?? 0
        var x: CGFloat = 0
        var out: [(frame: NSRect, label: String, text: String)] = []
        for item in candidates.components(separatedBy: "   ") where !item.isEmpty {
            let parts = item.split(separator: " ", maxSplits: 1)
            let (label, text) = parts.count == 2 ? (String(parts[0]), String(parts[1])) : ("", item)
            let width = ceil(Self.peakScale * (Metrics.pillInsetX * 2 + Self.pillWidth(label: label, text: text)))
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
        return pillGrown(model.candidatesHighlighted, scale: pillScale(model.candidatesHighlighted))
    }

    func pillGrown(_ index: Int, scale: CGFloat) -> NSRect {
        let slot = pills[index].frame
        return Self.scaled(Self.centred(NSSize(width: slot.width / Self.peakScale, height: slot.height), in: slot), by: scale)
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
            let scale = pillScale(index), grown = pillGrown(index, scale: scale)
            if highlighted {
                drawSelection(grown, radius: 8 * scale)
            } else {
                NSColor.labelColor.withAlphaComponent(dark ? 0.08 : 0.05).setFill()
                NSBezierPath(roundedRect: grown, xRadius: 8 * scale, yRadius: 8 * scale).fill()
            }
            let text = Self.pillText(label: pill.label, text: pill.text, labelColor: highlighted ? ink : palette.pillNumber)
            let content = Self.centred(pillContentSize(pill), in: pill.frame)
            Self.scaling(scale, about: NSPoint(x: pill.frame.midX, y: pill.frame.midY)) {
                Self.onChosenBlock(highlighted) { text.draw(at: content.origin) }
            }
        }
        if let hint = model.candidatesHint, let first = pills.first {
            let width = Self.hintWidth(hint)
            drawHint(hint, at: NSPoint(x: bounds.width - lineInset - width, y: first.frame.midY), dark: dark)
        }
        let y = stripUnderRows ? frame.minY - (Metrics.rowInsetY - Metrics.stripGap) / 2 : frame.maxY + (Metrics.rowInsetY - Metrics.stripGap) / 2
        Self.hairline(y: y - 0.25, from: lineInset, to: bounds.width - lineInset)
    }
}

extension PanelModel {
    var holdsOnlyChip: Bool { chip != nil && self == PanelModel(chip: chip) }
}
