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

    static let quietText = NSColor(name: "AllInOneIMEQuietText") { appearance in
        let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        var secondary = NSColor.gray
        appearance.performAsCurrentDrawingAppearance {
            secondary = NSColor.secondaryLabelColor.usingColorSpace(.sRGB) ?? .gray
        }
        let white = dark ? 0.16 : 0.995, alpha = Double(secondary.alphaComponent)
        let over = { (channel: CGFloat) in Double(channel) * alpha + white * (1 - alpha) }
        let start = MagicKeyPalette.RGB(red: over(secondary.redComponent), green: over(secondary.greenComponent), blue: over(secondary.blueComponent))
        let ink = MagicKeyPalette.legible(start, on: MagicKeyPalette.quietBackdrops(dark: dark), minimum: 4.5, dark: dark)
        return NSColor(srgbRed: ink.red, green: ink.green, blue: ink.blue, alpha: 1)
    }

    static var quietProbe: NSColor?
    static var quietNow: NSColor { quietProbe ?? (increasesContrast ? .secondaryLabelColor : quietText) }

    static func palette(appearance: NSAppearance, increaseContrast: Bool) -> Palette {
        let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        var accent = NSColor.controlAccentColor, panel = background, ink = accent, secondary = NSColor.secondaryLabelColor
        appearance.performAsCurrentDrawingAppearance {
            accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .systemBlue
            panel = background.usingColorSpace(.sRGB) ?? .white
            ink = accentInk(dark: dark)
            secondary = NSColor.secondaryLabelColor.usingColorSpace(.sRGB) ?? .gray
        }
        let tint = selectionTint(accent: accent, background: panel, dark: dark)
        let keycap = shaded(accent, role: 2, accent: accent, dark: dark, step: 0.02, toward: .black) {
            NSColor.white.contrastRatio(over: $0) >= Metrics.selectedContrast
        }
        guard increaseContrast else {
            let highlight = panel.withAlphaComponent(1).blended(withFraction: tint.alpha, of: tint.color) ?? panel
            let comment = highlight.blended(withFraction: secondary.alphaComponent, of: secondary.withAlphaComponent(1)) ?? secondary
            let quiet = Self.quietProbe ?? quietText
            return Palette(rowComment: quiet, pillNumber: quiet, footerColor: quiet,
                           selectedFill: tint.color.withAlphaComponent(tint.alpha), selectedBorder: nil, selectedBorderWidth: 0,
                           selectedInk: readableInk(ink, over: highlight, accent: accent, dark: dark),
                           selectedComment: shaded(comment, role: 1, accent: accent, dark: dark, step: 0.02) {
                               $0.contrastRatio(over: highlight) >= Metrics.selectedContrast
                           }, selectedKeycapFill: keycap, quiet: quiet)
        }
        let solid = panel.withAlphaComponent(1).blended(withFraction: min(tint.alpha + 0.15, 0.7), of: tint.color) ?? tint.color
        return Palette(rowComment: .labelColor, pillNumber: .labelColor, footerColor: .labelColor, selectedFill: solid, selectedBorder: .controlAccentColor,
                       selectedBorderWidth: 1, selectedInk: .labelColor, selectedComment: .labelColor, selectedKeycapFill: keycap,
                       quiet: .secondaryLabelColor)
    }

    static func selectionTint(accent: NSColor, background: NSColor, dark: Bool) -> (color: NSColor, alpha: CGFloat) {
        let key = tintKey(accent, dark: dark)
        if let tint = tints[key] { return tint }
        var tint = (color: accent, alpha: CGFloat(0.5))
        search: for shade in stride(from: CGFloat(0), through: 0.9, by: 0.1) {
            let color = shade == 0 ? accent : accent.blended(withFraction: shade, of: dark ? .white : .black) ?? accent
            for alpha in stride(from: dark ? CGFloat(0.28) : 0.14, through: 0.5, by: 0.01)
            where color.withAlphaComponent(alpha).contrastRatio(over: background) >= 1.6 {
                tint = (color, alpha)
                break search
            }
        }
        tints[key] = tint
        return tint
    }

    struct TintKey: Hashable {
        var accent: [CGFloat]
        var dark: Bool
        var role = 0
    }
    static var tints: [TintKey: (color: NSColor, alpha: CGFloat)] = [:]
    static var inks: [TintKey: NSColor] = [:]

    static func readableInk(_ ink: NSColor, over highlight: NSColor, accent: NSColor, dark: Bool) -> NSColor {
        shaded(ink, role: 0, accent: accent, dark: dark, step: 0.05) { $0.contrastRatio(over: highlight) >= Metrics.readableContrast }
    }

    static func shaded(_ base: NSColor, role: Int, accent: NSColor, dark: Bool, step: CGFloat, toward: NSColor? = nil,
                       reaches: (NSColor) -> Bool) -> NSColor {
        let key = tintKey(accent, dark: dark, role: role)
        if let made = inks[key] { return made }
        let target = toward ?? (dark ? .white : .black)
        var made = target
        for fraction in stride(from: CGFloat(0), through: 1, by: step) {
            let candidate = fraction == 0 ? base : base.blended(withFraction: fraction, of: target) ?? base
            if reaches(candidate) {
                made = candidate
                break
            }
        }
        inks[key] = made
        return made
    }

    static func tintKey(_ accent: NSColor, dark: Bool, role: Int = 0) -> TintKey {
        TintKey(accent: [accent.redComponent, accent.greenComponent, accent.blueComponent], dark: dark, role: role)
    }

    func drawRow(_ row: PanelModel.Row, index: Int, layout: RowLayout, dark: Bool) {
        guard !layout.frame.isEmpty else { return }
        if let chatLook, row.chatLine != nil { return chatLook.drawRow(self, row, index: index, layout: layout, dark: dark) }
        let highlighted = index == model.highlighted
        let growth = growth(index)
        growth.drawLeading {
            drawLabel(row, layout: layout, highlighted: highlighted, dark: dark)
            if icons.indices.contains(index), let icon = icons[index], let frame = layout.iconFrame { Self.draw(icon, in: frame, dark: dark) }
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
        layout.header ? NSRect(x: layout.frame.minX, y: layout.frame.minY, width: layout.frame.width, height: layout.frame.height + Metrics.headerRowGap) : layout.frame
    }

    private func drawLabel(_ row: PanelModel.Row, layout: RowLayout, highlighted: Bool, dark: Bool) {
        if layout.header {
            if layout.labelFrame.width > 0 { Self.drawSymbol("arrow.turn.down.left", in: layout.labelFrame, pointSize: 11, color: Self.quietNow, dark: dark) }
            let lineY = layout.frame.maxY + Metrics.headerRowGap / 2
            Self.hairline(y: lineY - 0.25, from: layout.frame.minX + Metrics.rowInsetX, to: layout.frame.maxX - Metrics.rowInsetX)
            return
        }
        guard !row.label.isEmpty else { return }
        if Self.isKey(row.label) {
            let fill = highlighted ? palette.selectedKeycapFill : NSColor.labelColor.withAlphaComponent(dark ? 0.1 : 0.06)
            Self.drawKeycap(row.label, in: layout.labelFrame, font: Fonts.label, radius: Metrics.keycapRadius, fill: fill,
                            textColor: highlighted ? .white : Self.quietNow)
        } else {
            let mark = NSAttributedString(string: row.label, attributes: [.font: Fonts.label, .foregroundColor: Self.quietNow])
            let size = mark.size()
            mark.draw(at: NSPoint(x: layout.labelFrame.midX - size.width / 2, y: layout.labelFrame.midY - size.height / 2))
        }
    }

    private func drawFirstLine(_ row: PanelModel.Row, rest: MagnifiedParts, layout: RowLayout, highlighted: Bool) {
        let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
        let whole = primaryText(row, header: layout.header, selected: highlighted)
        let text = layout.cut.map { Self.fitted(whole, width: $0) } ?? whole
        let box = NSRect(x: rest.primary.minX, y: rest.primary.minY, width: ceil(rest.primary.width) + 4, height: ceil(rest.primary.height) + 4)
        text.draw(with: box, options: options)
        if let rect = rest.description, let shown = rest.descriptionText {
            commentText(shown, selected: highlighted).draw(with: NSRect(x: rect.minX, y: rect.minY, width: rect.width + 4, height: rect.height + 4), options: options)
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
        let accent = NSColor.controlAccentColor
        let right = layout.frame.maxX - Metrics.rowInsetX
        if layout.header, let action = row.action {
            let word = NSAttributedString(string: action, attributes: [.font: Fonts.comment, .foregroundColor: Self.quietNow])
            let size = word.size()
            word.draw(at: NSPoint(x: right - size.width, y: layout.lineMidY - size.height / 2))
            let keyWidth = Self.smallKeycapWidth(row.label)
            let key = NSRect(x: right - size.width - 5 - keyWidth, y: (layout.lineMidY - Metrics.smallKeycapHeight / 2).rounded(),
                             width: keyWidth, height: Metrics.smallKeycapHeight)
            Self.drawKeycap(row.label, in: key, font: Fonts.key, radius: 4.5,
                            fill: highlighted ? palette.selectedKeycapFill : NSColor.labelColor.withAlphaComponent(dark ? 0.1 : 0.06),
                            textColor: highlighted ? .white : Self.quietNow)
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
        NSColor.controlAccentColor.withAlphaComponent(dark ? 0.12 : 0.07)
    }

    private static func drawSmallKeycap(_ key: String, in frame: NSRect, dark: Bool) {
        drawKeycap(key, in: frame, font: Fonts.key, radius: 4.5, fill: NSColor.labelColor.withAlphaComponent(dark ? 0.06 : 0.03),
                   textColor: Self.quietNow, stroke: NSColor.labelColor.withAlphaComponent(dark ? 0.28 : 0.2))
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
        let text = ChordInlineText.attributed(key, font: font, color: textColor)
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
            return (NSColor.labelColor.withAlphaComponent(dark ? 0.1 : 0.06), Self.quietNow)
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
            let text = NSAttributedString(string: emoji, attributes: [.font: NSFont.systemFont(ofSize: frame.height * 0.8), .foregroundColor: NSColor.labelColor])
            let size = text.size()
            text.draw(at: NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2))
            return
        }
        let panel = NSColor(white: 0.995, alpha: 1)
        let tile = dark ? icon.color.withAlphaComponent(0.26) : panel.blended(withFraction: 0.15, of: icon.color) ?? icon.color.withAlphaComponent(0.15)
        tile.setFill()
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

extension CandidateView.Metrics {
    static let selectedContrast: CGFloat = 4.8
}
