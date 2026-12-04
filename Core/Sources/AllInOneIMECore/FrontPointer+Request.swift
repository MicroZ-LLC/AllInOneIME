import Foundation

// MARK: - A request as the pointing rule reads it (`FrontPointer`)

extension FrontPointer {
    /// A request typed after @, normalised (`FrontPointer`'s first step), once it passed R1 and R2's longer limit (nil
    /// otherwise); R3, and R2's shorter limit for a bare demonstrative, are `pointers`.
    struct Request {
        /// Its characters as typed (lowercased where that changed how many there are).
        let original: [Character]
        /// What is left once normalised.
        let units: [Unit]
        /// Where normalising took characters out (fillers; at the end, punctuation and particles).
        private(set) var dropped: [Int] = []
        /// The units inside a phrase that points at nothing (`exceptions`).
        private(set) var blocked: Set<Int> = []
        /// It ended with a German separable particle, dropped: the verb closes a frame around its last word ("fasse das
        /// zusammen").
        private(set) var closedBySeparable = false
        /// Longer than R2 allows a bare demonstrative ("this", "这个"): only one before a front noun, or a place, points.
        private(set) var beyondBare = false

        init?(_ text: String, final: Bool) {
            let lower = Array(text.lowercased())
            original = lower.count == text.count ? Array(text) : lower
            guard !Self.isContent(lower) else { return nil }  // R1
            var all = FrontPointer.units(lower)
            // Still being typed: the word at the end may yet become another ("esto" → "estoy").
            if !final, let last = lower.last(where: { !$0.isWhitespace }), last.isLetter || last.isNumber, !isUnspaced(last),
               all.last?.kind == .word {
                all[all.count - 1].open = true
            }
            var kept: [Unit] = [], index = 0
            while index < all.count {
                if let filler = fillers.first(where: { match($0, at: index, in: all) }) {
                    dropped += all[index..<index + filler.units.count].flatMap(\.range)
                    index += filler.units.count
                } else {
                    kept.append(all[index])
                    index += 1
                }
            }
            while let last = kept.last {
                let count: Int? = last.kind == .mark ? 1
                    : trailing.first { match($0, at: kept.count - $0.units.count, in: kept) }?.units.count
                guard let count else { break }
                if count == 1, separable.contains(last.text) { closedBySeparable = true }
                dropped += kept.suffix(count).flatMap(\.range)
                kept.removeLast(count)
            }
            units = kept
            // R2: a text, not a request about one.
            let words = units.filter { $0.kind == .word }.count, characters = units.filter { $0.kind == .unspaced }.count
            guard words <= namedLimit.words, characters <= namedLimit.characters else { return nil }
            beyondBare = words > bareLimit.words || characters > bareLimit.characters
            for start in units.indices {
                for phrase in exceptions where match(phrase, at: start, in: units) { blocked.formUnion(start..<start + phrase.units.count) }
            }
        }

        /// R1: a colon, a line break, a quote mark (an apostrophe inside a word is none), a link or an email address.
        static func isContent(_ characters: [Character]) -> Bool {
            for (index, character) in characters.enumerated() {
                if ":：\"“”„「」『』«»‹›".contains(character) || character.isNewline { return true }
                guard "'‘’".contains(character) else { continue }
                let inWord = index > 0 && characters[index - 1].isLetter && index + 1 < characters.count && characters[index + 1].isLetter
                if !inWord { return true }
            }
            return String(characters).split(whereSeparator: \.isWhitespace).contains { isAddress($0) }
        }

        /// An email address ("a@b.c") or a web address ("www.…", "example.com/…").
        static func isAddress(_ token: Substring) -> Bool {
            if token.hasPrefix("www.") { return true }
            if let at = token.firstIndex(of: "@"), at > token.startIndex,
               let dot = token[at...].firstIndex(of: "."), token.index(after: dot) < token.endIndex, token.index(after: at) < dot {
                return true
            }
            let host = token.prefix { $0 != "/" }
            guard let dot = host.lastIndex(of: "."), dot > host.startIndex else { return false }
            let name = host[..<dot]
            return webDomains.contains(String(host[host.index(after: dot)...]))
                && name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "-.".contains($0)) }
        }

        static let webDomains: Set<String> = ["com", "org", "net", "io", "dev", "app", "ai", "co", "cn", "jp", "kr", "de", "fr",
                                              "es", "br", "uk", "edu", "gov", "me", "tv"]

        // MARK: R3

        /// Where it points at the window (units' ranges): each pointer in pointing position, with the front noun after
        /// it. `converts`: `@translate` and `@improve`, where "this into Japanese" points.
        func pointers(converts: Bool) -> [Range<Int>] {
            var found: [Range<Int>] = [], start = 0
            while start < units.count {
                if let range = pointer(at: start, converts: converts) {
                    found.append(range)
                    start = range.upperBound
                } else {
                    start += 1
                }
            }
            return found
        }

        private func pointer(at start: Int, converts: Bool) -> Range<Int>? {
            for place in places where match(place, at: start, in: units) && free(start, place) {
                if place.units == ["以", "上"], start > 0, units[start - 1].text.last?.isNumber == true { continue }
                return start..<start + place.units.count
            }
            for word in demonstratives where match(word.phrase, at: start, in: units) && free(start, word.phrase) {
                let end = start + word.phrase.units.count
                if let noun = frontNouns.first(where: { match($0, at: end, in: units, open: true) }) {
                    return start..<end + noun.units.count
                }
                guard word.pronoun, !beyondBare else { continue }
                if !word.far && (end == units.count || converts && goesInto(at: end)) || inFrame(word, start, end) {
                    return start..<end
                }
            }
            return nil
        }

        private func free(_ start: Int, _ phrase: Phrase) -> Bool {
            !(start..<start + phrase.units.count).contains { blocked.contains($0) }
        }

        /// Whether the demonstrative at `start..<end` stands in a closed frame of its language: asked about ("what does this
        /// mean", "这个怎么回", "これは何", "이게 뭐야", "ça veut dire quoi", "qué significa eso") or worked on ("把这个…",
        /// "fasse das zusammen").
        private func inFrame(_ word: Demonstrative, _ start: Int, _ end: Int) -> Bool {
            let meaning = meaningAsked.contains { match($0, at: start - $0.units.count, in: units) }
            switch word.tongue {
            case .english:
                return start >= 2 && units[start - 2].text == "what" && ["does", "do"].contains(units[start - 1].text)
                    && end < units.count && !units[end].open && ["mean", "say"].contains(units[end].text)
            case .french:
                return meaning || match(FrontPointer.veutDire, at: end, in: units)
            case .chinese:
                if start > 0, chineseObjectMarks.contains(units[start - 1].text) { return true }
                let next = end < units.count && units[end].text == "是" ? end + 1 : end
                return chineseFrames.contains { match($0, at: next, in: units) }
            case .japanese:
                return japaneseRequest(after: end)
            case .korean:
                return end < units.count && units[end].kind == .word && koreanRequests.contains { units[end].text.hasPrefix($0) }
            case .german:
                return meaning || closedBySeparable && end == units.count
            case .spanish, .portuguese:
                return meaning
            }
        }

        /// After これ or それ: a particle or none, then only a request ("を要約して", "は何", "にどう返信する", "を英語に翻訳して").
        private func japaneseRequest(after end: Int) -> Bool {
            var rest = units[end...].map(\.text).joined()
            if let particle = japaneseParticles.first(where: { rest.hasPrefix($0) }) { rest.removeFirst(particle.count) }
            if let language = japaneseLanguages.first(where: { rest.hasPrefix($0 + "に") }) { rest.removeFirst(language.count + 1) }
            if japaneseEndings.contains(rest) { return true }
            if rest.hasPrefix("どう") { rest.removeFirst(2) }
            if let verb = japaneseVerbs.first(where: { rest.hasPrefix($0) }) { rest.removeFirst(verb.count) }
            return japaneseEndings.contains(rest)
        }

        /// "into <language>" (or 翻成 <language>) and nothing after it.
        private func goesInto(at index: Int) -> Bool {
            into.contains { verb in
                let next = index + verb.units.count
                return match(verb, at: index, in: units)
                    && languages.contains { match($0, at: next, in: units) && next + $0.units.count == units.count }
            }
        }

        /// `range` with what joins it to the rest: 把 before it, 的 or 说的 after it ("把这个", "上面的", "上面说的").
        func joined(_ range: Range<Int>) -> Range<Int> {
            let lower = range.lowerBound > 0 && chineseObjectMarks.contains(units[range.lowerBound - 1].text)
                ? range.lowerBound - 1 : range.lowerBound
            let joiner = joiners.first { match($0, at: range.upperBound, in: units) }
            return lower..<range.upperBound + (joiner?.units.count ?? 0)
        }
    }

    /// R2: the most words, and Chinese or Japanese characters, a request may have and still point. A bare demonstrative
    /// says little of what it stands for, so the request around it must be short ("I think this is a good idea" is a
    /// text); a front noun or a place says it outright ("what does this page say about revenue").
    static let bareLimit = (words: 6, characters: 15)
    static let namedLimit = (words: 12, characters: 30)

    static let veutDire = Phrase("veut dire")
    static let joiners: [Phrase] = phrases(["说的", "說的", "发的", "發的", "的"])

    /// Whether `phrase` is in `units` at `start`, unit by unit: the same text, a word that is still being typed never; a
    /// Korean phrase's last word only its start (a particle may follow), being typed too where `open` allows it.
    static func match(_ phrase: Phrase, at start: Int, in units: [Unit], open: Bool = false) -> Bool {
        guard start >= 0, start + phrase.units.count <= units.count else { return false }
        for (offset, text) in phrase.units.enumerated() {
            let unit = units[start + offset]
            if phrase.prefix, offset == phrase.units.count - 1 {
                guard unit.kind == .word, unit.text.hasPrefix(text), !unit.open || open else { return false }
            } else {
                guard unit.text == text, !unit.open else { return false }
            }
        }
        return true
    }
}
