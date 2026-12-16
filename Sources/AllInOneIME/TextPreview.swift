import AllInOneIMECore
import AllInOneIMEMac
import AppKit

/// Clipboard history's larger look at a text (0.7.8): beside the candidate panel, in the image preview's window and by
/// its rule (the row under the pointer, else the chosen one: `ImagePreview.apply`), more of the text of a row that shows
/// only its start (`ClipboardTextPreview.applies`: a text of more than one line, or a line cut short with "…"). The text
/// as copied, its indentation and the blank lines inside it kept (`ClipboardTextPreview.body`), wrapped in up to 12
/// lines in a window up to 340 pt wide (`TextPreviewLayout`), "…" where it stops inside a line, and under it a line
/// saying how long it is or what didn't show (`ClipboardTextPreview.footer`). Where it goes is the image preview's: on
/// the panel's right, its top at the row's, narrower there to fit (160 pt at least), on the left only where even that
/// doesn't fit, never over the panel. Pointing at a row changes nothing (the choice, the text, the keys). What it shows
/// is logged as counts, never the text.
extension ImagePreview {
    /// The preview made last, for the same text at the same width again (each key brings the preview up to date); dropped
    /// as the panel hides (`hide`): no copied text kept past it.
    static var made: (full: String, width: CGFloat, shown: TextShown)?

    /// Row `index`'s whole text, where the row shows only the start of it; nil: none (an image's row, a text the row
    /// shows whole, another list's row).
    static func previewedText(of view: CandidateView, _ index: Int) -> String? {
        let rows = view.model.rows
        guard rows.indices.contains(index), let full = rows[index].fullText else { return nil }
        let truncated = view.rowLayouts.indices.contains(index) && view.rowLayouts[index].cut != nil
        return ClipboardTextPreview.applies(fullText: full, rowText: rows[index].text, truncated: truncated) ? full : nil
    }

    /// Row `index`'s text, `full`, beside `panel` on `screen`: as much as fits where `TextPreviewLayout.frame` puts it;
    /// gone without room.
    func applyText(_ full: String, row index: Int, panel: CandidatePanel, screen: NSScreen) {
        let count = panel.view.model.rows.count
        guard let row = rowFrame(index, in: panel) else { return hide() }
        var text: TextShown?
        let frame = TextPreviewLayout.frame(panel: panel.frame, rowTop: row.maxY, visible: screen.visibleFrame) { width in
            let made = Self.preview(of: full, width: width)
            text = made
            return made.size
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

    /// `full`'s preview in a window `width` wide at most, made once for the same text and width.
    static func preview(of full: String, width: CGFloat) -> TextShown {
        if let made, made.width == width, made.full == full { return made.shown }
        let body = ClipboardTextPreview.body(full)
        let shown = TextShown(body, lines: ClipboardTextPreview.lineCount(body), characters: full.count, width: width)
        made = (full, width, shown)
        return shown
    }
}

/// A text's preview as drawn (`ImagePreviewView.drawText`): what of it fits (`fitted`, wrapped at `textWidth`), the line
/// under it below a hairline at `ruleY`, and the window's size: as wide as the widest line, the footer's included, but
/// `TextPreviewLayout.minWidth` at least (no narrower than the room it was given).
struct TextShown: Equatable {
    var fitted: TextPreviewLayout.Fitted
    var footer: String
    var textWidth: CGFloat
    var ruleY: CGFloat
    var size: CGSize

    /// `body` (`lines` lines, `characters` the copied text's) in a window `width` wide at most.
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
    /// The text's font: the panel's status line's, a little smaller than a row's, so more of it shows.
    static let textFont = NSFont.systemFont(ofSize: 13)
    /// From the window's edge to the text: the panel's padding and a row's inset, as the panel's rows have.
    static let textInset = NSSize(width: CandidateView.Metrics.padding + CandidateView.Metrics.rowInsetX,
                                  height: CandidateView.Metrics.padding + CandidateView.Metrics.rowInsetY)

    /// The line under the text, as the panel's footer looks.
    static func footerText(_ footer: String) -> NSAttributedString {
        let color: NSColor = CandidateView.increasesContrast ? .labelColor : .secondaryLabelColor
        return NSAttributedString(string: footer, attributes: [.font: CandidateView.Fonts.footer, .foregroundColor: color])
    }

    /// `text`: its start as fitted, laid out as `TextPreviewLayout.fit` measured it, "…" after it where it stops inside a
    /// line; a hairline under it as over the panel's footer, and the line under that.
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
