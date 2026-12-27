import AllInOneIMECore
import AllInOneIMEMac
import AppKit

struct ChatPanelLook: CandidateChatLook {
    var labelColumn: CGFloat { CandidateView.chatLabelColumn }
    func header(_ view: CandidateView, _ chat: PanelModel.Chat) -> NSAttributedString { view.chatHeader(chat) }
    func layoutRow(_ view: CandidateView, _ row: PanelModel.Row, top: CGFloat, inset: CGFloat) -> (
        layout: CandidateView.RowLayout, width: CGFloat
    ) {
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
        static let badgeWidth: CGFloat = 26
        static let badgeHeight: CGFloat = 18
        static let badgeRadius: CGFloat = 5
        static let roundInsetY: CGFloat = 4
        static let compactInsetY: CGFloat = 3
        static let fieldInsetY = Metrics.chatFieldInsetY
        static let fieldGap: CGFloat = 6
        static let fieldRadius: CGFloat = 9
        static let fadeHeight: CGFloat = 30
        static let hintTop: CGFloat = 2
        static let hintHeight: CGFloat = 17
        static let indicatorWidth: CGFloat = 3
        static let indicatorMinHeight: CGFloat = 18
        static let earlierAlpha: CGFloat = 0.62
    }

    static var placeholderInk: NSColor { seesThrough ? groundedPlaceholder : solidPlaceholder }

    private static let groundedPlaceholder = placeholder(seesThrough: true, contrast: PanelGround.textContrast)
    private static let solidPlaceholder = placeholder(seesThrough: false, contrast: 3.2)

    private static func placeholder(seesThrough: Bool, contrast: Double) -> NSColor {
        NSColor(name: "AllInOneIMEFollowUpPlaceholder \(seesThrough)") { appearance in
            if NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast { return .secondaryLabelColor }
            let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let fields = PanelGround.layer(
                PanelGround.gray(dark ? 1 : 0), dark ? 0.06 : 0.035,
                over: PanelGround.behindText(dark: dark, seesThrough: seesThrough))
            return NSColor(MagicKeyPalette.legible(fields[0], on: fields, minimum: contrast, dark: dark))
        }
    }

    static var chatLabelColumn: CGFloat { max(ChatMetrics.badgeWidth, Metrics.keycapSize) + Metrics.labelGap }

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
            label = NSRect(
                x: labelX, y: (midY - ChatMetrics.badgeHeight / 2).rounded(), width: ChatMetrics.badgeWidth,
                height: ChatMetrics.badgeHeight)
        case .key, .dot:
            let side = row.compact ? ChatMetrics.badgeHeight - 2 : Metrics.keycapSize
            let width = row.label.isEmpty ? side : max(Self.keycapWidth(row.label), side)
            label = NSRect(x: labelX + (ChatMetrics.badgeWidth - width) / 2, y: (midY - side / 2).rounded(), width: width, height: side)
        }
        let height = max(size.height, beside) + 2 * insetY + band
        return (
            RowLayout(
                frame: NSRect(x: p, y: top, width: 0, height: height),
                textFrame: NSRect(x: inset, y: textY, width: size.width + 1, height: size.height),
                labelFrame: label, lineMidY: midY), size.width + trailing
        )
    }

    enum ChatMark: Equatable {
        case badge(String)
        case key(String)
        case dot

        var isBadge: Bool {
            if case .badge = self { return true }
            return false
        }
    }

    static func chatMark(_ row: PanelModel.Row) -> ChatMark {
        switch row.chatLine {
        case let .question(badge, _, _)?: return .badge(badge)
        case let .answer(badge, _)?: return row.label.isEmpty ? .badge(badge) : .key(row.label)
        case .version?, nil: return row.label.isEmpty ? .dot : .key(row.label)
        }
    }

    struct ChatMeasure: Hashable {
        var text: String
        var comment: String
        var complete: Bool
        var compact: Bool
        var heavy: Bool
        var bold: [Range<Int>] = []
    }

    static var chatMeasured: [ChatMeasure: NSSize] = [:]

    func chatSize(_ row: PanelModel.Row, lineHeight: CGFloat) -> NSSize {
        let key = ChatMeasure(
            text: row.said, comment: row.comment + (row.marks?.note ?? ""), complete: row.isComplete, compact: row.compact,
            heavy: row.pickable,
            bold: row.marks.map { $0.changed + $0.warned } ?? [])
        if let size = Self.chatMeasured[key] { return size }
        let text = chatText(row, selected: row.pickable)
        let size =
            row.compact
            ? NSSize(width: min(ceil(text.size().width), Metrics.maxTextWidth), height: lineHeight)
            : Self.measure(text, minHeight: lineHeight)
        guard row.isComplete else { return size }
        if Self.chatMeasured.count > 3000 { Self.chatMeasured.removeAll(keepingCapacity: true) }
        Self.chatMeasured[key] = size
        return size
    }

    func layoutChatInput(top: CGFloat, inset: CGFloat) -> (bottom: CGFloat, width: CGFloat)? {
        guard model.chat != nil, let line = chatInputString() else { return nil }
        let size = Self.measure(line, minHeight: 0)
        let x = Metrics.padding + Metrics.rowInsetX
        inputFrame = NSRect(x: x, y: top + ChatMetrics.fieldGap + ChatMetrics.fieldInsetY, width: Metrics.maxTextWidth, height: size.height)
        let answer = Metrics.maxTextWidth + Metrics.trailingGap + Self.smallKeycapWidth(model.chat?.insertKey ?? "")
        return (
            top + ChatMetrics.fieldGap + size.height + 2 * ChatMetrics.fieldInsetY + Metrics.rowInsetY,
            max(size.width + x + Metrics.rowInsetX - inset, answer)
        )
    }

    func fitChat(height: CGFloat, rowsTop: CGFloat, rowsBottom: CGFloat, width: CGFloat) {
        (rowsShift, rowsClip, overflow) = (0, nil, 0)
        updateContinueToolTip(width: width)
        guard let chat = model.chat, rowsBottom > rowsTop else { return }
        let start = rowLayouts.indices.contains(chat.current) ? rowLayouts[chat.current].frame.minY : rowsTop
        let rows = rowsBottom - rowsTop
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
                shift = max(frame.minY - rowsTop - peek, 0)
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

    func chatHeader(_ chat: PanelModel.Chat) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let parts = chat.title.components(separatedBy: " · ")
        let name = parts.dropLast().joined(separator: " · "), round = parts.last ?? ""
        if !name.isEmpty {
            out.append(NSAttributedString(string: name, attributes: [.font: Fonts.action, .foregroundColor: NSColor.labelColor]))
            out.append(
                NSAttributedString(string: "  ·  ", attributes: [.font: Fonts.comment, .foregroundColor: NSColor.tertiaryLabelColor]))
        }
        out.append(NSAttributedString(string: round, attributes: [.font: Fonts.comment, .foregroundColor: Self.quietNow]))
        if let spacer = chatHeaderSpacer(chat) { out.append(spacer) }
        if let lines = model.headerText {
            out.append(NSAttributedString(string: "\n" + lines, attributes: [.font: Fonts.comment, .foregroundColor: Self.quietNow]))
        }
        return out
    }

    private func chatFont(_ row: PanelModel.Row, selected: Bool) -> NSFont {
        if row.compact { return selected ? NSFont.systemFont(ofSize: 13, weight: .medium) : Fonts.status }
        return selected ? Fonts.selectedChinese : Fonts.chinese
    }

    private func chatText(_ row: PanelModel.Row, selected: Bool, marked: Range<Int>? = nil) -> NSAttributedString {
        let font = chatFont(row, selected: selected)
        let quiet: Bool
        if case .question? = row.chatLine { quiet = true } else { quiet = row.kind == .original }
        let text = NSMutableAttributedString(
            string: row.said,
            attributes: [
                .font: font, .foregroundColor: quiet ? quietInk(selected: selected) : NSColor.labelColor,
            ])
        colorChanges(text, of: row.said, marks: row.marks, selected: selected)
        if let marked, let range = Self.utf16Range(marked, in: row.said) {
            text.addAttribute(.backgroundColor, value: chatSelectionFill, range: range)
        }
        if !row.isComplete {
            text.append(
                NSAttributedString(
                    string: row.said.isEmpty ? "▍" : " ▍", attributes: [.font: font, .foregroundColor: NSColor.tertiaryLabelColor]))
        }
        if !row.comment.isEmpty {
            text.append(
                NSAttributedString(
                    string: "\u{00A0}\u{00A0}" + row.comment,
                    attributes: [.font: Fonts.comment, .foregroundColor: commentInk(selected: selected)]))
        }
        if let note = rewriteNote(row, selected: selected) { text.append(note) }
        return text
    }

    private func chatRoundText(_ name: String) -> NSAttributedString {
        NSAttributedString(string: name, attributes: [.font: Fonts.pillLabel, .foregroundColor: Self.quietNow])
    }

    private func chatRoundBand(_ row: PanelModel.Row) -> CGFloat {
        guard let name = row.roundName else { return 0 }
        if let band = Self.roundBands[name] { return band }
        let band = ceil(chatRoundText(name).size().height) + 2 * ChatMetrics.roundInsetY
        if Self.roundBands.count > 400 { Self.roundBands.removeAll(keepingCapacity: true) }
        Self.roundBands[name] = band
        return band
    }

    private static var roundBands: [String: CGFloat] = [:]

    private func chatInputString() -> NSAttributedString? {
        guard let input = model.input, let line = model.inputLine else { return nil }
        let out = NSMutableAttributedString(attributedString: Self.inputLine(input, drawsCaret: !showsLight))
        if let selection = input.selection, let caret = input.caret {
            let start = input.prompt.count + selection.lowerBound, length = selection.count + (selection.lowerBound == caret ? 1 : 0)
            if let range = Self.utf16Range(start..<start + length, in: line) {
                out.addAttribute(.backgroundColor, value: chatSelectionFill, range: range)
            }
        }
        if let hint = model.hint {
            out.append(NSAttributedString(string: hint, attributes: [.font: Fonts.input, .foregroundColor: Self.placeholderInk]))
        }
        return out
    }

    func drawChatRow(_ row: PanelModel.Row, index: Int, layout: RowLayout, dark: Bool) {
        let highlighted = index == model.highlighted, accent = NSColor.controlAccentColor
        if let name = row.roundName {
            let text = chatRoundText(name), size = text.size()
            let frame = NSRect(
                x: (layout.frame.midX - ceil(size.width) / 2).rounded(), y: layout.frame.minY + ChatMetrics.roundInsetY,
                width: ceil(size.width) + 1, height: ceil(size.height))
            text.draw(with: frame, options: [.usesLineFragmentOrigin, .usesFontLeading])
            let gap: CGFloat = 8, left = layout.frame.minX + Metrics.rowInsetX, right = layout.frame.maxX - Metrics.rowInsetX
            Self.hairline(y: frame.midY, from: left, to: frame.minX - gap)
            Self.hairline(y: frame.midY, from: frame.maxX + gap, to: right)
        }
        let quiet = row.kind == .original ? ChatMetrics.earlierAlpha : 1
        switch (Self.chatMark(row), row.chatLine) {
        case let (.badge(badge), .question?):
            drawBadge(
                badge, in: layout.labelFrame, fill: NSColor.labelColor.withAlphaComponent((dark ? 0.12 : 0.07) * quiet),
                ink: quietInk(selected: highlighted))
        case let (.badge(badge), _):
            drawBadge(
                badge, in: layout.labelFrame, fill: accent.withAlphaComponent((dark ? 0.24 : 0.12) * quiet),
                ink: badgeInk(selected: highlighted))
        case let (.key(digit), _):
            let fill = highlighted ? palette.selectedKeycapFill : NSColor.labelColor.withAlphaComponent((dark ? 0.1 : 0.06) * quiet)
            Self.drawKeycap(
                digit, in: layout.labelFrame, font: Fonts.label, radius: Metrics.keycapRadius, fill: fill,
                textColor: highlighted ? .white : Self.quietNow)
        case (.dot, _):
            let dot = NSRect(x: layout.labelFrame.midX - 2.5, y: layout.labelFrame.midY - 2.5, width: 5, height: 5)
            NSColor.tertiaryLabelColor.setFill()
            NSBezierPath(ovalIn: dot).fill()
        }
        let right = layout.frame.maxX - Metrics.rowInsetX
        let mark = index == model.chat?.inserts ? model.chat?.insertKey : nil
        let drawn = chatDrawn(row, index: index, layout: layout)
        drawn.text.draw(with: drawn.frame, options: [.usesLineFragmentOrigin, .usesFontLeading])
        if let mark {
            let width = Self.smallKeycapWidth(mark)
            let key = NSRect(
                x: right - width, y: (layout.lineMidY - Metrics.smallKeycapHeight / 2).rounded(), width: width,
                height: Metrics.smallKeycapHeight)
            Self.drawKeycap(
                mark, in: key, font: Fonts.key, radius: 4.5,
                fill: highlighted ? ink.withAlphaComponent(0.08) : NSColor.labelColor.withAlphaComponent(dark ? 0.07 : 0.04),
                textColor: highlighted ? ink : Self.quietNow)
        }
    }

    func chatDrawn(_ row: PanelModel.Row, index: Int, layout: RowLayout) -> (text: NSAttributedString, frame: NSRect) {
        let text = chatText(row, selected: index == model.highlighted, marked: chatSelectionRange(index))
        guard row.compact else { return (text, layout.textFrame) }
        let right = layout.frame.maxX - Metrics.rowInsetX
        let room =
            right - layout.textFrame.minX - (row.pickable ? Metrics.trailingGap + Self.smallKeycapWidth(model.chat?.insertKey ?? "") : 0)
        var frame = layout.textFrame
        frame.size.width = max(room, 1) + 1
        return (Self.fitted(text, width: max(room, 1)), frame)
    }

    private func drawBadge(_ text: String, in frame: NSRect, fill: NSColor, ink: NSColor) {
        guard frame.width > 0 else { return }
        fill.setFill()
        NSBezierPath(roundedRect: frame, xRadius: ChatMetrics.badgeRadius, yRadius: ChatMetrics.badgeRadius).fill()
        let label = NSAttributedString(string: text, attributes: [.font: Fonts.pillLabel, .foregroundColor: ink])
        let size = label.size()
        label.draw(at: NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2))
    }

    func drawChatField(dark: Bool) {
        guard let inputFrame, let line = chatInputString() else { return }
        let p = Metrics.padding
        let field = NSRect(
            x: p, y: inputFrame.minY - ChatMetrics.fieldInsetY, width: bounds.width - 2 * p,
            height: inputFrame.height + 2 * ChatMetrics.fieldInsetY)
        let shape = NSBezierPath(roundedRect: field, xRadius: ChatMetrics.fieldRadius, yRadius: ChatMetrics.fieldRadius)
        NSColor.labelColor.withAlphaComponent(dark ? 0.06 : 0.035).setFill()
        shape.fill()
        let glow = NSColor((dark ? PanelLight.Ground.dark : .light).near)
        if model.highlighted == nil {
            let ring = NSBezierPath(
                roundedRect: field.insetBy(dx: -1.5, dy: -1.5), xRadius: ChatMetrics.fieldRadius + 1.5,
                yRadius: ChatMetrics.fieldRadius + 1.5)
            ring.lineWidth = 3
            glow.withAlphaComponent(dark ? 0.16 : 0.18).setStroke()
            ring.stroke()
            glow.withAlphaComponent(0.5).setStroke()
            shape.lineWidth = 1
        } else {
            NSColor.separatorColor.setStroke()
            shape.lineWidth = 0.5
        }
        shape.stroke()
        line.draw(with: inputFrame, options: [.usesLineFragmentOrigin, .usesFontLeading])
    }

    func beginChatFade() -> Bool {
        guard model.chat != nil, rowsClip != nil, rowsShift > 0.5, let context = NSGraphicsContext.current?.cgContext else { return false }
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        return true
    }

    func endChatFade(_ begun: Bool) {
        guard begun, let clip = rowsClip, let context = NSGraphicsContext.current?.cgContext else { return }
        let height = min(ChatMetrics.fadeHeight, clip.height / 2)
        let hidden = earlierRound == nil ? 0 : min(ChatMetrics.hintTop + ChatMetrics.hintHeight, height)
        context.setBlendMode(.destinationOut)
        context.setFillColor(.black)
        context.fill(NSRect(x: clip.minX, y: clip.minY, width: clip.width, height: hidden))
        NSGradient(starting: NSColor.black.withAlphaComponent(0.85), ending: .clear)?
            .draw(from: NSPoint(x: clip.minX, y: clip.minY + hidden), to: NSPoint(x: clip.minX, y: clip.minY + height), options: [])
        context.setBlendMode(.normal)
        context.endTransparencyLayer()
    }

    private var earlierRound: String? {
        guard let chat = model.chat, let clip = rowsClip, overflow > 0, rowsShift > 0.5 else { return nil }
        let above = model.rows.indices.last {
            $0 < rowLayouts.count && model.rows[$0].roundName != nil && rowLayouts[$0].frame.minY < clip.minY - 0.5
        }
        return above.flatMap { model.rows[$0].roundName.map { "↑ " + $0 } } ?? chat.earlier
    }

    func drawChatMarks(dark: Bool) {
        guard model.chat != nil else { return }
        drawContinueButton(dark: dark)
        let p = Metrics.padding, lineInset = p + Metrics.rowInsetX
        if let headerFrame, model.handoff == nil {
            Self.hairline(y: headerFrame.maxY + Metrics.rowInsetY - 0.5, from: lineInset, to: bounds.width - lineInset)
        }
        guard let clip = rowsClip, overflow > 0 else { return }
        if let hint = earlierRound {
            let text = NSAttributedString(string: hint, attributes: [.font: Fonts.pillLabel, .foregroundColor: Self.quietNow])
            let size = text.size()
            let pill = NSRect(
                x: (bounds.width - ceil(size.width) - 18) / 2, y: clip.minY + ChatMetrics.hintTop,
                width: ceil(size.width) + 18, height: ChatMetrics.hintHeight)
            let shape = NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2)
            CandidateView.background.setFill()
            shape.fill()
            NSColor.labelColor.withAlphaComponent(dark ? 0.14 : 0.08).setFill()
            shape.fill()
            text.draw(at: NSPoint(x: pill.midX - size.width / 2, y: pill.midY - size.height / 2))
        }
        let total = clip.height + overflow
        let height = max(clip.height * clip.height / total, ChatMetrics.indicatorMinHeight)
        let bar = NSRect(
            x: bounds.width - p / 2 - ChatMetrics.indicatorWidth, y: clip.minY + (clip.height - height) * rowsShift / overflow,
            width: ChatMetrics.indicatorWidth, height: height)
        NSColor.labelColor.withAlphaComponent(dark ? 0.3 : 0.22).setFill()
        NSBezierPath(roundedRect: bar, xRadius: bar.width / 2, yRadius: bar.width / 2).fill()
    }
}
