import AllInOneIMECore
import AppKit

public enum TextPreviewLayout {
    public static let maxWidth: CGFloat = 340
    public static let minWidth: CGFloat = 160
    public static let maxLines = 12
    static let laidOutLimit = 4_000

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

    @MainActor public static func fit(_ text: String, width: CGFloat, font: NSFont, maxLines: Int = TextPreviewLayout.maxLines) -> Fitted {
        let end = text.index(text.startIndex, offsetBy: laidOutLimit, limitedBy: text.endIndex) ?? text.endIndex
        let attributes = Self.attributes(font)
        let string = String(text[..<end]) as NSString
        let lines = laidOut(NSAttributedString(string: string as String, attributes: attributes), width: width) { layout, _ in
            var lines: [(end: Int, bottom: CGFloat, width: CGFloat)] = []
            layout.enumerateLineFragments(forGlyphRange: NSRange(location: 0, length: layout.numberOfGlyphs)) {
                rect, used, _, glyphs, stop in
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
            return Fitted(
                text: text, lines: count, cut: false, hiddenLines: 0, ellipsis: false, size: CGSize(width: ceil(widest), height: height))
        }
        var shown = string.substring(to: lines[count - 1].end)
        if shown.last?.isNewline == true { shown.removeLast() }
        let ellipsis = text.utf8.dropFirst(shown.utf8.count).first != UInt8(ascii: "\n")
        if ellipsis {
            let start = count > 1 ? lines[count - 2].end : 0
            let last = shortened(
                string.substring(with: NSRange(location: start, length: lines[count - 1].end - start)), width: width,
                attributes: attributes)
            shown = string.substring(to: start) + last.text
            widest = max(lines.prefix(count - 1).map(\.width).max() ?? 0, last.width)
        }
        let hidden = text.utf8.dropFirst(shown.utf8.count).reduce(0) { $1 == UInt8(ascii: "\n") ? $0 + 1 : $0 }
        return Fitted(
            text: shown, lines: count, cut: true, hiddenLines: hidden, ellipsis: ellipsis,
            size: CGSize(width: min(ceil(widest), width), height: height))
    }

    public static func attributes(_ font: NSFont, color: NSColor? = nil) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .left
        paragraph.lineSpacing = lineSpacing
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: paragraph]
        if let color { attributes[.foregroundColor] = color }
        return attributes
    }

    public static let lineSpacing: CGFloat = 3

    public static func laidOut<T>(_ text: NSAttributedString, width: CGFloat, _ body: (NSLayoutManager, NSTextContainer) -> T) -> T {
        let storage = NSTextStorage(attributedString: text), layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: width, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        return withExtendedLifetime(storage) { body(layout, container) }
    }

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
