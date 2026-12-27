import AllInOneIMECore
import AllInOneIMEMac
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
    var secondOffset: CGFloat
    var gap = CandidateView.Metrics.descriptionGap
    var followsText = false
    var cut: CGFloat?

    var textWidth: CGFloat {
        max(reserved + (description == nil ? 0 : gap + ceil(descriptionWidth)), secondWidth)
    }
    var textHeight: CGFloat { ceil(secondOffset + secondHeight) }
}

struct PartsKey: Hashable {
    var text: String
    var comment: String
    var second: String
    var lead: String
    var kind: String
    var isComplete: Bool
    var plain: Bool
    var header: Bool
    var limit: CGFloat
    var truncating: Bool
    var note: String
    var bold: [Range<Int>]
    var clipboard: Bool
}

struct MadeParts {
    var parts: RowParts?
}

extension CandidateView {
    static var linesMade: [NSAttributedString: RowLine] = [:]
    static var partsMade: [PartsKey: MadeParts] = [:]

    func primaryText(_ row: PanelModel.Row, header: Bool, selected: Bool) -> NSAttributedString {
        let ink: NSColor = header || row.kind == .original ? quietInk(selected: selected) : .labelColor
        let font = Fonts.text(for: row.kind, selected: selected)
        let text = NSMutableAttributedString()
        if let lead = row.lead {
            text.append(
                NSAttributedString(string: lead + " =  ", attributes: [.font: Fonts.lead, .foregroundColor: quietInk(selected: selected)]))
            let value = row.text.hasPrefix("= ") ? String(row.text.dropFirst(2)) : row.text
            text.append(NSAttributedString(string: value, attributes: [.font: Fonts.value, .foregroundColor: NSColor.labelColor]))
        } else {
            text.append(NSAttributedString(string: row.text, attributes: [.font: font, .foregroundColor: ink]))
            colorChanges(text, of: row.text, marks: row.marks, selected: selected)
        }
        if !row.isComplete {
            text.append(
                NSAttributedString(
                    string: row.text.isEmpty ? "▍" : " ▍", attributes: [.font: font, .foregroundColor: NSColor.tertiaryLabelColor]))
        }
        return text
    }

    func commentText(_ comment: String, selected: Bool = false) -> NSAttributedString {
        NSAttributedString(string: comment, attributes: [.font: Fonts.comment, .foregroundColor: commentInk(selected: selected)])
    }

    func commentInk(selected: Bool) -> NSColor { selected ? palette.selectedComment : palette.rowComment }

    func secondText(_ row: PanelModel.Row, header: Bool, selected: Bool = false) -> NSAttributedString? {
        guard let second = row.secondLine, !second.isEmpty, !header else { return nil }
        return NSAttributedString(string: second, attributes: [.font: Fonts.secondLine, .foregroundColor: commentInk(selected: selected)])
    }

    func rowText(_ row: PanelModel.Row, header: Bool, selected: Bool) -> NSAttributedString {
        let text = NSMutableAttributedString(attributedString: primaryText(row, header: header, selected: selected))
        let comment = shownComment(row, header: header)
        if !comment.isEmpty {
            let glued = "\u{00A0}\u{00A0}" + comment.map(String.init).joined(separator: "\u{2060}")
            text.append(
                NSAttributedString(string: glued, attributes: [.font: Fonts.comment, .foregroundColor: commentInk(selected: selected)]))
        }
        if let note = rewriteNote(row, selected: selected) { text.append(note) }
        if let second = secondText(row, header: header, selected: selected) {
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
        if let known = linesMade[text] { return known }
        if linesMade.count > 400 { linesMade.removeAll(keepingCapacity: true) }
        let made = measuredLine(of: text, font: font)
        linesMade[text] = made
        return made
    }

    private static func measuredLine(of text: NSAttributedString, font: NSFont) -> RowLine {
        let storage = NSTextStorage(attributedString: text)
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: 1_000_000, height: 1_000_000))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        guard layout.numberOfGlyphs > 0 else {
            return RowLine(baseline: ceil(font.ascender), height: ceil(font.ascender - font.descender + font.leading))
        }
        return RowLine(
            baseline: layout.location(forGlyphAt: 0).y, height: layout.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil).height)
    }

    func rowParts(_ row: PanelModel.Row, header: Bool, limit: CGFloat, truncating: Bool) -> RowParts? {
        let comment = shownComment(row, header: header)
        let key = PartsKey(
            text: row.text, comment: comment, second: row.secondLine ?? "", lead: row.lead ?? "", kind: "\(row.kind)",
            isComplete: row.isComplete, plain: row.chatLine == nil, header: header, limit: limit, truncating: truncating,
            note: row.marks?.note ?? "", bold: row.marks.map { $0.changed + $0.warned } ?? [], clipboard: isClipboardList)
        if let known = Self.partsMade[key] { return known.parts }
        if Self.partsMade.count > 400 { Self.partsMade.removeAll(keepingCapacity: true) }
        let made = makeRowParts(row, comment: comment, header: header, limit: limit, truncating: truncating)
        Self.partsMade[key] = MadeParts(parts: made)
        return made
    }

    private func makeRowParts(_ row: PanelModel.Row, comment: String, header: Bool, limit: CGFloat, truncating: Bool) -> RowParts? {
        guard row.chatLine == nil, (row.marks?.note ?? "").isEmpty, !row.text.contains(where: \.isNewline),
            !comment.contains(where: \.isNewline)
        else { return nil }
        let room = limit / Self.peakScale
        let clipboard = isClipboardList && !comment.isEmpty
        let cut = clipboard ? clipboardCut(row, comment: comment, room: room) : nil
        let fit = { (text: NSAttributedString) in cut.map { Self.fitted(text, width: $0) } ?? text }
        let selected = fit(primaryText(row, header: header, selected: true))
        let selectedWidth = selected.size().width
        let reserved = ceil(selectedWidth)
        guard reserved <= room else { return nil }
        let font = row.lead != nil ? Fonts.value : Fonts.text(for: row.kind, selected: true)
        let second = secondText(row, header: header)
        if let second, second.string.contains(where: \.isNewline) || ceil(second.size().width) > room { return nil }
        let secondSize = second.map { Self.measure($0, minHeight: 0) } ?? .zero
        let line = Self.line(of: selected, font: font)
        var parts = RowParts(
            regularWidth: fit(primaryText(row, header: header, selected: false)).size().width, selectedWidth: selectedWidth,
            line: line, reserved: reserved,
            description: nil, descriptionWidth: 0, descriptionLine: RowLine(baseline: 0, height: 0),
            secondWidth: secondSize.width, secondHeight: secondSize.height,
            secondOffset: line.height + (second == nil ? 0 : Metrics.secondLineGap), followsText: clipboard, cut: cut)
        if clipboard { parts.gap = Metrics.clipboardGap }
        guard !comment.isEmpty,
            let description = shownDescription(
                comment, room: room - reserved - parts.gap,
                truncating: truncating)
        else { return parts }
        parts.description = description.string
        parts.descriptionWidth = description.size().width
        parts.descriptionLine = Self.line(of: description, font: Fonts.comment)
        return parts
    }

    private var isClipboardList: Bool { model.rows.contains { $0.fullText != nil } }

    private func clipboardCut(_ row: PanelModel.Row, comment: String, room: CGFloat) -> CGFloat? {
        let left = floor(room - Metrics.clipboardGap - ceil(commentText(comment).size().width))
        return left > 0 && ceil(primaryText(row, header: false, selected: true).size().width) > left ? left : nil
    }

    private func shownDescription(_ comment: String, room: CGFloat, truncating: Bool) -> NSAttributedString? {
        let text = commentText(comment)
        let shown = truncating ? Self.fitted(text, width: room) : text
        return ceil(shown.size().width) <= room ? shown : nil
    }

    func ruleClearance(at y: CGFloat) -> CGFloat {
        let rowsFollow = !model.rows.isEmpty || (model.pending > 0 && !model.transcript)
        return topRuleY == y && rowsFollow && chatLook == nil ? Metrics.ruleClearance : 0
    }

    func layoutSkeletons(top: CGFloat, labelColumn: CGFloat) -> CGFloat {
        let font = Fonts.english
        let height =
            max(ceil(font.ascender - font.descender + font.leading), labelColumn > 0 ? Metrics.keycapSize : 0) + 2 * Metrics.rowInsetY
        var y = top
        for _ in 0..<min(model.pending, Metrics.skeletonBars.count) {
            skeletons.append((NSRect(x: Metrics.padding, y: y, width: 0, height: height), nil, .zero))
            y += height
        }
        return y
    }

    func layoutRow(
        _ row: PanelModel.Row, index: Int, top y: CGFloat, inset: CGFloat, labelWidth: CGFloat,
        columns: (label: CGFloat, icon: CGFloat)
    ) -> (layout: RowLayout, width: CGFloat) {
        let p = Metrics.padding, (labelColumn, iconColumn) = columns
        let header = isHeader(index)
        let parts = rowParts(row, header: header, limit: Metrics.maxTextWidth, truncating: true)
        let font = row.lead != nil ? Fonts.value : Fonts.text(for: row.kind)
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        let trailing = trailingWidth(row, header: header)
        let minHeight = max(lineHeight, iconColumn > 0 ? Metrics.iconSize : 0, labelColumn > 0 ? Metrics.keycapSize : 0)
        let size =
            parts.map { NSSize(width: $0.textWidth, height: max($0.textHeight, minHeight)) }
            ?? Self.measure(rowText(row, header: header, selected: true), minHeight: minHeight)
        let indent = row.lead != nil && row.icon == nil ? 0 : iconColumn
        let beside = max(iconColumn > 0 ? Metrics.iconSize : 0, labelColumn > 0 ? Metrics.keycapSize : 0)
        let insetY = Metrics.rowInsetY + (!header && (parts?.secondHeight ?? 0) > 0 ? Metrics.twoLineExtraInset : 0)
        let textY = y + insetY + (beside > lineHeight && size.height <= beside ? (beside - lineHeight) / 2 : 0)
        let textFrame = NSRect(x: inset + indent, y: textY, width: size.width + 1, height: size.height)
        let midY = textY + lineHeight / 2
        let labelFrame =
            row.label.isEmpty
            ? NSRect.zero
            : NSRect(x: p + Metrics.rowInsetX, y: (midY - Metrics.keycapSize / 2).rounded(), width: labelWidth, height: Metrics.keycapSize)
        let iconFrame = row.icon.map { _ in
            NSRect(x: inset, y: (midY - Metrics.iconSize / 2).rounded(), width: Metrics.iconSize, height: Metrics.iconSize)
        }
        var layout = RowLayout(
            frame: NSRect(x: p, y: y, width: 0, height: size.height + 2 * insetY),
            textFrame: textFrame, labelFrame: labelFrame, iconFrame: iconFrame, lineMidY: midY, header: header,
            parts: parts)
        layout.cut = parts?.cut
        let natural = size.width + indent + (trailing > 0 ? Metrics.trailingGap + trailing : 0)
        guard parts != nil, !header else { return (layout, natural) }
        return (layout, Self.magnifiedWidth(natural, labelColumn: labelColumn))
    }

    private static func magnifiedWidth(_ natural: CGFloat, labelColumn: CGFloat) -> CGFloat {
        let around = 2 * Metrics.rowInsetX + labelColumn
        return max(natural, ceil(peakScale * (natural + around) - 2 * Metrics.magnifyOutset) - around)
    }
}

extension CandidateView.Metrics {
    static let secondLineGap: CGFloat = 2
    static let twoLineExtraInset: CGFloat = 1
    static let clipboardGap: CGFloat = 8
}

extension CandidateView {
    func warningInk(selected: Bool) -> NSColor {
        markInk(MagicKeyPalette.warning(dark: groundIsDark(selected: selected)), selected: selected)
    }

    func changedInk(selected: Bool) -> NSColor {
        markInk(MagicKeyPalette.changed(dark: groundIsDark(selected: selected)), selected: selected)
    }

    private func markInk(_ color: MagicKeyPalette.RGB, selected: Bool) -> NSColor {
        NSColor(
            MagicKeyPalette.legible(
                color, on: rowGrounds(selected: selected),
                minimum: Self.seesThrough ? PanelGround.textContrast : 4.5, dark: groundIsDark(selected: selected)))
    }

    func colorChanges(_ text: NSMutableAttributedString, of said: String, marks: PanelModel.RowMarks?, selected: Bool) {
        guard let marks else { return }
        let new = changedInk(selected: selected)
        for changed in marks.changed {
            guard let range = Self.markRange(changed, in: said) else { continue }
            text.addAttribute(.foregroundColor, value: new, range: range)
            embolden(text, range, selected ? .bold : .semibold)
        }
        guard !marks.warned.isEmpty else { return }
        let warning = warningInk(selected: selected)
        for warned in marks.warned {
            guard let range = Self.markRange(warned, in: said) else { continue }
            text.addAttributes(
                [
                    .foregroundColor: warning, .underlineStyle: NSUnderlineStyle.single.rawValue,
                    .underlineColor: warning,
                ], range: range)
            embolden(text, range, .bold)
        }
    }

    private func embolden(_ text: NSMutableAttributedString, _ range: NSRange, _ weight: NSFont.Weight) {
        text.enumerateAttribute(.font, in: range) { value, part, _ in
            guard let font = value as? NSFont else { return }
            text.addAttribute(.font, value: NSFont.systemFont(ofSize: font.pointSize, weight: weight), range: part)
        }
    }

    func rewriteNote(_ row: PanelModel.Row, selected: Bool) -> NSAttributedString? {
        guard let note = row.marks?.note, !note.isEmpty else { return nil }
        let attributes: [NSAttributedString.Key: Any] = [.font: Fonts.comment, .foregroundColor: warningInk(selected: selected)]
        let shown = Self.fitted(NSAttributedString(string: note, attributes: attributes), width: Metrics.maxTextWidth - 1)
        let whole = shown.string.map { $0 == " " ? "\u{00A0}" : String($0) }.joined(separator: "\u{2060}")
        return NSAttributedString(string: "  " + whole, attributes: attributes)
    }

    private static func markRange(_ range: Range<Int>, in text: String) -> NSRange? {
        guard range.lowerBound >= 0, range.upperBound <= text.count else { return nil }
        let start = text.index(text.startIndex, offsetBy: range.lowerBound), end = text.index(start, offsetBy: range.count)
        return NSRange(start..<end, in: text)
    }
}
