import Foundation

/// A prompt text together with the UTF-16 ranges of XML-escaped context layers built by `Prompt` or `PageContext`.
/// Passing these boundaries from prompt construction lets `Redaction` unescape matched custom words only inside
/// layers we actually escaped, never inside raw user input that happens to contain XML-like tags.
public struct PromptText: Equatable, Sendable {
    public var text: String
    public var escapedLayers: [NSRange]

    public init(_ text: String, escapedLayers: [NSRange] = []) {
        self.text = text
        self.escapedLayers = escapedLayers
    }

    /// Appends `other`, shifting its escaped-layer ranges by the current UTF-16 length.
    public mutating func append(_ other: PromptText) {
        let offset = (text as NSString).length
        text += other.text
        escapedLayers += other.escapedLayers.map { NSRange(location: $0.location + offset, length: $0.length) }
    }

    /// Returns a copy with `other` appended and its escaped-layer ranges shifted.
    public func appending(_ other: PromptText) -> PromptText {
        var copy = self
        copy.append(other)
        return copy
    }
}

extension Redaction {
    /// `text` with every value found replaced by its placeholder; a value seen before keeps its placeholder.
    public mutating func hide(_ text: String, escapedLayers: [NSRange] = []) -> String {
        hide([PromptText(text, escapedLayers: escapedLayers)])[0]
    }

    /// `texts` (the user's text, then a command's own prompt) hidden in order, numbered across them. Placeholder-
    /// shaped words in any of them are reserved first.
    public mutating func hide(_ texts: [String]) -> [String] {
        hide(texts.map { PromptText($0) })
    }

    /// `prompt.text` with every value found replaced by its placeholder, unescaping XML-escaped custom words only
    /// inside `prompt.escapedLayers`.
    public mutating func hide(_ prompt: PromptText) -> String {
        hide(prompt.text, escapedLayers: prompt.escapedLayers)
    }

    /// XML-escaped form of `text` inside element bodies (`Prompt.escaped`, `PageContext.layers`): `&`, `<`, `>`.
    static func xmlEscaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    /// XML-escaped form of `text` inside attributes (`Prompt.withFrontContext`, `PageContext.layers`): also `"`.
    static func xmlAttributeEscaped(_ text: String) -> String {
        xmlEscaped(text).replacingOccurrences(of: "\"", with: "&quot;")
    }

    /// Reverses XML escaping for custom redaction words matched in XML-escaped prompt layers.
    static func xmlUnescaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    /// Regexes for `words`, plus the XML-escaped forms of any word containing `&`, `<`, `>`, or `"` so custom words
    /// like `AT&T` or `R&D` are still hidden inside XML-escaped context layers. Each word is folded (NFKC) before it is
    /// escaped, as `wordRegex` and `Folded` fold: a full-width `AT＆T` is `AT&T`, which a layer holds as `AT&amp;T`.
    static func customWordRegexes(_ words: [String]) -> [NSRegularExpression] {
        var out: [NSRegularExpression] = []
        for word in words.map(\.precomposedStringWithCompatibilityMapping) {
            var forms = [word]
            let body = xmlEscaped(word)
            if !forms.contains(body) { forms.append(body) }
            let attr = xmlAttributeEscaped(word)
            if !forms.contains(attr) { forms.append(attr) }
            for form in forms {
                if let regex = wordRegex(form) { out.append(regex) }
            }
        }
        return out
    }

    /// The value kept for a matched span: if a custom `.item` matched in XML-escaped form inside an explicit
    /// XML-escaped prompt layer (`escapedLayers`), returns the unescaped form so `restore` puts back `AT&T` rather
    /// than `AT&amp;T`. Outside `escapedLayers` (raw user input), preserves the matched spelling as typed.
    static func canonicalValue(_ item: Found, ns: NSString, customWords: [String], escapedLayers: [NSRange] = []) -> String {
        let matched = ns.substring(with: item.range)
        guard item.kind == .item, matched.contains("&"), isInEscapedLayer(item.range, escapedLayers: escapedLayers) else {
            return matched
        }
        let unescaped = xmlUnescaped(matched)
        guard unescaped != matched else { return matched }
        let key = wordKey(unescaped)
        return customWords.contains { wordKey($0) == key } ? unescaped : matched
    }

    /// `text` as `wordRegex` matches it: folded (NFKC), in any case, any run of white space (a line break in a
    /// screenshot's `AT&T\nResearch`) as one space.
    static func wordKey(_ text: String) -> String {
        text.precomposedStringWithCompatibilityMapping.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }

    /// Whether `range` (UTF-16) lies completely inside one of the prompt-constructed `escapedLayers`.
    static func isInEscapedLayer(_ range: NSRange, escapedLayers: [NSRange]) -> Bool {
        escapedLayers.contains { NSLocationInRange(range.location, $0) && NSMaxRange(range) <= NSMaxRange($0) }
    }
}
