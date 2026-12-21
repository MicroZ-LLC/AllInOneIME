import CoreGraphics
import Foundation

extension ChordInlineText {
    public static let minimumNameLength = 16

    private static let openingParentheses: Set<Character> = ["(", "（"]
    private static let closingParentheses: Set<Character> = [")", "）"]
    private static let tailTrimmed: Set<Character> = [" ", ".", ",", ";", ":", "!", "?", "。", "，", "、", "；", "：", "！", "？"]
    private static let closingPunctuation: Set<Character> = ["。", "，", "、", "；", "：", "！", "？"]
    private static let continuation = "国"
    private static let cjkRanges: [ClosedRange<UInt32>] = [0x3000...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0xFF00...0xFFEF]

    public static func middleTruncated(_ name: String, keeping count: Int) -> String {
        guard count < name.count else { return name }
        var start = String(name.prefix((count + 1) / 2))
        while start.last?.isWhitespace == true { start.removeLast() }
        let end = String(name.suffix(count / 2)).drop { $0.isWhitespace }
        return start + "…" + end
    }

    public static func withoutTrailingParenthetical(_ name: String) -> String {
        guard let last = name.last, closingParentheses.contains(last) else { return name }
        var depth = 0
        var index = name.endIndex
        while index > name.startIndex {
            index = name.index(before: index)
            if closingParentheses.contains(name[index]) { depth += 1 }
            if openingParentheses.contains(name[index]) { depth -= 1 }
            if depth == 0 {
                let kept = name[..<index].trimmingCharacters(in: .whitespacesAndNewlines)
                return kept.isEmpty ? name : kept
            }
        }
        return name
    }

    public static func tailTruncated(_ sentence: String, width limit: CGFloat, fontSize: CGFloat) -> String {
        guard width(sentence, fontSize: fontSize) > limit else { return sentence }
        let characters = Array(sentence)
        func candidate(_ count: Int) -> String? {
            let body = withoutLoneWord(trimmedTail(String(characters[..<count])))
            guard !body.isEmpty else { return nil }
            let shortened = body + "…"
            return width(shortened, fontSize: fontSize) <= limit ? shortened : nil
        }
        let counts = Array(stride(from: characters.count - 1, through: 1, by: -1))
        for count in counts where isBreak(characters, count) {
            if let found = candidate(count) { return found }
        }
        for count in counts {
            if let found = candidate(count) { return found }
        }
        return String(sentence.prefix(1)) + "…"
    }

    public static func fitting(_ name: String, width limit: CGFloat, fontSize: CGFloat, sentence: (String) -> String) -> String {
        func fits(_ line: String) -> Bool { widthBeforeMoreText(line, fontSize: fontSize) <= limit }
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

    public static func fittingHead(_ name: String, before tail: String, width limit: CGFloat, fontSize: CGFloat,
                                   sentence: (String) -> String) -> String {
        fitting(name, width: limit - width(tail, fontSize: fontSize), fontSize: fontSize, sentence: sentence)
    }

    private static func widthBeforeMoreText(_ line: String, fontSize: CGFloat) -> CGFloat {
        let alone = width(line, fontSize: fontSize)
        guard let last = line.last, closingPunctuation.contains(last) else { return alone }
        let followed = width(line + continuation, fontSize: fontSize) - width(continuation, fontSize: fontSize)
        return max(alone, followed)
    }

    private static func trimmedTail(_ text: String) -> String {
        var result = Substring(text)
        while let last = result.last, tailTrimmed.contains(last) { result = result.dropLast() }
        return String(result)
    }

    private static func isCJK(_ character: Character) -> Bool {
        character.unicodeScalars.contains { scalar in cjkRanges.contains { $0.contains(scalar.value) } }
    }

    private static func isBreak(_ characters: [Character], _ count: Int) -> Bool {
        let (before, after) = (characters[count - 1], characters[count])
        return before == " " || after == " " || isCJK(before) || isCJK(after)
    }

    private static func withoutLoneWord(_ text: String) -> String {
        var end: String.Index?
        for mark in [". ", "! ", "? "] {
            if let range = text.range(of: mark, options: .backwards), end.map({ range.upperBound > $0 }) ?? true { end = range.upperBound }
        }
        if let index = text.lastIndex(where: { "。！？".contains($0) }) {
            let after = text.index(after: index)
            if end.map({ after > $0 }) ?? true { end = after }
        }
        guard let end else { return text }
        let word = text[end...]
        guard !word.isEmpty, !word.contains(" "), !word.contains(where: isCJK) else { return text }
        return trimmedTail(String(text[..<end]))
    }
}
