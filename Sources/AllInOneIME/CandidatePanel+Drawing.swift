import AllInOneIMECore
import AllInOneIMEMac
import AppKit

extension CandidateView {
    struct Palette {
        var rowComment: NSColor
        var pillNumber: NSColor
        var footerColor: NSColor
        var selectedFill: NSColor
        var selectedBorder: NSColor?
        var selectedBorderWidth: CGFloat
        var selectedInk: NSColor
        var selectedComment: NSColor
        var selectedKeycapFill: NSColor
        var quiet: NSColor
    }

    static func palette(appearance: NSAppearance, increaseContrast: Bool) -> Palette {
        let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let fill = NSColor(PanelLight.chosenFill(dark: dark, strong: increaseContrast))
        let ink = NSColor(PanelLight.chosenInk), keycap = NSColor(PanelLight.chosenKeycap)
        guard !increaseContrast else {
            return Palette(
                rowComment: .labelColor, pillNumber: .labelColor, footerColor: .labelColor, selectedFill: fill,
                selectedBorder: .controlAccentColor, selectedBorderWidth: 1, selectedInk: ink, selectedComment: ink,
                selectedKeycapFill: keycap, quiet: .secondaryLabelColor)
        }
        let quiet = seesThrough ? groundedQuiet : quietText
        return Palette(
            rowComment: quiet, pillNumber: quiet, footerColor: quiet, selectedFill: fill, selectedBorder: nil, selectedBorderWidth: 0,
            selectedInk: ink, selectedComment: NSColor(PanelLight.chosenQuiet(dark: dark)), selectedKeycapFill: keycap, quiet: quiet)
    }

    static func onChosenBlock(_ chosen: Bool, _ body: () -> Void) {
        guard chosen, let light = NSAppearance(named: .aqua) else { return body() }
        light.performAsCurrentDrawingAppearance(body)
    }

    func drawRow(_ row: PanelModel.Row, index: Int, layout: RowLayout, dark: Bool) {
        guard !layout.frame.isEmpty else { return }
        let chosen = index == model.highlighted
        Self.onChosenBlock(chosen) { drawRowContent(row, index: index, layout: layout, dark: dark && !chosen) }
        if layout.header { growth(index).drawLeading { drawHeaderRule(layout) } }
    }

    private func drawHeaderRule(_ layout: RowLayout) {
        let lineY = layout.frame.maxY + Metrics.headerRowGap / 2
        Self.hairline(y: lineY - 0.25, from: layout.frame.minX + Metrics.rowInsetX, to: layout.frame.maxX - Metrics.rowInsetX)
    }

    private func drawRowContent(_ row: PanelModel.Row, index: Int, layout: RowLayout, dark: Bool) {
        if let chatLook, row.chatLine != nil { return chatLook.drawRow(self, row, index: index, layout: layout, dark: dark) }
        let highlighted = index == model.highlighted
        let growth = growth(index)
        growth.drawLeading {
            drawLabel(row, layout: layout, highlighted: highlighted, dark: dark)
            if icons.indices.contains(index), let icon = icons[index], let frame = layout.iconFrame {
                Self.draw(icon, in: frame, dark: isDark)
            }
            if layout.parts != nil, let rest = restParts(index) {
                drawFirstLine(row, rest: rest, layout: layout, highlighted: highlighted)
            } else {
                drawWholeText(row, layout: layout, highlighted: highlighted)
            }
        }
        guard !model.horizontal else { return }
        growth.drawTrailing { drawTrailing(row, layout: layout, highlighted: highlighted, dark: dark) }
    }

    func drawnFrame(_ layout: RowLayout) -> NSRect {
        layout.header
            ? NSRect(
                x: layout.frame.minX, y: layout.frame.minY, width: layout.frame.width, height: layout.frame.height + Metrics.headerRowGap)
            : layout.frame
    }

    private func drawLabel(_ row: PanelModel.Row, layout: RowLayout, highlighted: Bool, dark: Bool) {
        if layout.header {
            if layout.labelFrame.width > 0 {
                Self.drawSymbol(
                    "arrow.turn.down.left", in: layout.labelFrame, pointSize: 11, color: quietInk(selected: highlighted), dark: dark)
            }
            return
        }
        guard !row.label.isEmpty else { return }
        if Self.isKey(row.label) {
            let fill = highlighted ? palette.selectedKeycapFill : NSColor.labelColor.withAlphaComponent(dark ? 0.1 : 0.06)
            Self.drawKeycap(
                row.label, in: layout.labelFrame, font: Fonts.label, radius: Metrics.keycapRadius, fill: fill,
                textColor: highlighted ? .white : Self.quietNow)
        } else {
            let mark = NSAttributedString(
                string: row.label, attributes: [.font: Fonts.label, .foregroundColor: quietInk(selected: highlighted)])
            let size = mark.size()
            mark.draw(at: NSPoint(x: layout.labelFrame.midX - size.width / 2, y: layout.labelFrame.midY - size.height / 2))
        }
    }

    private func drawFirstLine(_ row: PanelModel.Row, rest: MagnifiedParts, layout: RowLayout, highlighted: Bool) {
        let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
        let whole = primaryText(row, header: layout.header, selected: highlighted)
        let text = layout.cut.map { Self.fitted(whole, width: $0) } ?? whole
        let box = NSRect(
            x: rest.primary.minX, y: rest.primary.minY, width: ceil(rest.primary.width) + 4, height: ceil(rest.primary.height) + 4)
        text.draw(with: box, options: options)
        if let rect = rest.description, let shown = rest.descriptionText {
            commentText(shown, selected: highlighted).draw(
                with: NSRect(x: rect.minX, y: rect.minY, width: rect.width + 4, height: rect.height + 4), options: options)
        }
        if let rect = rest.secondLine, let second = secondText(layout.drawn ?? row, header: layout.header, selected: highlighted) {
            second.draw(with: NSRect(x: rect.minX, y: rect.minY, width: Metrics.maxTextWidth, height: rect.height + 4), options: options)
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
        let right = layout.frame.maxX - Metrics.rowInsetX
        if layout.header, let action = row.action {
            let word = NSAttributedString(
                string: action, attributes: [.font: Fonts.comment, .foregroundColor: quietInk(selected: highlighted)])
            let size = word.size()
            word.draw(at: NSPoint(x: right - size.width, y: layout.lineMidY - size.height / 2))
            let keyWidth = Self.smallKeycapWidth(row.label)
            let key = NSRect(
                x: right - size.width - 5 - keyWidth, y: (layout.lineMidY - Metrics.smallKeycapHeight / 2).rounded(),
                width: keyWidth, height: Metrics.smallKeycapHeight)
            Self.drawKeycap(
                row.label, in: key, font: Fonts.key, radius: 4.5,
                fill: highlighted ? palette.selectedKeycapFill : NSColor.labelColor.withAlphaComponent(dark ? 0.1 : 0.06),
                textColor: highlighted ? .white : Self.quietNow)
        } else if let tag = row.tag {
            let (fill, ink) = tagColors(tag.tint, selected: highlighted, dark: dark)
            let label = NSAttributedString(string: tag.text, attributes: [.font: Fonts.tag, .foregroundColor: ink])
            let size = label.size()
            let pill = NSRect(
                x: right - ceil(size.width) - 2 * Metrics.tagInsetX, y: (layout.lineMidY - Metrics.tagHeight / 2).rounded(),
                width: ceil(size.width) + 2 * Metrics.tagInsetX, height: Metrics.tagHeight)
            fill.setFill()
            NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2).fill()
            label.draw(at: NSPoint(x: pill.minX + Metrics.tagInsetX, y: pill.midY - size.height / 2))
        } else if highlighted, let action = row.action {
            let keyWidth = Self.smallKeycapWidth("⏎")
            let key = NSRect(
                x: right - keyWidth, y: (layout.lineMidY - Metrics.smallKeycapHeight / 2).rounded(),
                width: keyWidth, height: Metrics.smallKeycapHeight)
            Self.drawKeycap(
                "⏎", in: key, font: Fonts.key, radius: 4.5, fill: ink.withAlphaComponent(0.08), textColor: ink,
                stroke: ink.withAlphaComponent(0.3))
            let word = NSAttributedString(string: action, attributes: [.font: Fonts.action, .foregroundColor: ink])
            let size = word.size()
            word.draw(at: NSPoint(x: key.minX - 5 - size.width, y: layout.lineMidY - size.height / 2))
        }
    }

    static func accentInk(dark: Bool) -> NSColor {
        let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .controlAccentColor
        return dark ? accent.blended(withFraction: 0.25, of: .white) ?? accent : accent.blended(withFraction: 0.2, of: .black) ?? accent
    }

    func drawFooter(dark: Bool) {
        let inset = Metrics.padding + Metrics.rowInsetX
        Self.hairline(y: footerY, from: inset, to: bounds.width - inset)
        let midY = footerY + 1 + Metrics.footerGap + Metrics.smallKeycapHeight / 2
        drawSettingsButton(dark: dark)
        var right = settingsFrame.map { $0.minX - SettingsButtonMetrics.gap } ?? bounds.width - inset
        if let more = model.detailHint {
            drawHint(more, at: NSPoint(x: right - Self.hintWidth(more), y: midY), dark: dark)
            right -= Self.hintWidth(more) + 16
        } else if let detail = model.detail {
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
        NSColor(white: dark ? 1 : 0, alpha: dark ? PanelLight.hover.dark : PanelLight.hover.light)
    }

    private static func drawSmallKeycap(_ key: String, in frame: NSRect, dark: Bool) {
        drawKeycap(
            key, in: frame, font: Fonts.key, radius: 4.5, fill: NSColor.labelColor.withAlphaComponent(dark ? 0.06 : 0.03),
            textColor: Self.quietNow, stroke: NSColor.labelColor.withAlphaComponent(dark ? 0.28 : 0.2))
    }

    static func drawKeycap(
        _ key: String, in frame: NSRect, font: NSFont, radius: CGFloat, fill: NSColor, textColor: NSColor,
        stroke: NSColor? = nil
    ) {
        let shape = NSBezierPath(roundedRect: frame.insetBy(dx: 0.25, dy: 0.25), xRadius: radius, yRadius: radius)
        fill.setFill()
        shape.fill()
        if let stroke {
            stroke.setStroke()
            shape.lineWidth = 0.5
            shape.stroke()
        }
        let text = ChordInlineText.attributed(key, font: font, color: textColor)
        let size = text.size()
        text.draw(at: NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2))
    }

    static func hairline(y: CGFloat, from left: CGFloat, to right: CGFloat) {
        NSColor.separatorColor.setFill()
        NSRect(x: left, y: y, width: right - left, height: 0.5).fill()
    }

    private static func drawSymbol(_ name: String, in frame: NSRect, pointSize: CGFloat, color: NSColor, dark: Bool) {
        guard let image = symbol(name, pointSize: pointSize, color: color, dark: dark) else { return }
        let size = image.size
        image.draw(
            in: NSRect(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2, width: size.width, height: size.height),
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
            let rect = NSRect(
                x: frame.midX - fitted.width / 2, y: frame.midY - fitted.height / 2, width: fitted.width, height: fitted.height)
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            return
        }
        if let emoji = icon.emoji {
            let text = NSAttributedString(
                string: emoji, attributes: [.font: NSFont.systemFont(ofSize: frame.height * 0.8), .foregroundColor: NSColor.labelColor])
            let size = text.size()
            text.draw(at: NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2))
            return
        }
        let tone = icon.lightTone(dark: dark), ink = NSColor(tone.ink)
        NSColor(tone.ground).setFill()
        NSBezierPath(roundedRect: frame, xRadius: frame.width * 0.28, yRadius: frame.height * 0.28).fill()
        guard
            let image = symbol(icon.symbol, pointSize: frame.height * 0.52, color: ink, dark: dark, cutOut: true)
                ?? symbol("command", pointSize: frame.height * 0.52, color: ink, dark: dark, cutOut: true)
        else { return }
        let size = image.size
        let origin = NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2)
        image.draw(
            in: NSRect(origin: origin, size: size), from: .zero, operation: .sourceOver, fraction: 1,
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
