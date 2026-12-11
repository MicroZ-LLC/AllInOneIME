import AllInOneIMECore
import AppKit

// Clipboard history's larger look at a text (0.7.8), beside the candidate panel where its image preview goes (the input
// method's ImagePreview.swift shows both, TextPreview.swift the text): which row is the image preview's rule
// (`ImagePreviewLayout.row`, over the rows with either), what of the text the core says to show
// (`ClipboardTextPreview`), and here how much of it fits and where, as AppKit's coordinates (points, y up).

/// How much of a clipboard text shows beside the panel, and where: up to `maxLines` lines as wrapped, in a window at most
/// `maxWidth` wide; on the panel's right, `ImagePreviewLayout.gap` from it, narrower there where the room up to the
/// screen's edge is less (`minWidth` at least), on its left only where even that doesn't fit; never over the panel.
public enum TextPreviewLayout {
    /// The widest the preview's window is, in points.
    public static let maxWidth: CGFloat = 340
    /// The narrowest it is made to fit on the panel's right (`frame`): narrower, too few words show on a line; it goes on
    /// the panel's left then.
    public static let minWidth: CGFloat = 160
    /// The most lines drawn, as the text wraps.
    public static let maxLines = 12
    /// The most of a text laid out: `maxLines` lines at `maxWidth` hold far fewer characters, so a 100,000-character copy
    /// is never laid out whole (on the main thread) to show its start.
    static let laidOutLimit = 4_000

    /// What of a text shows: its start, `text` (with "…" after it where `ellipsis`: it stops inside a line), on `lines`
    /// lines as wrapped; `cut` when that isn't all of it, `hiddenLines` the text's lines not started (a line partly shown
    /// counts as shown); `size` the room it takes.
    public struct Fitted: Equatable, Sendable {
        public var text: String
        public var lines: Int
        public var cut: Bool
        public var hiddenLines: Int
        public var ellipsis: Bool
        public var size: CGSize

        public init(text: String, lines: Int, cut: Bool, hiddenLines: Int, ellipsis: Bool, size: CGSize) {
            (self.text, self.lines, self.cut, self.hiddenLines, self.ellipsis, self.size) = (text, lines, cut, hiddenLines, ellipsis, size)
        }
    }

    /// `text` (a body: `ClipboardTextPreview.body`, its lines parted by "\n") wrapped at `width` in `font`, as `laidOut`
    /// draws it (`attributes`): whole when it takes `maxLines` lines or fewer; else its first `maxLines` lines, the last
    /// made room for a "…" when the text goes on within it. Laid out from its first `laidOutLimit` characters only.
    @MainActor public static func fit(_ text: String, width: CGFloat, font: NSFont, maxLines: Int = TextPreviewLayout.maxLines) -> Fitted {
        let end = text.index(text.startIndex, offsetBy: laidOutLimit, limitedBy: text.endIndex) ?? text.endIndex
        let attributes = Self.attributes(font)
        let string = String(text[..<end]) as NSString
        let lines = laidOut(NSAttributedString(string: string as String, attributes: attributes), width: width) { layout, _ in
            var lines: [(end: Int, bottom: CGFloat, width: CGFloat)] = []
            layout.enumerateLineFragments(forGlyphRange: NSRange(location: 0, length: layout.numberOfGlyphs)) { rect, used, _, glyphs, stop in
                let characters = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
                lines.append((characters.upperBound, rect.maxY, used.width))
                if lines.count > maxLines { stop.pointee = true }
            }
            return lines
        }
        let count = min(lines.count, maxLines)
        guard count > 0 else { return Fitted(text: "", lines: 0, cut: !text.isEmpty, hiddenLines: 0, ellipsis: false, size: .zero) }
        let height = ceil(lines[count - 1].bottom)
        var widest = lines.prefix(count).map(\.width).max() ?? 0
        if lines.count <= maxLines, end == text.endIndex, lines[count - 1].end == string.length {
            return Fitted(text: text, lines: count, cut: false, hiddenLines: 0, ellipsis: false, size: CGSize(width: ceil(widest), height: height))
        }
        var shown = string.substring(to: lines[count - 1].end)
        if shown.last?.isNewline == true { shown.removeLast() }
        // Stopped inside a line (not at its end): its last line shortened to make room for the "…".
        let ellipsis = text.utf8.dropFirst(shown.utf8.count).first != UInt8(ascii: "\n")
        if ellipsis {
            let start = count > 1 ? lines[count - 2].end : 0
            let last = shortened(string.substring(with: NSRange(location: start, length: lines[count - 1].end - start)), width: width,
                                 attributes: attributes)
            shown = string.substring(to: start) + last.text
            widest = max(lines.prefix(count - 1).map(\.width).max() ?? 0, last.width)
        }
        let hidden = text.utf8.dropFirst(shown.utf8.count).reduce(0) { $1 == UInt8(ascii: "\n") ? $0 + 1 : $0 }
        return Fitted(text: shown, lines: count, cut: true, hiddenLines: hidden, ellipsis: ellipsis,
                      size: CGSize(width: min(ceil(widest), width), height: height))
    }

    /// A preview's text in `font`, `color` (nil: none, to measure): its lines `lineSpacing` further apart than the font's
    /// own (the mockup's, owner-approved: a line about 1.5 times the font's size), each from the left edge (a right-to-left
    /// one too: the window hugs the widest line, so there may be no room right of it to align to).
    public static func attributes(_ font: NSFont, color: NSColor? = nil) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .left
        paragraph.lineSpacing = lineSpacing
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: paragraph]
        if let color { attributes[.foregroundColor] = color }
        return attributes
    }

    /// Between two lines of the text, more than the font's own.
    public static let lineSpacing: CGFloat = 3

    /// `text` laid out at `width` from the top (TextKit's, no padding in its line: as `fit` measures it and the preview
    /// draws it), for `body` to read or draw.
    public static func laidOut<T>(_ text: NSAttributedString, width: CGFloat, _ body: (NSLayoutManager, NSTextContainer) -> T) -> T {
        let storage = NSTextStorage(attributedString: text), layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: width, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        return withExtendedLifetime(storage) { body(layout, container) }
    }

    /// The longest start of `line` that fits `width` with "…" after it (whole characters, the spaces before the "…"
    /// dropped), and how wide it is with it.
    static func shortened(_ line: String, width: CGFloat, attributes: [NSAttributedString.Key: Any]) -> (text: String, width: CGFloat) {
        let characters = Array(line)
        func head(_ count: Int) -> String {
            var head = String(characters.prefix(count))
            while head.last?.isWhitespace == true { head.removeLast() }
            return head
        }
        func measured(_ head: String) -> CGFloat { ceil(((head + "…") as NSString).size(withAttributes: attributes).width) }
        var low = 0, high = characters.count
        while low < high {
            let mid = (low + high + 1) / 2
            if measured(head(mid)) <= width { low = mid } else { high = mid - 1 }
        }
        let shown = head(low)
        return (shown, measured(shown))
    }

    /// Where the preview goes beside `panel`, its top at `rowTop` (the row it shows), sized by `size` (the window's size
    /// at most the width it is given: the text wrapped there): on the panel's right, `ImagePreviewLayout.gap` from it,
    /// every time the room there up to `visible`'s right edge is `minWidth` at least, given that room up to `maxWidth`;
    /// only where it isn't (the panel at the screen's right edge), on the panel's left the same way. Moved up or down onto
    /// `visible`; never over the panel. Nil: no room on either side (or it is taller than `visible`).
    public static func frame(panel: CGRect, rowTop: CGFloat, visible: CGRect, size: (CGFloat) -> CGSize) -> CGRect? {
        let right = panel.maxX + ImagePreviewLayout.gap, left = panel.minX - ImagePreviewLayout.gap
        let roomRight = (visible.maxX - right).rounded(.down), roomLeft = (left - visible.minX).rounded(.down)
        func sized(_ room: CGFloat) -> CGSize {
            let width = min(room, maxWidth), wanted = size(width)
            return CGSize(width: min(wanted.width, width), height: wanted.height)
        }
        let x: CGFloat, outer: CGSize
        if right >= visible.minX, roomRight >= minWidth {
            outer = sized(roomRight)
            x = right
        } else if left <= visible.maxX, roomLeft >= minWidth {
            outer = sized(roomLeft)
            x = left - outer.width
        } else {
            return nil
        }
        guard outer.width > 0, outer.height > 0, outer.height <= visible.height else { return nil }
        let y = min(max(rowTop - outer.height, visible.minY), visible.maxY - outer.height)
        return CGRect(x: x, y: y, width: outer.width, height: outer.height)
    }
}
