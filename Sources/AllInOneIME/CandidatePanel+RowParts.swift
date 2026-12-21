import AllInOneIMECore
import AppKit

struct RowLine: Equatable {
    var baseline: CGFloat
    var height: CGFloat
}

struct RowParts {
    var regularWidth: CGFloat
    var selectedWidth: CGFloat
    var line: RowLine
    var reserved: CGFloat
    var description: String?
    var descriptionWidth: CGFloat
    var descriptionLine: RowLine
    var secondWidth: CGFloat
    var secondHeight: CGFloat
    var centred: Bool

    var textWidth: CGFloat {
        max(reserved + (description == nil ? 0 : CandidateView.Metrics.descriptionGap + ceil(descriptionWidth)), secondWidth)
    }
    var textHeight: CGFloat { ceil(line.height + secondHeight) }
}

extension CandidateView {
    func primaryText(_ row: PanelModel.Row, header: Bool, selected: Bool) -> NSAttributedString {
        let ink: NSColor = header || row.kind == .original ? .secondaryLabelColor : .labelColor
        let font = Fonts.text(for: row.kind, selected: selected)
        let text = NSMutableAttributedString()
        if let lead = row.lead {
            text.append(NSAttributedString(string: lead + " =  ", attributes: [.font: Fonts.lead, .foregroundColor: NSColor.secondaryLabelColor]))
            let value = row.text.hasPrefix("= ") ? String(row.text.dropFirst(2)) : row.text
            text.append(NSAttributedString(string: value, attributes: [.font: Fonts.value, .foregroundColor: NSColor.labelColor]))
        } else {
            text.append(NSAttributedString(string: row.text, attributes: [.font: font, .foregroundColor: ink]))
        }
        if !row.isComplete {
            text.append(NSAttributedString(string: row.text.isEmpty ? "▍" : " ▍", attributes: [.font: font, .foregroundColor: NSColor.tertiaryLabelColor]))
        }
        return text
    }

    func commentText(_ comment: String) -> NSAttributedString {
        NSAttributedString(string: comment, attributes: [.font: Fonts.comment, .foregroundColor: palette.rowComment])
    }

    func secondText(_ row: PanelModel.Row, header: Bool) -> NSAttributedString? {
        guard let second = row.secondLine, !second.isEmpty, !header else { return nil }
        return NSAttributedString(string: second, attributes: [.font: Fonts.secondLine, .foregroundColor: palette.rowComment])
    }

    func rowText(_ row: PanelModel.Row, header: Bool, selected: Bool) -> NSAttributedString {
        let text = NSMutableAttributedString(attributedString: primaryText(row, header: header, selected: selected))
        let comment = shownComment(row, header: header)
        if !comment.isEmpty {
            let glued = "\u{00A0}\u{00A0}" + comment.map(String.init).joined(separator: "\u{2060}")
            text.append(NSAttributedString(string: glued, attributes: [.font: Fonts.comment, .foregroundColor: palette.rowComment]))
        }
        if let second = secondText(row, header: header) {
            text.append(NSAttributedString(string: "\n"))
            text.append(second)
        }
        return text
    }

    func shownComment(_ row: PanelModel.Row, header: Bool) -> String {
        if header || row.lead != nil || row.commentDescribes { return "" }
        if let second = row.secondLine, !second.isEmpty, row.comment.hasSuffix(second) {
            var rest = String(row.comment.dropLast(second.count))
            if rest.hasSuffix(" · ") { rest.removeLast(3) }
            return rest
        }
        guard let tag = row.tag, row.comment.hasPrefix(tag.text) else { return row.comment }
        let rest = row.comment.dropFirst(tag.text.count)
        return String(rest.hasPrefix(" · ") ? rest.dropFirst(3) : rest)
    }

    static func line(of text: NSAttributedString, font: NSFont) -> RowLine {
        let storage = NSTextStorage(attributedString: text)
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: 1_000_000, height: 1_000_000))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        guard layout.numberOfGlyphs > 0 else {
            return RowLine(baseline: ceil(font.ascender), height: ceil(font.ascender - font.descender + font.leading))
        }
        return RowLine(baseline: layout.location(forGlyphAt: 0).y, height: layout.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil).height)
    }

    func rowParts(_ row: PanelModel.Row, header: Bool, limit: CGFloat, truncating: Bool, centred: Bool = false) -> RowParts? {
        guard row.chatLine == nil, !row.text.contains("\n") else { return nil }
        let selected = primaryText(row, header: header, selected: true)
        let selectedWidth = selected.size().width
        let reserved = ceil(selectedWidth * CGFloat(RowMagnification.peak))
        guard reserved <= limit else { return nil }
        let font = row.lead != nil ? Fonts.value : Fonts.text(for: row.kind, selected: true)
        let second = secondText(row, header: header)
        let secondSize = second.map { Self.measure($0, minHeight: 0) } ?? .zero
        var parts = RowParts(
            regularWidth: primaryText(row, header: header, selected: false).size().width, selectedWidth: selectedWidth,
            line: Self.line(of: selected, font: font), reserved: reserved,
            description: nil, descriptionWidth: 0, descriptionLine: RowLine(baseline: 0, height: 0),
            secondWidth: secondSize.width, secondHeight: secondSize.height, centred: centred)
        let comment = shownComment(row, header: header)
        guard !comment.isEmpty, let description = shownDescription(comment, room: limit - parts.reserved - Metrics.descriptionGap,
                                                                   truncating: truncating) else { return parts }
        parts.description = description.string
        parts.descriptionWidth = description.size().width
        parts.descriptionLine = Self.line(of: description, font: Fonts.comment)
        return parts
    }

    private func shownDescription(_ comment: String, room: CGFloat, truncating: Bool) -> NSAttributedString? {
        let text = commentText(comment)
        let shown = truncating ? Self.fitted(text, width: room) : text
        return ceil(shown.size().width) <= room ? shown : nil
    }

    func layoutRow(_ row: PanelModel.Row, index: Int, top y: CGFloat, inset: CGFloat, labelWidth: CGFloat,
                   columns: (label: CGFloat, icon: CGFloat)) -> (layout: RowLayout, width: CGFloat) {
        let p = Metrics.padding, (labelColumn, iconColumn) = columns
        let header = isHeader(index)
        let parts = rowParts(row, header: header, limit: Metrics.maxTextWidth, truncating: true)
        let font = row.lead != nil ? Fonts.value : Fonts.text(for: row.kind)
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        let trailing = trailingWidth(row, header: header)
        let minHeight = max(lineHeight, iconColumn > 0 ? Metrics.iconSize : 0, labelColumn > 0 ? Metrics.keycapSize : 0)
        let size = parts.map { NSSize(width: $0.textWidth, height: max($0.textHeight, minHeight)) }
            ?? Self.measure(rowText(row, header: header, selected: true), minHeight: minHeight)
        let indent = row.lead != nil && row.icon == nil ? 0 : iconColumn
        let beside = max(iconColumn > 0 ? Metrics.iconSize : 0, labelColumn > 0 ? Metrics.keycapSize : 0)
        let textY = y + Metrics.rowInsetY + (beside > lineHeight && size.height <= beside ? (beside - lineHeight) / 2 : 0)
        let textFrame = NSRect(x: inset + indent, y: textY, width: size.width + 1, height: size.height)
        let midY = textY + lineHeight / 2
        let labelFrame = row.label.isEmpty ? NSRect.zero
            : NSRect(x: p + Metrics.rowInsetX, y: (midY - Metrics.keycapSize / 2).rounded(), width: labelWidth, height: Metrics.keycapSize)
        let iconFrame = row.icon.map { _ in
            NSRect(x: inset, y: (midY - Metrics.iconSize / 2).rounded(), width: Metrics.iconSize, height: Metrics.iconSize)
        }
        let layout = RowLayout(frame: NSRect(x: p, y: y, width: 0, height: size.height + 2 * Metrics.rowInsetY),
                               textFrame: textFrame, labelFrame: labelFrame, iconFrame: iconFrame, lineMidY: midY, header: header,
                               parts: parts)
        return (layout, size.width + indent + (trailing > 0 ? Metrics.trailingGap + trailing : 0))
    }
}
