import Foundation

extension Redaction {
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
    /// like `AT&T` or `R&D` are still hidden inside XML-escaped context layers.
    static func customWordRegexes(_ words: [String]) -> [NSRegularExpression] {
        var out: [NSRegularExpression] = []
        for word in words {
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

    /// The value kept for a matched span: if a custom `.item` matched in XML-escaped form inside an XML-escaped prompt
    /// layer (`@reply`, screenshots, front window, Chrome page), returns the unescaped form so `restore` puts back
    /// `AT&T` rather than `AT&amp;T`. In raw user text (such as HTML source), preserves the matched spelling as typed.
    static func canonicalValue(_ item: Found, in text: String, ns: NSString, customWords: [String]) -> String {
        let matched = ns.substring(with: item.range)
        guard item.kind == .item, matched.contains("&") else { return matched }
        let unescaped = xmlUnescaped(matched)
        guard unescaped != matched else { return matched }
        let folded = unescaped.precomposedStringWithCompatibilityMapping.lowercased()
        let hasUnescaped = customWords.contains {
            $0.precomposedStringWithCompatibilityMapping.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == folded
        }
        guard hasUnescaped, isInEscapedLayer(item.range, in: text, ns: ns) else { return matched }
        return unescaped
    }

    /// Whether `range` (UTF-16) lies inside an XML-escaped prompt layer produced by `Prompt.replyMessage`,
    /// `Prompt.withScreenshot`, `Prompt.withFrontContext`, or `PageContext.layers()`.
    static func isInEscapedLayer(_ range: NSRange, in text: String, ns: NSString) -> Bool {
        escapedLayerRanges(in: text, ns: ns).contains {
            NSLocationInRange(range.location, $0) && NSMaxRange(range) <= NSMaxRange($0)
        }
    }

    private static let replyTags: [(name: String, escaped: Bool)] = [
        ("intent", true), ("reply_language", false), ("selected_text", true), ("their_message", true),
        ("screenshot", true), ("window", true), ("field_before_caret", true), ("field_after_caret", true),
    ]

    private static let chromePageMarker = "\n\n---\nContext from the Google Chrome page the user is on "
        + "(read by AllInOneIME; only part of the page):\n\n"

    /// UTF-16 ranges of XML-escaped prompt layers in `text`.
    static func escapedLayerRanges(in text: String, ns: NSString) -> [NSRange] {
        var ranges = replyEscapedRanges(in: ns)
        ranges += prefixedBlockRanges(marker: Prompt.screenshotRule + "\n<screenshot_text>\n",
                                      close: "\n</screenshot_text>", in: ns)
        ranges += prefixedBlockRanges(marker: Prompt.frontContextRule + "\n<front_window ",
                                      close: "\n</front_window>", in: ns)
        let pageMarker = ns.range(of: chromePageMarker)
        if pageMarker.location != NSNotFound {
            let start = NSMaxRange(pageMarker)
            let note = ns.range(of: "\n\n<note>", range: NSRange(location: start, length: ns.length - start))
            let end = note.location != NSNotFound ? note.location : ns.length
            if end > start { ranges.append(NSRange(location: start, length: end - start)) }
        }
        return ranges
    }

    /// Ranges inside a `Prompt.replyMessage` (plus optional trailing `<page>...</page>`): returns empty unless the whole
    /// string is a valid sequence of `@reply` tags (so `Prompt.question(_:about:)`'s raw `<selected_text>` isn't matched).
    private static func replyEscapedRanges(in ns: NSString) -> [NSRange] {
        var pos = 0, out: [NSRange] = [], matchedAny = false
        while pos < ns.length {
            guard let step = nextReplyTag(in: ns, at: pos) else { break }
            matchedAny = true
            if let range = step.escapedRange { out.append(range) }
            pos = step.nextPos
        }
        guard matchedAny else { return [] }
        if pos == ns.length { return out }
        if let pageRange = trailingPageRange(in: ns, at: pos) { return out + [pageRange] }
        return []
    }

    private static func nextReplyTag(in ns: NSString, at pos: Int) -> (escapedRange: NSRange?, nextPos: Int)? {
        for (tag, escaped) in replyTags {
            let open = "<\(tag)>"
            guard hasPrefix(open, in: ns, at: pos) else { continue }
            let bodyStart = pos + (open as NSString).length
            let close = "</\(tag)>"
            let found = ns.range(of: close, range: NSRange(location: bodyStart, length: ns.length - bodyStart))
            guard found.location != NSNotFound else { return nil }
            var next = NSMaxRange(found)
            if next < ns.length, ns.character(at: next) == 0x0A { next += 1 }
            let range = escaped ? NSRange(location: bodyStart, length: found.location - bodyStart) : nil
            return (range, next)
        }
        return nil
    }

    private static func trailingPageRange(in ns: NSString, at pos: Int) -> NSRange? {
        let open = "<page>\n", close = "\n</page>"
        guard hasPrefix(open, in: ns, at: pos) else { return nil }
        let bodyStart = pos + (open as NSString).length
        let found = ns.range(of: close, range: NSRange(location: bodyStart, length: ns.length - bodyStart))
        guard found.location != NSNotFound, NSMaxRange(found) == ns.length else { return nil }
        return NSRange(location: bodyStart, length: found.location - bodyStart)
    }

    private static func prefixedBlockRanges(marker: String, close: String, in ns: NSString) -> [NSRange] {
        var out: [NSRange] = [], search = 0
        while search < ns.length {
            let found = ns.range(of: marker, range: NSRange(location: search, length: ns.length - search))
            guard found.location != NSNotFound else { break }
            let validBoundary = found.location == 0
                || (found.location >= 2 && ns.substring(with: NSRange(location: found.location - 2, length: 2)) == "\n\n")
            let bodyStart = NSMaxRange(found)
            guard validBoundary else { search = bodyStart; continue }
            let end = ns.range(of: close, range: NSRange(location: bodyStart, length: ns.length - bodyStart))
            guard end.location != NSNotFound else { break }
            out.append(NSRange(location: bodyStart, length: end.location - bodyStart))
            search = NSMaxRange(end)
        }
        return out
    }

    private static func hasPrefix(_ prefix: String, in ns: NSString, at pos: Int) -> Bool {
        let len = (prefix as NSString).length
        guard pos + len <= ns.length else { return false }
        return ns.compare(prefix, options: [], range: NSRange(location: pos, length: len)) == .orderedSame
    }
}
