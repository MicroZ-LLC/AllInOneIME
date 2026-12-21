import AllInOneIMECore
import AppKit

extension CandidateView {
    static var inks: [TintKey: NSColor] = [:]

    static func readableInk(_ ink: NSColor, over highlight: NSColor, accent: NSColor, dark: Bool) -> NSColor {
        let key = tintKey(accent, dark: dark)
        if let made = inks[key] { return made }
        let target: NSColor = dark ? .white : .black
        var made = target
        for step in stride(from: CGFloat(0), through: 1, by: 0.05) {
            let candidate = step == 0 ? ink : ink.blended(withFraction: step, of: target) ?? ink
            if candidate.contrastRatio(over: highlight) >= Metrics.readableContrast {
                made = candidate
                break
            }
        }
        inks[key] = made
        return made
    }

    static func tintKey(_ accent: NSColor, dark: Bool) -> TintKey {
        TintKey(accent: [accent.redComponent, accent.greenComponent, accent.blueComponent], dark: dark)
    }

    func drawRow(_ row: PanelModel.Row, index: Int, layout: RowLayout, dark: Bool) {
        if let chatLook, row.chatLine != nil { return chatLook.drawRow(self, row, index: index, layout: layout, dark: dark) }
        let highlighted = index == model.highlighted
        let placed = placedRow(index)
        drawLabel(row, layout: layout, highlighted: highlighted, scale: placed?.parts.scale ?? 1, dark: dark)
        if icons.indices.contains(index), let icon = icons[index], let frame = layout.iconFrame { Self.draw(icon, in: frame, dark: dark) }
        if let parts = layout.parts, let placed {
            drawFirstLine(row, parts: parts, placed: placed, layout: layout, highlighted: highlighted)
        } else {
            drawWholeText(row, layout: layout, highlighted: highlighted)
        }
        guard !model.horizontal else { return }
        drawTrailing(row, layout: layout, highlighted: highlighted, dark: dark)
    }

    func drawnFrame(_ layout: RowLayout) -> NSRect {
        layout.header ? NSRect(x: layout.frame.minX, y: layout.frame.minY, width: layout.frame.width, height: layout.frame.height + Metrics.headerRowGap) : layout.frame
    }

    private func drawLabel(_ row: PanelModel.Row, layout: RowLayout, highlighted: Bool, scale: CGFloat, dark: Bool) {
        let accent = NSColor.controlAccentColor
        if layout.header {
            if layout.labelFrame.width > 0 { Self.drawSymbol("arrow.turn.down.left", in: layout.labelFrame, pointSize: 11, color: .secondaryLabelColor, dark: dark) }
            let lineY = layout.frame.maxY + Metrics.headerRowGap / 2
            Self.hairline(y: lineY - 0.25, from: layout.frame.minX + Metrics.rowInsetX, to: layout.frame.maxX - Metrics.rowInsetX)
            return
        }
        guard !row.label.isEmpty else { return }
        let centre = NSPoint(x: layout.labelFrame.midX, y: layout.labelFrame.midY)
        Self.scaling(scale, about: centre) {
            if Self.isKey(row.label) {
                let fill = highlighted ? accent : NSColor.labelColor.withAlphaComponent(dark ? 0.1 : 0.06)
                Self.drawKeycap(row.label, in: layout.labelFrame, font: Fonts.label, radius: Metrics.keycapRadius, fill: fill,
                                textColor: highlighted ? .white : .secondaryLabelColor)
            } else {
                let mark = NSAttributedString(string: row.label, attributes: [.font: Fonts.label, .foregroundColor: NSColor.secondaryLabelColor])
                let size = mark.size()
                mark.draw(at: NSPoint(x: centre.x - size.width / 2, y: centre.y - size.height / 2))
            }
        }
    }

    private func drawFirstLine(_ row: PanelModel.Row, parts: RowParts, placed: PlacedRow, layout: RowLayout, highlighted: Bool) {
        let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
        let text = primaryText(row, header: layout.header, selected: highlighted)
        let width = highlighted ? parts.selectedWidth : parts.regularWidth
        let left = parts.centred ? placed.anchor.x - width / 2 : layout.textFrame.minX
        let box = NSRect(x: left, y: layout.textFrame.minY, width: ceil(width) + 4, height: ceil(parts.line.height) + 4)
        Self.scaling(placed.parts.scale, about: placed.anchor) { text.draw(with: box, options: options) }
        if let rect = placed.parts.description, let shown = placed.parts.descriptionText {
            commentText(shown).draw(with: NSRect(x: rect.minX, y: rect.minY, width: rect.width + 4, height: rect.height + 4), options: options)
        }
        if let second = secondText(layout.drawn ?? row, header: layout.header) {
            second.draw(with: NSRect(x: layout.textFrame.minX, y: layout.textFrame.minY + parts.line.height, width: Metrics.maxTextWidth,
                                     height: parts.secondHeight + 4), options: options)
        }
    }

    private func drawWholeText(_ row: PanelModel.Row, layout: RowLayout, highlighted: Bool) {
        let text = rowText(layout.drawn ?? row, header: layout.header, selected: highlighted)
        if let cut = layout.cut {
            Self.fitted(text, width: cut).draw(with: layout.textFrame, options: [.usesLineFragmentOrigin, .usesFontLeading])
        } else {
            text.draw(with: layout.textFrame, options: [.usesLineFragmentOrigin, .usesFontLeading])
        }
    }

    private func drawTrailing(_ row: PanelModel.Row, layout: RowLayout, highlighted: Bool, dark: Bool) {
        let accent = NSColor.controlAccentColor
        let right = layout.frame.maxX - Metrics.rowInsetX
        if layout.header, let action = row.action {
            let word = NSAttributedString(string: action, attributes: [.font: Fonts.comment, .foregroundColor: NSColor.secondaryLabelColor])
            let size = word.size()
            word.draw(at: NSPoint(x: right - size.width, y: layout.lineMidY - size.height / 2))
            let keyWidth = Self.smallKeycapWidth(row.label)
            let key = NSRect(x: right - size.width - 5 - keyWidth, y: (layout.lineMidY - Metrics.smallKeycapHeight / 2).rounded(),
                             width: keyWidth, height: Metrics.smallKeycapHeight)
            Self.drawKeycap(row.label, in: key, font: Fonts.key, radius: 4.5,
                            fill: highlighted ? accent : NSColor.labelColor.withAlphaComponent(dark ? 0.1 : 0.06),
                            textColor: highlighted ? .white : .secondaryLabelColor)
        } else if let tag = row.tag {
            let (fill, ink) = Self.tagColors(tag.tint, dark: dark)
            let label = NSAttributedString(string: tag.text, attributes: [.font: Fonts.tag, .foregroundColor: ink])
            let size = label.size()
            let pill = NSRect(x: right - ceil(size.width) - 2 * Metrics.tagInsetX, y: (layout.lineMidY - Metrics.tagHeight / 2).rounded(),
                              width: ceil(size.width) + 2 * Metrics.tagInsetX, height: Metrics.tagHeight)
            fill.setFill()
            NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2).fill()
            label.draw(at: NSPoint(x: pill.minX + Metrics.tagInsetX, y: pill.midY - size.height / 2))
        } else if highlighted, let action = row.action {
            let keyWidth = Self.smallKeycapWidth("⏎")
            let key = NSRect(x: right - keyWidth, y: (layout.lineMidY - Metrics.smallKeycapHeight / 2).rounded(),
                             width: keyWidth, height: Metrics.smallKeycapHeight)
            Self.drawKeycap("⏎", in: key, font: Fonts.key, radius: 4.5, fill: accent.withAlphaComponent(dark ? 0.22 : 0.12),
                            textColor: ink, stroke: accent.withAlphaComponent(0.45))
            let word = NSAttributedString(string: action, attributes: [.font: Fonts.action, .foregroundColor: ink])
            let size = word.size()
            word.draw(at: NSPoint(x: key.minX - 5 - size.width, y: layout.lineMidY - size.height / 2))
        }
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
            let height = ceil(Fonts.pill.ascender - Fonts.pill.descender)
            text.draw(at: NSPoint(x: pill.frame.minX + Metrics.pillInsetX, y: pill.frame.midY - height / 2))
        }
        if let hint = model.candidatesHint, let first = pills.first {
            let width = Self.hintWidth(hint)
            drawHint(hint, at: NSPoint(x: bounds.width - lineInset - width, y: first.frame.midY), dark: dark)
        }
        let y = side == .below ? frame.maxY + (Metrics.rowInsetY - Metrics.stripGap) / 2 : frame.minY - (Metrics.rowInsetY - Metrics.stripGap) / 2
        Self.hairline(y: y - 0.25, from: lineInset, to: bounds.width - lineInset)
    }

    func drawFooter(dark: Bool) {
        let inset = Metrics.padding + Metrics.rowInsetX
        Self.hairline(y: footerY, from: inset, to: bounds.width - inset)
        let midY = footerY + 1 + Metrics.footerGap + Metrics.smallKeycapHeight / 2
        var right = bounds.width - inset
        if let detail = model.detail {
            let text = NSAttributedString(string: detail, attributes: [.font: Fonts.detail, .foregroundColor: palette.footerColor])
            let size = text.size()
            text.draw(at: NSPoint(x: right - size.width, y: midY - size.height / 2))
            right -= ceil(size.width) + 16
        }
        let parts = footerParts
        if let plain = parts.plain {
            let text = NSAttributedString(string: plain, attributes: [.font: Fonts.footer, .foregroundColor: palette.footerColor])
            text.draw(at: NSPoint(x: inset, y: midY - text.size().height / 2))
            return
        }
        var x = inset
        if let note = parts.note {
            let text = NSAttributedString(string: note, attributes: [.font: Fonts.footer, .foregroundColor: palette.footerColor])
            text.draw(at: NSPoint(x: x, y: midY - text.size().height / 2))
            x = right - (parts.hints.map(Self.hintWidth).reduce(0, +) + CGFloat(max(parts.hints.count - 1, 0)) * Metrics.hintGap)
        }
        for hint in parts.hints {
            drawHint(hint, at: NSPoint(x: x, y: midY), dark: dark)
            x += Self.hintWidth(hint) + Metrics.hintGap
        }
    }

    func drawHint(_ hint: PanelModel.Hint, at origin: NSPoint, dark: Bool) {
        var x = origin.x
        if !hint.key.isEmpty {
            let width = Self.smallKeycapWidth(hint.key)
            let key = NSRect(x: x, y: (origin.y - Metrics.smallKeycapHeight / 2).rounded(), width: width, height: Metrics.smallKeycapHeight)
            Self.drawSmallKeycap(hint.key, in: key, dark: dark)
            x += width + 5
        }
        let text = NSAttributedString(string: hint.text, attributes: [.font: Fonts.footer, .foregroundColor: palette.footerColor])
        text.draw(at: NSPoint(x: x, y: origin.y - text.size().height / 2))
    }

    func drawHandoffTarget(_ target: HandoffTarget, hovered: Bool, dark: Bool) {
        if hovered {
            Self.hoverFill(dark: dark).setFill()
            NSBezierPath(roundedRect: target.targetFrame, xRadius: Metrics.keycapRadius, yRadius: Metrics.keycapRadius).fill()
        }
        if !target.shortcut.isEmpty { Self.drawSmallKeycap(target.shortcut, in: target.keycapFrame, dark: dark) }
        let name = NSAttributedString(string: target.name, attributes: [.font: Fonts.handoff, .foregroundColor: NSColor.labelColor])
        name.draw(at: NSPoint(x: target.keycapFrame.maxX + 5, y: target.targetFrame.midY - name.size().height / 2))
    }

    func drawSelection(_ frame: NSRect, radius: CGFloat) {
        palette.selectedFill.setFill()
        NSBezierPath(roundedRect: frame, xRadius: radius, yRadius: radius).fill()
        guard let border = palette.selectedBorder, palette.selectedBorderWidth > 0 else { return }
        let inset = palette.selectedBorderWidth / 2
        let shape = NSBezierPath(roundedRect: frame.insetBy(dx: inset, dy: inset), xRadius: radius - inset, yRadius: radius - inset)
        shape.lineWidth = palette.selectedBorderWidth
        border.setStroke()
        shape.stroke()
    }

    static func hoverFill(dark: Bool) -> NSColor {
        NSColor.controlAccentColor.withAlphaComponent(dark ? 0.12 : 0.07)
    }

    private static func drawSmallKeycap(_ key: String, in frame: NSRect, dark: Bool) {
        drawKeycap(key, in: frame, font: Fonts.key, radius: 4.5, fill: NSColor.labelColor.withAlphaComponent(dark ? 0.06 : 0.03),
                   textColor: .secondaryLabelColor, stroke: NSColor.labelColor.withAlphaComponent(dark ? 0.28 : 0.2))
    }

    static func drawKeycap(_ key: String, in frame: NSRect, font: NSFont, radius: CGFloat, fill: NSColor, textColor: NSColor,
                                   stroke: NSColor? = nil) {
        let shape = NSBezierPath(roundedRect: frame.insetBy(dx: 0.25, dy: 0.25), xRadius: radius, yRadius: radius)
        fill.setFill()
        shape.fill()
        if let stroke {
            stroke.setStroke()
            shape.lineWidth = 0.5
            shape.stroke()
        }
        let text = NSAttributedString(string: key, attributes: [.font: font, .foregroundColor: textColor])
        let size = text.size()
        text.draw(at: NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2))
    }

    static func hairline(y: CGFloat, from left: CGFloat, to right: CGFloat) {
        NSColor.separatorColor.setFill()
        NSRect(x: left, y: y, width: right - left, height: 0.5).fill()
    }

    private static func tagColors(_ tint: String, dark: Bool) -> (fill: NSColor, ink: NSColor) {
        if let colors = tagColorsMade[TagTint(tint: tint, dark: dark)] { return colors }
        let colors = makeTagColors(tint, dark: dark)
        tagColorsMade[TagTint(tint: tint, dark: dark)] = colors
        return colors
    }

    private struct TagTint: Hashable {
        var tint: String
        var dark: Bool
    }
    private static var tagColorsMade: [TagTint: (fill: NSColor, ink: NSColor)] = [:]

    private static func makeTagColors(_ tint: String, dark: Bool) -> (fill: NSColor, ink: NSColor) {
        let hue: NSColor? = switch tint {
        case "POLISH": .systemOrange
        case "CONCISE": .systemGreen
        case "FORMAL": .systemIndigo
        default: nil
        }
        guard let hue = hue?.usingColorSpace(.sRGB) else {
            return (NSColor.labelColor.withAlphaComponent(dark ? 0.1 : 0.06), .secondaryLabelColor)
        }
        let ink = dark ? hue.blended(withFraction: 0.3, of: .white) ?? hue : hue.blended(withFraction: 0.42, of: .black) ?? hue
        return (hue.withAlphaComponent(dark ? 0.24 : 0.14), ink)
    }

    private static func drawSymbol(_ name: String, in frame: NSRect, pointSize: CGFloat, color: NSColor, dark: Bool) {
        guard let image = symbol(name, pointSize: pointSize, color: color, dark: dark) else { return }
        let size = image.size
        image.draw(in: NSRect(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2, width: size.width, height: size.height),
                   from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    static func draw(_ icon: Icon, in frame: NSRect, dark: Bool = false) {
        if let path = icon.item, let image = itemIcon(path) {
            image.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            return
        }
        if let path = icon.image, let image = CommandIcons.image(path) {
            let size = image.size
            let scale = size.width > 0 && size.height > 0 ? min(frame.width / size.width, frame.height / size.height) : 1
            let fitted = NSSize(width: size.width * scale, height: size.height * scale)
            let rect = NSRect(x: frame.midX - fitted.width / 2, y: frame.midY - fitted.height / 2, width: fitted.width, height: fitted.height)
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            return
        }
        if let emoji = icon.emoji {
            let text = NSAttributedString(string: emoji, attributes: [.font: NSFont.systemFont(ofSize: frame.height * 0.8)])
            let size = text.size()
            text.draw(at: NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2))
            return
        }
        icon.color.withAlphaComponent(dark ? 0.26 : 0.15).setFill()
        NSBezierPath(roundedRect: frame, xRadius: frame.width * 0.28, yRadius: frame.height * 0.28).fill()
        guard let image = symbol(icon.symbol, pointSize: frame.height * 0.52, color: icon.color, dark: dark, inked: true)
                ?? symbol("command", pointSize: frame.height * 0.52, color: icon.color, dark: dark, inked: true) else { return }
        let size = image.size
        let origin = NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2)
        image.draw(in: NSRect(origin: origin, size: size), from: .zero, operation: .sourceOver, fraction: 1,
                   respectFlipped: true, hints: nil)
    }

    func drawChip(dark: Bool) {
        guard let chip = model.chip, let frames = chipFrames else { return }
        let accent = NSColor.controlAccentColor, radius = frames.whole.height / 2
        accent.withAlphaComponent(dark ? 0.24 : 0.12).setFill()
        NSBezierPath(roundedRect: frames.whole, xRadius: radius, yRadius: radius).fill()
        if let part = hoveredChip {
            accent.withAlphaComponent(dark ? 0.34 : 0.2).setFill()
            NSBezierPath(roundedRect: part == .source ? frames.source : frames.target, xRadius: radius, yRadius: radius).fill()
        }
        let (source, arrow, target) = chipStrings(chip)
        for (text, frame) in [(source, frames.source), (arrow, frames.arrow), (target, frames.target)] {
            let size = text.size()
            text.draw(at: NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2))
        }
    }
}
