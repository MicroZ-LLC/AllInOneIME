import Foundation

extension SessionWeb {
    /// The web addresses in `text`, in order, each once: http(s) ones, and www. ones (as https); the punctuation after
    /// one isn't part of it.
    public static func addresses(in text: String) -> [URL] {
        var found: [URL] = []
        for (url, _) in spans(in: text) where !found.contains(url) { found.append(url) }
        return found
    }

    /// The web addresses in `text` as `addresses` reads them, each where it is in `text` (every one, a repeat too): what
    /// of a paste is an address, and its site (`Composer.followUpPasted`).
    static func spans(in text: String) -> [(url: URL, range: Range<String.Index>)] {
        guard let pattern = try? NSRegularExpression(pattern: #"(?i)\b(?:https?://|www\.)[^\s<>"'`，。、；：！？（）「」『』【】《》]+"#)
        else { return [] }
        return pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard var span = Range(match.range, in: text) else { return nil }
            while span.lowerBound < span.upperBound, ".,;:!?)]}'\"".contains(text[text.index(before: span.upperBound)]) {
                span = span.lowerBound..<text.index(before: span.upperBound)
            }
            var address = String(text[span])
            if address.lowercased().hasPrefix("www.") { address = "https://" + address }
            guard let url = URL(string: address), url.host?.isEmpty == false else { return nil }
            return (url, span)
        }
    }
}
