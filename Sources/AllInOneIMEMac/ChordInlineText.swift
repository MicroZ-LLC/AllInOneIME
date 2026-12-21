import AllInOneIMECore
import AppKit
import SwiftUI

public enum ChordInlineText {
    public enum Run: Equatable, Sendable {
        case text(String)
        case openBox
        case gap
    }

    public static let keyGap: CGFloat = 2

    private static let swiftUITextMargin: CGFloat = 1
    private static let swiftUIBoxMargin: CGFloat = 2
    private static let openBox: Character = "\u{2423}"
    private static let openingQuote: Character = "\u{201C}"
    private static let modifierSymbols: Set<Character> = ["⌃", "⌥", "⇧", "⌘"]
    private static let openingParentheses: Set<Character> = ["(", "（"]
    private static let closingParentheses: Set<Character> = [")", "）"]
    private static let tailTrimmed: Set<Character> = [" ", ".", ",", ";", ":", "!", "?", "。", "，", "、", "；", "：", "！", "？"]
    private static let clauseEnds: Set<Character> = ["。", "、", "，", "；", "：", "！", "？"]

    public static func runs(_ sentence: String) -> [Run] {
        let characters = Array(sentence)
        var runs: [Run] = []
        var cursor = 0
        func add(_ run: Run) {
            if case let .text(text) = run, text.isEmpty { return }
            if run == .gap, runs.last == .gap { return }
            runs.append(run)
        }
        for index in characters.indices where characters[index] == openBox {
            var start = index
            while start > cursor, modifierSymbols.contains(characters[start - 1]) { start -= 1 }
            let gapBefore = start > 0 && !characters[start - 1].isWhitespace && !clauseEnds.contains(characters[start - 1])
            let modifiers = String(characters[start..<index])
            if gapBefore {
                add(.text(String(characters[cursor..<start])))
                add(.gap)
                add(.text(modifiers))
            } else {
                add(.text(String(characters[cursor..<start]) + modifiers))
            }
            add(.openBox)
            if index + 1 < characters.count, !characters[index + 1].isWhitespace { add(.gap) }
            cursor = index + 1
        }
        add(.text(String(characters[cursor...])))
        return runs
    }

    public static func openBoxSize(fontSize: CGFloat) -> CGSize {
        let metrics = OpenBoxGlyph.metrics(size: fontSize, weight: .regular)
        return CGSize(width: metrics.width, height: metrics.height)
    }

    public static func openBoxBaselineOffset(fontSize: CGFloat) -> CGFloat {
        (OpenBoxGlyph.metrics(size: fontSize, weight: .regular).optionBottom * 4).rounded() / 4
    }

    public static func gapWidth(fontSize: CGFloat) -> CGFloat { 2 }

    public static func closingQuoteKern(fontSize: CGFloat) -> CGFloat { -0.11 * fontSize }

    public static func spoken(_ sentence: String, language: String) -> String {
        let space = KeyShortcut(keyCode: 0x31, modifiers: [], name: "")
        return sentence.replacingOccurrences(of: String(openBox), with: MagicChord.spokenName(space, language: language))
    }

    public static func text(_ sentence: String, fontSize: CGFloat) -> Text {
        let box = Box(fontSize: fontSize, snapped: true)
        return runs(sentence).reduce(Text(verbatim: "")) { text, run in
            switch run {
            case let .text(string): return text + kerned(string, fontSize: fontSize)
            case .openBox:
                guard let box else { return text + Text(verbatim: String(openBox)) }
                return text + Text(Image(nsImage: box.image(color: nil))).font(.system(size: fontSize)).baselineOffset(box.offset)
            case .gap: return text + Text(Image(nsImage: gapImage(fontSize: fontSize))).font(.system(size: fontSize))
            }
        }
    }

    public static func attributed(_ sentence: String, font: NSFont, color: NSColor) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let box = Box(fontSize: font.pointSize, snapped: false)
        let plain: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        func append(_ string: String) {
            let start = result.length
            result.append(NSAttributedString(string: string, attributes: plain))
            for range in closingQuoteSpans(string) {
                let span = NSRange(range, in: string)
                result.addAttribute(.kern, value: closingQuoteKern(fontSize: font.pointSize), range: NSRange(location: start + span.location, length: span.length))
            }
        }
        for run in runs(sentence) {
            switch run {
            case let .text(string): append(string)
            case .openBox:
                guard let box else { append(String(openBox)); continue }
                let attachment = NSTextAttachment()
                attachment.image = box.image(color: color)
                attachment.bounds = CGRect(x: 0, y: box.offset, width: box.strip + box.metrics.width, height: box.metrics.height)
                let character = NSMutableAttributedString(attachment: attachment)
                character.addAttributes(plain, range: NSRange(location: 0, length: character.length))
                result.append(character)
            case .gap:
                guard result.length > 0 else { continue }
                let last = NSRange(location: result.length - 1, length: 1)
                let kern = (result.attribute(.kern, at: last.location, effectiveRange: nil) as? CGFloat ?? 0) + gapWidth(fontSize: font.pointSize)
                result.addAttribute(.kern, value: kern, range: last)
            }
        }
        return result
    }

    public static func width(_ sentence: String, fontSize: CGFloat) -> CGFloat {
        let measured = attributed(sentence, font: .systemFont(ofSize: fontSize), color: .black).size().width.rounded(.up)
        return measured + (sentence.contains(openBox) ? swiftUIBoxMargin : swiftUITextMargin)
    }

    public static func middleTruncated(_ name: String, keeping count: Int) -> String {
        guard count < name.count else { return name }
        return String(name.prefix((count + 1) / 2)) + "…" + String(name.suffix(count / 2))
    }

    public static let minimumNameLength = 16

    public static func withoutTrailingParenthetical(_ name: String) -> String {
        guard let last = name.last, closingParentheses.contains(last),
              let open = name.lastIndex(where: { openingParentheses.contains($0) }) else { return name }
        let kept = name[..<open].trimmingCharacters(in: .whitespacesAndNewlines)
        return kept.isEmpty ? name : kept
    }

    public static func tailTruncated(_ sentence: String, width limit: CGFloat, fontSize: CGFloat) -> String {
        guard width(sentence, fontSize: fontSize) > limit else { return sentence }
        func fits(_ prefix: Substring) -> String? {
            let body = prefix.reversed().drop { tailTrimmed.contains($0) }.reversed()
            guard !body.isEmpty else { return nil }
            let candidate = String(body) + "…"
            return width(candidate, fontSize: fontSize) <= limit ? candidate : nil
        }
        for index in sentence.indices.reversed() where sentence[index] == " " {
            if let candidate = fits(sentence[..<index]) { return candidate }
        }
        for count in stride(from: sentence.count - 1, through: 1, by: -1) {
            if let candidate = fits(sentence.prefix(count)) { return candidate }
        }
        return String(sentence.prefix(1)) + "…"
    }

    public static func fitting(_ name: String, width limit: CGFloat, fontSize: CGFloat, sentence: (String) -> String) -> String {
        func fits(_ line: String) -> Bool { width(line, fontSize: fontSize) <= limit }
        let whole = sentence(name)
        if fits(whole) { return whole }
        let base = withoutTrailingParenthetical(name)
        if base != name, case let stripped = sentence(base), fits(stripped) { return stripped }
        for count in stride(from: base.count - 2, through: minimumNameLength, by: -1) {
            let shortened = sentence(middleTruncated(base, keeping: count))
            if fits(shortened) { return shortened }
        }
        let short = base.count >= minimumNameLength + 2 ? middleTruncated(base, keeping: minimumNameLength) : base
        return tailTruncated(sentence(short), width: limit, fontSize: fontSize)
    }

    private static func kerned(_ string: String, fontSize: CGFloat) -> Text {
        var text = Text(verbatim: "")
        var start = string.startIndex
        for range in closingQuoteSpans(string) {
            let before = Text(verbatim: String(string[start..<range.lowerBound]))
            text = text + before + Text(verbatim: String(string[range])).kerning(closingQuoteKern(fontSize: fontSize))
            start = range.upperBound
        }
        return text + Text(verbatim: String(string[start...]))
    }

    private static func closingQuoteSpans(_ string: String) -> [Range<String.Index>] {
        var spans: [Range<String.Index>] = []
        var previous: Range<String.Index>?
        var index = string.startIndex
        while index < string.endIndex {
            let next = string.index(after: index)
            if string[index] == openingQuote, let previous, string[previous].allSatisfy({ !$0.isWhitespace }) { spans.append(previous) }
            previous = index..<next
            index = next
        }
        return spans
    }

    private static func gapImage(fontSize: CGFloat) -> NSImage {
        NSImage(size: CGSize(width: gapWidth(fontSize: fontSize), height: 1), flipped: false) { _ in true }
    }

    private struct Box {
        var metrics: OpenBoxGlyph.Metrics
        var strip: CGFloat
        var offset: CGFloat

        init?(fontSize: CGFloat, snapped: Bool) {
            metrics = OpenBoxGlyph.metrics(size: fontSize, weight: .regular)
            guard metrics.width > 0, metrics.height > 0 else { return nil }
            let gap = max(0, ChordInlineText.keyGap - metrics.optionRightBearing)
            let onPixels = ((metrics.optionAdvance + gap) * 4).rounded() / 4 - metrics.optionAdvance
            strip = snapped ? max(0, onPixels) : gap
            offset = ChordInlineText.openBoxBaselineOffset(fontSize: fontSize)
        }

        func image(color: NSColor?) -> NSImage {
            let (metrics, strip) = (self.metrics, self.strip)
            let fill = color ?? NSColor.black
            let image = NSImage(size: CGSize(width: strip + metrics.width, height: metrics.height), flipped: false) { _ in
                guard let context = NSGraphicsContext.current?.cgContext else { return false }
                var move = CGAffineTransform(translationX: strip, y: 0)
                guard let moved = OpenBoxGlyph.path(metrics).copy(using: &move) else { return false }
                context.addPath(moved)
                context.setFillColor(fill.cgColor)
                context.fillPath()
                return true
            }
            image.isTemplate = color == nil
            return image
        }
    }
}
