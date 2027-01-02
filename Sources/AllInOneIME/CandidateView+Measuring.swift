import AllInOneIMECore
import AllInOneIMEMac
import AppKit

extension CandidateView {
    static func measure(_ text: NSAttributedString, minHeight: CGFloat) -> NSSize {
        let rect = text.boundingRect(
            with: NSSize(width: Metrics.maxTextWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading])
        return NSSize(width: ceil(rect.width), height: max(ceil(rect.height), minHeight))
    }

    static func width(_ text: String, _ font: NSFont) -> CGFloat {
        let key = MeasuredText(text: text, font: ObjectIdentifier(font))
        if let width = measured[key] { return width }
        if measured.count > 400 { measured.removeAll(keepingCapacity: true) }
        let width = (text as NSString).size(withAttributes: [.font: font]).width
        measured[key] = width
        return width
    }

    private struct MeasuredText: Hashable {
        var text: String
        var font: ObjectIdentifier
    }
    private static var measured: [MeasuredText: CGFloat] = [:]

    static func pillWidth(label: String, text: String) -> CGFloat {
        let key = MeasuredText(text: label + "\u{1}" + text, font: ObjectIdentifier(Fonts.pill))
        if let width = measured[key] { return width }
        let width = pillText(label: label, text: text, labelColor: .labelColor).size().width
        measured[key] = width
        return width
    }

    static func keycapWidth(_ label: String) -> CGFloat {
        let text = ceil(width(label, Fonts.label))
        return isKey(label) ? max(Metrics.keycapSize, text + 10) : max(Metrics.keycapSize, text)
    }

    static func hintWidth(_ hint: PanelModel.Hint) -> CGFloat {
        (hint.key.isEmpty ? 0 : smallKeycapWidth(hint.key) + (hint.text.isEmpty ? 0 : 5)) + ceil(width(hint.text, Fonts.footer))
    }

    func trailingWidth(_ row: PanelModel.Row, header: Bool) -> CGFloat {
        if header {
            return row.action.map { Self.smallKeycapWidth(row.label) + 5 + ceil(Self.width($0, Fonts.comment)) } ?? 0
        }
        if let tag = row.tag { return ceil(Self.width(tag.text, Fonts.tag)) + 2 * Metrics.tagInsetX }
        if let action = row.action { return ceil(Self.width(action, Fonts.action)) + 5 + Self.smallKeycapWidth("⏎") }
        return 0
    }

    func chipStrings(_ chip: Chip) -> (source: NSAttributedString, arrow: NSAttributedString, target: NSAttributedString) {
        let attributes: [NSAttributedString.Key: Any] = [.font: Fonts.chip, .foregroundColor: NSColor.labelColor]
        return (NSAttributedString(string: chip.source, attributes: attributes),
                NSAttributedString(string: "→", attributes: [.font: Fonts.chip, .foregroundColor: Self.quietNow]),
                NSAttributedString(string: chip.target, attributes: attributes))
    }


    func handoffTitle(_ handoff: PanelModel.Handoff) -> NSAttributedString {
        NSAttributedString(string: handoff.title, attributes: [.font: Fonts.comment, .foregroundColor: Self.quietNow])
    }

    func headerString() -> NSAttributedString? {
        if let chat = model.chat, let chatLook { return chatLook.header(self, chat) }
        return model.headerText.map {
            NSAttributedString(string: $0, attributes: [.font: Fonts.comment, .foregroundColor: Self.quietNow])
        }
    }

    func footerWidth() -> CGFloat {
        let (note, hints) = model.footerHints
        footerParts = hints.isEmpty && note == nil ? (nil, [], model.footer.isEmpty ? nil : model.footer) : (note, hints, nil)
        let parts = footerParts
        var width = parts.plain.map { ceil(Self.width($0, Fonts.footer)) } ?? 0
        width += parts.note.map { ceil(Self.width($0, Fonts.footer)) + Metrics.hintGap } ?? 0
        width += parts.hints.map(Self.hintWidth).reduce(0, +) + CGFloat(max(parts.hints.count - 1, 0)) * Metrics.hintGap
        width += (model.detailHint.map(Self.hintWidth) ?? model.detail.map { ceil(Self.width($0, Fonts.detail)) }).map { $0 + 16 } ?? 0
        return width + settingsReserve
    }
}
