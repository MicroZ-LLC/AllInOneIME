import Foundation

extension Redaction {
    /// XML-escaped form of `text` as prompt layers (`Prompt.replyMessage`, `Prompt.withFrontContext`, `PageContext`)
    /// encode `&`, `<`, `>` and `"` before `Redaction.hide` runs.
    static func xmlEscaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    /// Reverses `xmlEscaped(_:)` for custom redaction words matched in XML-escaped prompt layers.
    static func xmlUnescaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    /// Regexes for `words`, plus the XML-escaped form of any word containing `&`, `<`, `>`, or `"` so custom words
    /// like `AT&T` or `R&D` are still hidden inside XML-escaped context layers.
    static func customWordRegexes(_ words: [String]) -> [NSRegularExpression] {
        var out: [NSRegularExpression] = []
        for word in words {
            if let direct = wordRegex(word) { out.append(direct) }
            let escaped = xmlEscaped(word)
            if escaped != word, let escapedRegex = wordRegex(escaped) { out.append(escapedRegex) }
        }
        return out
    }

    /// The value kept for a matched span: if a custom `.item` matched in XML-escaped form (e.g. `AT&amp;T` for custom
    /// word `AT&T`), returns the unescaped form so `restore` puts back `AT&T` rather than `AT&amp;T`.
    static func canonicalValue(_ matched: String, kind: Kind, customWords: [String]) -> String {
        guard kind == .item, matched.contains("&") else { return matched }
        let unescaped = xmlUnescaped(matched)
        guard unescaped != matched else { return matched }
        let folded = unescaped.precomposedStringWithCompatibilityMapping.lowercased()
        let hasUnescaped = customWords.contains {
            $0.precomposedStringWithCompatibilityMapping.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == folded
        }
        return hasUnescaped ? unescaped : matched
    }
}
