import AllInOneIMECore
import AppKit

/// An `@question` conversation drawn as a chat (`PanelModel.chat`, owner 0.7.8), in the panel's own friendly look: a
/// light header, "你" and "AI" on small badges before what each said, the versions to insert as rows with their number
/// (an earlier round's on one line, quieter, a dot for a number), each round's name above its question between two thin
/// lines, the row ⇧⏎
/// inserts marked faintly on its right, and the next question's line at the bottom in a field, ringed while it is
/// selected. The panel is sized to the current round; the earlier rounds sit above it (`fitChat`), a fade at the top with
/// the round above named on it and a thin scroll indicator saying so. The panel's own drawing parts (keycaps, hairlines,
/// the selection, the line of input) do the rest. Set as the input method starts (`CandidateView.chatLook`): kept out of
/// CandidatePanel.swift, which is over the size limit and which the panel's tests compile on their own.
struct ChatPanelLook: CandidateChatLook {
    var labelColumn: CGFloat { CandidateView.chatLabelColumn }
    func header(_ view: CandidateView, _ chat: PanelModel.Chat) -> NSAttributedString { view.chatHeader(chat) }
    func layoutRow(_ view: CandidateView, _ row: PanelModel.Row, top: CGFloat, inset: CGFloat) -> (layout: CandidateView.RowLayout, width: CGFloat) {
        view.layoutChatRow(row, top: top, inset: inset)
    }
    func layoutInput(_ view: CandidateView, top: CGFloat, inset: CGFloat) -> (bottom: CGFloat, width: CGFloat)? {
        view.layoutChatInput(top: top, inset: inset)
    }
    func fit(_ view: CandidateView, height: CGFloat, rowsTop: CGFloat, rowsBottom: CGFloat, width: CGFloat) {
        view.fitChat(height: height, rowsTop: rowsTop, rowsBottom: rowsBottom, width: width)
    }
    func drawRow(_ view: CandidateView, _ row: PanelModel.Row, index: Int, layout: CandidateView.RowLayout, dark: Bool) {
        view.drawChatRow(row, index: index, layout: layout, dark: dark)
    }
    func drawField(_ view: CandidateView, dark: Bool) { view.drawChatField(dark: dark) }
    func beginFade(_ view: CandidateView) -> Bool { view.beginChatFade() }
    func endFade(_ view: CandidateView, _ begun: Bool) { view.endChatFade(begun) }
    func drawMarks(_ view: CandidateView, dark: Bool) { view.drawChatMarks(dark: dark) }
    func mouse(_ view: CandidateView, _ event: NSEvent?) -> Bool { view.continueMouse(event) || view.chatMouse(event) }
}

extension CandidateView {
    enum ChatMetrics {
        /// "你" and "AI": the badge before what each said, in the column of the versions' numbers.
        static let badgeWidth: CGFloat = 26
        static let badgeHeight: CGFloat = 18
        static let badgeRadius: CGFloat = 5
        /// A round's name above its question: the room above and below it.
        static let roundInsetY: CGFloat = 4
        /// An earlier round's version on one line: less room above and below it.
        static let compactInsetY: CGFloat = 3
        /// The field of the line of input: the room around its text, above it, and its corners.
        static let fieldInsetY: CGFloat = 6
        static let fieldGap: CGFloat = 6
        static let fieldRadius: CGFloat = 9
        /// The fade over the top of the rows while there is more above (the earlier round's end shows through it, above
        /// the current round's start, with the hint over it), and the scroll indicator.
        static let fadeHeight: CGFloat = 30
        static let indicatorWidth: CGFloat = 3
        static let indicatorMinHeight: CGFloat = 18
        /// How quiet an earlier round's badges and numbers are (its text is the secondary color).
        static let earlierAlpha: CGFloat = 0.62
    }

    /// The column before a conversation's text: a badge's, or a version's number's.
    static var chatLabelColumn: CGFloat { max(ChatMetrics.badgeWidth, Metrics.keycapSize) + Metrics.labelGap }

    // MARK: - Layout

    /// Row `row` of a conversation laid out from `top`, its text at `inset`: a round's name one small line above its
    /// question (`chatRoundBand`); what was said as it wraps, an earlier version on one line; room on the right of what can
    /// be picked for ⇧⏎'s mark. The width it needs right of `inset`. Its text's size measured once (`chatSize`).
    func layoutChatRow(_ row: PanelModel.Row, top: CGFloat, inset: CGFloat) -> (layout: RowLayout, width: CGFloat) {
        let p = Metrics.padding
        let band = chatRoundBand(row), y = top + band
        let font = chatFont(row, selected: false)
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        let trailing = row.pickable ? Metrics.trailingGap + Self.smallKeycapWidth(model.chat?.insertKey ?? "") : 0
        let size = chatSize(row, lineHeight: lineHeight)
        let insetY = row.compact ? ChatMetrics.compactInsetY : Metrics.rowInsetY
        let mark = Self.chatMark(row)
        let beside = row.compact ? 0 : mark.isBadge ? ChatMetrics.badgeHeight : Metrics.keycapSize
        let textY = y + insetY + (beside > lineHeight && size.height <= beside ? (beside - lineHeight) / 2 : 0)
        let midY = textY + lineHeight / 2
        let labelX = p + Metrics.rowInsetX
        let label: NSRect
        switch mark {
        case .badge:
            label = NSRect(x: labelX, y: (midY - ChatMetrics.badgeHeight / 2).rounded(), width: ChatMetrics.badgeWidth,
                           height: ChatMetrics.badgeHeight)
        case .key, .dot:
            let side = row.compact ? ChatMetrics.badgeHeight - 2 : Metrics.keycapSize
            let width = row.label.isEmpty ? side : max(Self.keycapWidth(row.label), side)
            label = NSRect(x: labelX + (ChatMetrics.badgeWidth - width) / 2, y: (midY - side / 2).rounded(), width: width, height: side)
        }
        let height = max(size.height, beside) + 2 * insetY + band
        return (RowLayout(frame: NSRect(x: p, y: top, width: 0, height: height),
                          textFrame: NSRect(x: inset, y: textY, width: size.width + 1, height: size.height),
                          labelFrame: label, lineMidY: midY), size.width + trailing)
    }

    /// What is before a conversation's row (`drawChatRow`): who said it on a badge ("你", "AI"), the digit that picks it on
    /// a keycap (a version's, and an answer's where a digit picks it: review of 0.7.8, the panel shows every digit that
    /// picks), or a dot (a version no digit picks).
    enum ChatMark: Equatable {
        case badge(String)
        case key(String)
        case dot

        var isBadge: Bool {
            if case .badge = self { return true }
            return false
        }
    }

    /// The mark before `row` (`ChatMark`).
    static func chatMark(_ row: PanelModel.Row) -> ChatMark {
        switch row.chatLine {
        case let .question(badge, _, _)?: return .badge(badge)
        case let .answer(badge, _)?: return row.label.isEmpty ? .badge(badge) : .key(row.label)
        case .version?, nil: return row.label.isEmpty ? .dot : .key(row.label)
        }
    }

    /// What decides the size of a conversation's row's text (`chatSize`): what it says, its comment, whether it is all in
    /// (its caret), on one line (`compact`), measured heavier (`heavy`: as drawn highlighted, where it can be picked).
    struct ChatMeasure: Hashable {
        var text: String
        var comment: String
        var complete: Bool
        var compact: Bool
        var heavy: Bool
    }

    /// The rows' text sizes measured (`chatSize`), a few thousand at most: laid out again with each key typed on the line
    /// and each piece of an answer coming in, a long conversation's rows are measured once (review of 0.7.8), not each time.
    static var chatMeasured: [ChatMeasure: NSSize] = [:]

    /// The size of `row`'s text as drawn (`chatText`), `lineHeight` at least: as it wraps, or one line for an earlier
    /// round's version (as long as fits: `drawChatRow` cuts it with "…"). Kept in `chatMeasured` once all in.
    func chatSize(_ row: PanelModel.Row, lineHeight: CGFloat) -> NSSize {
        let key = ChatMeasure(text: row.said, comment: row.comment, complete: row.isComplete, compact: row.compact, heavy: row.pickable)
        if let size = Self.chatMeasured[key] { return size }
        // Measured as drawn highlighted (heavier) where it can be, as any row: it wraps there either way.
        let text = chatText(row, selected: row.pickable)
        let size = row.compact ? NSSize(width: min(ceil(text.size().width), Metrics.maxTextWidth), height: lineHeight)
            : Self.measure(text, minHeight: lineHeight)
        guard row.isComplete else { return size }
        if Self.chatMeasured.count > 3000 { Self.chatMeasured.removeAll(keepingCapacity: true) }
        Self.chatMeasured[key] = size
        return size
    }

    /// The line of input of a conversation laid out from `top`, at the bottom (under the rows and the status), in its
    /// field: the y under the field and the width it needs right of `inset`. Nil: not a conversation, or no line. The
    /// field is as wide as an answer's longest lines with ⇧⏎'s mark (`layoutChatRow`), from the first round on: the panel
    /// is as wide while it waits as once the answer is in, and doesn't jump when it lands (owner, 0.7.8).
    func layoutChatInput(top: CGFloat, inset: CGFloat) -> (bottom: CGFloat, width: CGFloat)? {
        guard model.chat != nil, let line = chatInputString() else { return nil }
        let size = Self.measure(line, minHeight: 0)
        let x = Metrics.padding + Metrics.rowInsetX
        inputFrame = NSRect(x: x, y: top + ChatMetrics.fieldGap + ChatMetrics.fieldInsetY, width: Metrics.maxTextWidth, height: size.height)
        let answer = Metrics.maxTextWidth + Metrics.trailingGap + Self.smallKeycapWidth(model.chat?.insertKey ?? "")
        return (top + ChatMetrics.fieldGap + size.height + 2 * ChatMetrics.fieldInsetY + Metrics.rowInsetY,
                max(size.width + x + Metrics.rowInsetX - inset, answer))
    }

    // MARK: - Scrolling

    /// A conversation drawn as a chat (`PanelModel.chat`): the panel is as tall as its current round, from the chat's
    /// `current` row on, up to `maxHeight` with what is above and below the rows; the rows are shown between `rowsTop`
    /// and the status, moved up so that the current round's end is at the bottom (its start at the top when it fits),
    /// the earlier rounds above, out of view. The highlighted row (an earlier version reached with ↑) is moved into view,
    /// to the top when it is above; the wheel or a swipe moves them as far as it went (`scrolled`, until something is
    /// typed or a new answer comes: `keepsScroll`). The status, the line of input, its candidates and the footer move up
    /// with the bottom of the panel.
    func fitChat(height: CGFloat, rowsTop: CGFloat, rowsBottom: CGFloat, width: CGFloat) {
        (rowsShift, rowsClip, overflow) = (0, nil, 0)
        updateContinueToolTip(width: width)
        guard let chat = model.chat, rowsBottom > rowsTop else { return }
        let start = rowLayouts.indices.contains(chat.current) ? rowLayouts[chat.current].frame.minY : rowsTop
        let rows = rowsBottom - rowsTop
        // The current round (and the earlier one's end through the fade, its hint over that), at most what the tallest
        // panel leaves for rows (a few always show).
        let peek = start > rowsTop + 0.5 ? ChatMetrics.fadeHeight : 0
        let room = min(rowsBottom - start + peek, maxHeight.map { max($0 - (height - rows), 40) } ?? rows)
        overflow = max(rows - room, 0)
        guard overflow > 0.5 else {
            overflow = 0
            return
        }
        var shift = overflow
        if let index = model.highlighted, rowLayouts.indices.contains(index) {
            let frame = rowLayouts[index].frame
            if frame.minY - rowsTop - peek < shift {
                shift = max(frame.minY - rowsTop - peek, 0)  // under the fade, not in it
            } else if frame.maxY - rowsTop > shift + room {
                shift = min(frame.maxY - rowsTop - room, overflow)
            }
        }
        if let scrolled { shift = min(max(scrolled, 0), overflow) }
        rowsShift = shift
        rowsClip = NSRect(x: 0, y: rowsTop, width: width, height: room)
        for i in rowLayouts.indices {
            rowLayouts[i].frame.origin.y -= shift
            rowLayouts[i].textFrame.origin.y -= shift
            rowLayouts[i].labelFrame.origin.y -= shift
            rowLayouts[i].iconFrame?.origin.y -= shift
            rowLayouts[i].lineMidY -= shift
        }
        statusFrame?.origin.y -= overflow
        inputFrame?.origin.y -= overflow
        candidatesFrame?.origin.y -= overflow
        pills = pills.map { ($0.frame.offsetBy(dx: 0, dy: -overflow), $0.label, $0.text) }
        footerY -= overflow
    }

    // MARK: - Strings

    /// The header of a conversation: who answers, a little heavier, and the round ("Claude · 第 2 轮"), room for its button
    /// (`chatHeaderSpacer`), then the lines above the rows (a selection's, a screenshot's).
    func chatHeader(_ chat: PanelModel.Chat) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let parts = chat.title.components(separatedBy: " · ")
        let name = parts.dropLast().joined(separator: " · "), round = parts.last ?? ""
        if !name.isEmpty {
            out.append(NSAttributedString(string: name, attributes: [.font: Fonts.action, .foregroundColor: NSColor.labelColor]))
            out.append(NSAttributedString(string: "  ·  ", attributes: [.font: Fonts.comment, .foregroundColor: NSColor.tertiaryLabelColor]))
        }
        out.append(NSAttributedString(string: round, attributes: [.font: Fonts.comment, .foregroundColor: NSColor.secondaryLabelColor]))
        if let spacer = chatHeaderSpacer(chat) { out.append(spacer) }
        if let lines = model.headerText {
            out.append(NSAttributedString(string: "\n" + lines, attributes: [.font: Fonts.comment, .foregroundColor: NSColor.secondaryLabelColor]))
        }
        return out
    }

    /// The font of a row of a conversation: what was said and the latest versions as a list's text, an earlier round's
    /// version a little smaller; the highlighted one a little heavier.
    private func chatFont(_ row: PanelModel.Row, selected: Bool) -> NSFont {
        if row.compact { return selected ? NSFont.systemFont(ofSize: 13, weight: .medium) : Fonts.status }
        return selected ? Fonts.selectedChinese : Fonts.chinese
    }

    /// A row of a conversation as drawn: its text (what the user asked, and everything of an earlier round, in the
    /// secondary color), `marked` of it (Characters) on the selection's color (`chatSelectionFill`), the caret while it's
    /// coming in, and its comment, small, after it.
    private func chatText(_ row: PanelModel.Row, selected: Bool, marked: Range<Int>? = nil) -> NSAttributedString {
        let font = chatFont(row, selected: selected)
        let quiet: Bool
        if case .question? = row.chatLine { quiet = true } else { quiet = row.kind == .original }
        let text = NSMutableAttributedString(string: row.said, attributes: [
            .font: font, .foregroundColor: quiet ? NSColor.secondaryLabelColor : NSColor.labelColor])
        if let marked, let range = Self.utf16Range(marked, in: row.said) {
            text.addAttribute(.backgroundColor, value: chatSelectionFill, range: range)
        }
        if !row.isComplete {
            text.append(NSAttributedString(string: row.said.isEmpty ? "▍" : " ▍", attributes: [.font: font, .foregroundColor: NSColor.tertiaryLabelColor]))
        }
        if !row.comment.isEmpty {
            text.append(NSAttributedString(string: "\u{00A0}\u{00A0}" + row.comment,
                                           attributes: [.font: Fonts.comment, .foregroundColor: palette.rowComment]))
        }
        return text
    }

    /// A round's name (`PanelModel.Row.roundName`), small and faint.
    private func chatRoundText(_ name: String) -> NSAttributedString {
        NSAttributedString(string: name, attributes: [.font: Fonts.pillLabel, .foregroundColor: NSColor.tertiaryLabelColor])
    }

    /// The room above row `row` for the name of the round it starts (its question's, once there is more than one round):
    /// none for another row. Measured once (`width`'s cache, as the words in keys are).
    private func chatRoundBand(_ row: PanelModel.Row) -> CGFloat {
        guard let name = row.roundName else { return 0 }
        if let band = Self.roundBands[name] { return band }
        let band = ceil(chatRoundText(name).size().height) + 2 * ChatMetrics.roundInsetY
        if Self.roundBands.count > 400 { Self.roundBands.removeAll(keepingCapacity: true) }
        Self.roundBands[name] = band
        return band
    }

    /// The room above a round's start, by its name (`chatRoundBand`).
    private static var roundBands: [String: CGFloat] = [:]

    /// The line of input as drawn in its field: what is typed with its caret (`CandidateView.inputLine`), and while
    /// nothing is, the placeholder after the caret, faint ("接着问…").
    private func chatInputString() -> NSAttributedString? {
        guard let input = model.input, let line = model.inputLine else { return nil }
        let out = NSMutableAttributedString(attributedString: Self.inputLine(line))
        // Its selection, on the selection's color; the caret is drawn at one of its ends. At its start the caret is in it:
        // after a full-width mark ("，") the text system puts the rest of the mark's width after the caret, which would
        // otherwise stand as a gap between the caret and the selection.
        if let selection = input.selection, let caret = input.caret {
            let start = input.prompt.count + selection.lowerBound, length = selection.count + (selection.lowerBound == caret ? 1 : 0)
            if let range = Self.utf16Range(start..<start + length, in: line) {
                out.addAttribute(.backgroundColor, value: chatSelectionFill, range: range)
            }
        }
        if input.text.isEmpty, let placeholder = model.chat?.placeholder, !placeholder.isEmpty {
            out.append(NSAttributedString(string: placeholder, attributes: [.font: Fonts.candidate, .foregroundColor: NSColor.placeholderTextColor]))
        }
        return out
    }

    // MARK: - Drawing

    /// Row `row` of a conversation (`drawRow`): the round's name above it if it starts one, a badge or number before the
    /// text, and ⇧⏎'s mark.
    func drawChatRow(_ row: PanelModel.Row, index: Int, layout: RowLayout, dark: Bool) {
        let highlighted = index == model.highlighted, accent = NSColor.controlAccentColor
        if let name = row.roundName {
            // Centered at the top of the row, between two thin lines.
            let text = chatRoundText(name), size = text.size()
            let frame = NSRect(x: (layout.frame.midX - ceil(size.width) / 2).rounded(), y: layout.frame.minY + ChatMetrics.roundInsetY,
                               width: ceil(size.width) + 1, height: ceil(size.height))
            text.draw(with: frame, options: [.usesLineFragmentOrigin, .usesFontLeading])
            let gap: CGFloat = 8, left = layout.frame.minX + Metrics.rowInsetX, right = layout.frame.maxX - Metrics.rowInsetX
            Self.hairline(y: frame.midY, from: left, to: frame.minX - gap)
            Self.hairline(y: frame.midY, from: frame.maxX + gap, to: right)
        }
        let quiet = row.kind == .original ? ChatMetrics.earlierAlpha : 1
        switch (Self.chatMark(row), row.chatLine) {
        case let (.badge(badge), .question?):
            drawBadge(badge, in: layout.labelFrame, fill: NSColor.labelColor.withAlphaComponent((dark ? 0.12 : 0.07) * quiet),
                      ink: NSColor.secondaryLabelColor.withAlphaComponent(quiet))
        case let (.badge(badge), _):
            drawBadge(badge, in: layout.labelFrame, fill: accent.withAlphaComponent((dark ? 0.24 : 0.12) * quiet),
                      ink: Self.accentInk(dark: dark).withAlphaComponent(quiet))
        case let (.key(digit), _):
            let fill = highlighted ? accent : NSColor.labelColor.withAlphaComponent((dark ? 0.1 : 0.06) * quiet)
            Self.drawKeycap(digit, in: layout.labelFrame, font: Fonts.label, radius: Metrics.keycapRadius, fill: fill,
                            textColor: highlighted ? .white : NSColor.secondaryLabelColor.withAlphaComponent(quiet))
        case (.dot, _):
            // No number (an earlier round's version once the latest offered some): a dot in its place.
            let dot = NSRect(x: layout.labelFrame.midX - 2.5, y: layout.labelFrame.midY - 2.5, width: 5, height: 5)
            NSColor.tertiaryLabelColor.setFill()
            NSBezierPath(ovalIn: dot).fill()
        }
        let right = layout.frame.maxX - Metrics.rowInsetX
        let mark = index == model.chat?.inserts ? model.chat?.insertKey : nil
        let drawn = chatDrawn(row, index: index, layout: layout)
        drawn.text.draw(with: drawn.frame, options: [.usesLineFragmentOrigin, .usesFontLeading])
        // ⇧⏎'s mark, faint: on the row it inserts.
        if let mark {
            let width = Self.smallKeycapWidth(mark)
            let key = NSRect(x: right - width, y: (layout.lineMidY - Metrics.smallKeycapHeight / 2).rounded(), width: width,
                             height: Metrics.smallKeycapHeight)
            Self.drawKeycap(mark, in: key, font: Fonts.key, radius: 4.5,
                            fill: highlighted ? accent.withAlphaComponent(dark ? 0.22 : 0.12) : NSColor.labelColor.withAlphaComponent(dark ? 0.07 : 0.04),
                            textColor: highlighted ? ink : .tertiaryLabelColor)
        }
    }

    /// Row `index`'s text as `drawChatRow` draws it, and the box it is drawn in: what was said with the part selected
    /// marked (`chatSelectionRange`), an earlier round's version cut to fit its one line. A click or a drag on it is read
    /// from the same (`chatOffset`), so it is where it is seen.
    func chatDrawn(_ row: PanelModel.Row, index: Int, layout: RowLayout) -> (text: NSAttributedString, frame: NSRect) {
        let text = chatText(row, selected: index == model.highlighted, marked: chatSelectionRange(index))
        guard row.compact else { return (text, layout.textFrame) }
        let right = layout.frame.maxX - Metrics.rowInsetX
        let room = right - layout.textFrame.minX - (row.pickable ? Metrics.trailingGap + Self.smallKeycapWidth(model.chat?.insertKey ?? "") : 0)
        var frame = layout.textFrame
        frame.size.width = max(room, 1) + 1
        return (Self.fitted(text, width: max(room, 1)), frame)
    }

    /// A small rounded badge with `text` centered on it ("你", "AI").
    private func drawBadge(_ text: String, in frame: NSRect, fill: NSColor, ink: NSColor) {
        guard frame.width > 0 else { return }
        fill.setFill()
        NSBezierPath(roundedRect: frame, xRadius: ChatMetrics.badgeRadius, yRadius: ChatMetrics.badgeRadius).fill()
        let label = NSAttributedString(string: text, attributes: [.font: Fonts.pillLabel, .foregroundColor: ink])
        let size = label.size()
        label.draw(at: NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2))
    }

    /// The line of input in its field, across the panel under the rows: ringed in the accent while it is selected (no row
    /// highlighted: what is typed goes there, ⏎ sends it), a quiet edge while a row is.
    func drawChatField(dark: Bool) {
        guard let inputFrame, let line = chatInputString() else { return }
        let p = Metrics.padding
        let field = NSRect(x: p, y: inputFrame.minY - ChatMetrics.fieldInsetY, width: bounds.width - 2 * p,
                           height: inputFrame.height + 2 * ChatMetrics.fieldInsetY)
        let shape = NSBezierPath(roundedRect: field, xRadius: ChatMetrics.fieldRadius, yRadius: ChatMetrics.fieldRadius)
        NSColor.labelColor.withAlphaComponent(dark ? 0.06 : 0.035).setFill()
        shape.fill()
        let accent = NSColor.controlAccentColor
        if model.highlighted == nil {
            let ring = NSBezierPath(roundedRect: field.insetBy(dx: -1.5, dy: -1.5), xRadius: ChatMetrics.fieldRadius + 1.5,
                                    yRadius: ChatMetrics.fieldRadius + 1.5)
            ring.lineWidth = 3
            accent.withAlphaComponent(dark ? 0.3 : 0.18).setStroke()
            ring.stroke()
            accent.withAlphaComponent(0.6).setStroke()
            shape.lineWidth = 1
        } else {
            NSColor.separatorColor.setStroke()
            shape.lineWidth = 0.5
        }
        shape.stroke()
        line.draw(with: inputFrame, options: [.usesLineFragmentOrigin, .usesFontLeading])
    }

    /// Before the rows are drawn: a layer of their own when earlier rounds are above the view, for the fade over their
    /// top (`endChatFade`). Whether one was begun.
    func beginChatFade() -> Bool {
        guard model.chat != nil, rowsClip != nil, rowsShift > 0.5, let context = NSGraphicsContext.current?.cgContext else { return false }
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        return true
    }

    /// After the rows: their top faded out (`beginChatFade`), so that what is above shows it goes on.
    func endChatFade(_ begun: Bool) {
        guard begun, let clip = rowsClip, let context = NSGraphicsContext.current?.cgContext else { return }
        let height = min(ChatMetrics.fadeHeight, clip.height / 2)
        context.setBlendMode(.destinationOut)
        NSGradient(starting: NSColor.black.withAlphaComponent(0.85), ending: .clear)?
            .draw(from: NSPoint(x: clip.minX, y: clip.minY), to: NSPoint(x: clip.minX, y: clip.minY + height), options: [])
        context.setBlendMode(.normal)
        context.endTransparencyLayer()
    }

    /// Over the rows: a hairline under the header, the button at its right end; while earlier rounds are above the view,
    /// the name of the round just above it on a pill at the top ("↑ 第 1 轮"), and a thin scroll indicator on the right
    /// while the rows don't all fit.
    func drawChatMarks(dark: Bool) {
        guard let chat = model.chat else { return }
        drawContinueButton(dark: dark)
        let p = Metrics.padding, lineInset = p + Metrics.rowInsetX
        if let headerFrame, model.handoff == nil {
            Self.hairline(y: headerFrame.maxY + Metrics.rowInsetY - 0.5, from: lineInset, to: bounds.width - lineInset)
        }
        guard let clip = rowsClip, overflow > 0 else { return }
        if rowsShift > 0.5 {
            let above = model.rows.indices.last { $0 < rowLayouts.count && model.rows[$0].roundName != nil && rowLayouts[$0].frame.minY < clip.minY - 0.5 }
            if let hint = above.flatMap({ model.rows[$0].roundName.map { "↑ " + $0 } }) ?? chat.earlier {
                let text = NSAttributedString(string: hint, attributes: [.font: Fonts.pillLabel, .foregroundColor: NSColor.secondaryLabelColor])
                let size = text.size()
                let pill = NSRect(x: (bounds.width - ceil(size.width) - 18) / 2, y: clip.minY + 2, width: ceil(size.width) + 18, height: 17)
                // On the panel's own background, over the faded rows: they don't show through it.
                let shape = NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2)
                CandidateView.background.setFill()
                shape.fill()
                NSColor.labelColor.withAlphaComponent(dark ? 0.14 : 0.08).setFill()
                shape.fill()
                text.draw(at: NSPoint(x: pill.midX - size.width / 2, y: pill.midY - size.height / 2))
            }
        }
        let total = clip.height + overflow
        let height = max(clip.height * clip.height / total, ChatMetrics.indicatorMinHeight)
        let bar = NSRect(x: bounds.width - p / 2 - ChatMetrics.indicatorWidth, y: clip.minY + (clip.height - height) * rowsShift / overflow,
                         width: ChatMetrics.indicatorWidth, height: height)
        NSColor.labelColor.withAlphaComponent(dark ? 0.3 : 0.22).setFill()
        NSBezierPath(roundedRect: bar, xRadius: bar.width / 2, yRadius: bar.width / 2).fill()
    }
}
