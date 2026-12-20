import AllInOneIMECore
import Foundation

public enum FieldTextReading {
    public struct Signals: Equatable, Sendable {
        public var length: Int
        public var selected: NSRange
        public var marked: NSRange

        public init(length: Int, selected: NSRange, marked: NSRange = NSRange(location: NSNotFound, length: 0)) {
            (self.length, self.selected, self.marked) = (length, selected, marked)
        }

        var toldLength: Int? { length > 0 && length != NSNotFound && length < Int(Int32.max) ? length : nil }
    }

    public static func read(_ signals: Signals, before beforeLimit: Int, after afterLimit: Int,
                            substring: (NSRange) -> String?) -> FieldText? {
        let (marked, selected) = (signals.marked, signals.selected)
        let around: NSRange
        if marked.length > 0, FieldReading.range(marked) != nil {
            around = marked
        } else if FieldReading.range(selected) != nil {
            around = selected
        } else {
            return nil
        }
        let (span, afterSpan) = (beforeLimit * 2, afterLimit * 2)
        guard let length = signals.toldLength else {
            return readToTheCaret(around.location, end: NSMaxRange(around), span: span, afterSpan: afterSpan,
                                  substring: substring)
        }
        let start = min(around.location, length)
        let end = min(NSMaxRange(around), length)
        let beforeRange = NSRange(location: max(0, start - span), length: start - max(0, start - span))
        let afterRange = NSRange(location: end, length: min(afterSpan, length - end))
        let before = beforeRange.length > 0 ? substring(beforeRange) : ""
        let after = afterRange.length > 0 ? substring(afterRange) : ""
        let readBack = (beforeRange.length > 0 && before != nil) || (afterRange.length > 0 && after != nil)
        guard readBack || (beforeRange.length == 0 && afterRange.length == 0) else { return nil }
        return FieldText(before: before ?? "", after: after ?? "")
    }

    static func readToTheCaret(_ caret: Int, end: Int, span: Int, afterSpan: Int,
                               substring: (NSRange) -> String?) -> FieldText? {
        let after = readAfter(end, span: afterSpan, substring: substring)
        guard caret > 0 else { return FieldText(before: "", after: after) }
        let from = max(0, caret - span)
        guard let before = substring(NSRange(location: from, length: caret - from)), !before.isEmpty else { return nil }
        return FieldText(before: before, after: after)
    }

    static func readAfter(_ caret: Int, span: Int, substring: (NSRange) -> String?) -> String {
        func read(_ length: Int) -> String? {
            guard let text = substring(NSRange(location: caret, length: length)), !text.isEmpty else { return nil }
            return text
        }
        guard span > 0, var best = read(1) else { return "" }
        if span > 1, let all = read(span) { return all }
        var (low, high) = (1, span - 1)
        while low < high {
            let middle = (low + high + 1) / 2
            if let text = read(middle) { (low, best) = (middle, text) } else { high = middle - 1 }
        }
        return best
    }
}
