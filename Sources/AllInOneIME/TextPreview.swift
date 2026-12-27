import AllInOneIMECore
import AllInOneIMEMac
import AppKit

extension ImagePreview {
    static var made: (full: String, width: CGFloat, shown: TextShown)?

    static func previewedText(of view: CandidateView, _ index: Int) -> String? {
        let rows = view.model.rows
        guard rows.indices.contains(index), let full = rows[index].fullText else { return nil }
        let truncated = view.rowLayouts.indices.contains(index) && view.rowLayouts[index].cut != nil
        let applies = rows[index].previewsOriginal
            || ClipboardTextPreview.applies(fullText: full, rowText: rows[index].text, truncated: truncated)
        return applies ? full : nil
    }

    func applyText(_ full: String, row index: Int, panel: CandidatePanel, screen: NSScreen) {
        let count = panel.view.model.rows.count
        guard let row = rowFrame(index, in: panel) else { return hide() }
        var text: TextShown?
        let measured: (CGFloat) -> CGSize = { width in
            let made = Self.preview(of: full, width: width)
            text = made
            return made.size
        }
        let frame: CGRect?
        if let command = KeptCommandPanel.shared.frame {
            frame = BesideLayout.preview(of: panel.frame, command: command, visible: screen.visibleFrame, size: measured)
        } else {
            frame = TextPreviewLayout.frame(panel: panel.frame, rowTop: row.maxY, visible: screen.visibleFrame, size: measured)
        }
        guard let frame, let text else {
            tell("row \(index + 1) of \(count): text, no room beside the panel")
            return hide()
        }
        let appearing = shown == nil && textShown == nil
        (shown, textShown) = (nil, (index, frame))
        view.show(text: text)
        tell("row \(index + 1) of \(count): text, \(text.fitted.lines) lines drawn\(text.fitted.cut ? ", cut" : ""), on the panel's "
             + "\(frame.minX >= panel.frame.maxX ? "right" : "left") at \(Int(frame.width)) × \(Int(frame.height)) pt")
        place(frame, beside: panel, appearing: appearing)
    }

    static func preview(of full: String, width: CGFloat) -> TextShown {
        if let made, made.width == width, made.full == full { return made.shown }
        let body = ClipboardTextPreview.body(full)
        let shown = TextShown(body, lines: ClipboardTextPreview.lineCount(body), characters: full.count, width: width)
        made = (full, width, shown)
        return shown
    }
}

struct TextShown: Equatable {
    var fitted: TextPreviewLayout.Fitted
    var footer: String
    var textWidth: CGFloat
    var ruleY: CGFloat
    var size: CGSize

    @MainActor init(_ body: String, lines: Int, characters: Int, width: CGFloat) {
        let inset = ImagePreviewView.textInset, gap = CandidateView.Metrics.footerGap
        textWidth = max(width - 2 * inset.width, 1)
        fitted = TextPreviewLayout.fit(body, width: textWidth, font: ImagePreviewView.textFont)
        footer = ClipboardTextPreview.footer(lines: lines, hidden: fitted.hiddenLines, characters: characters, cut: fitted.cut)
        let under = ImagePreviewView.footerText(footer)
            .boundingRect(with: NSSize(width: textWidth, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading])
        ruleY = inset.height + fitted.size.height + gap
        let hug = min(max(fitted.size.width, ceil(under.width)), textWidth) + 2 * inset.width
        size = CGSize(width: min(max(hug, TextPreviewLayout.minWidth), width), height: ruleY + gap + ceil(under.height) + inset.height)
    }
}

extension ImagePreviewView {
    static let textFont = NSFont.systemFont(ofSize: 13)
    static let textInset = NSSize(width: CandidateView.Metrics.padding + CandidateView.Metrics.rowInsetX,
                                  height: CandidateView.Metrics.padding + CandidateView.Metrics.rowInsetY)

    static func footerText(_ footer: String) -> NSAttributedString {
        let color: NSColor = CandidateView.increasesContrast ? .labelColor : CandidateView.quietNow
        return NSAttributedString(string: footer, attributes: [.font: CandidateView.Fonts.footer, .foregroundColor: color])
    }

    func drawText(_ text: TextShown) {
        let inset = Self.textInset
        let shown = NSAttributedString(string: text.fitted.text + (text.fitted.ellipsis ? "…" : ""),
                                       attributes: TextPreviewLayout.attributes(Self.textFont, color: .labelColor))
        TextPreviewLayout.laidOut(shown, width: text.textWidth) { layout, container in
            layout.drawGlyphs(forGlyphRange: layout.glyphRange(for: container), at: NSPoint(x: inset.width, y: inset.height))
        }
        CandidateView.hairline(y: text.ruleY, from: inset.width, to: bounds.width - inset.width)
        let top = text.ruleY + CandidateView.Metrics.footerGap
        Self.footerText(text.footer).draw(with: NSRect(x: inset.width, y: top, width: text.textWidth, height: max(bounds.height - top, 0)),
                                          options: [.usesLineFragmentOrigin, .usesFontLeading])
    }
}
