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
        /// It ended with 一下 or 下 (particles after it or not), dropped: a verb right before it asks (`closesSoftened`).
        private(set) var endedSoftened = false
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
                // The 的 of a pointer ("他说的") or of 说的 ("上面说的") stays.
                if (documentPlaces + keptBeforeDe).contains(where: { match($0, at: kept.count - $0.units.count, in: kept) }) { break }
                let count: Int? = last.kind == .mark ? 1
                    : trailing.first { match($0, at: kept.count - $0.units.count, in: kept) }?.units.count
                guard let count else { break }
                if count == 1, separable.contains(last.text) { closedBySeparable = true }
                // The last thing dropped decides: "这个总结了一下" is no request.
                endedSoftened = softeners.contains { $0.units.count == count && match($0, at: kept.count - count, in: kept) }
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
        /// it. `converts`: `@translate` and `@improve`, where only a request that is the pointer points (`converted`).
        func pointers(converts: Bool) -> [Range<Int>] {
            if converts { return converted().map { [$0.pointer] } ?? [] }
            var found: [Range<Int>] = [], start = 0
            while start < units.count {
                if let range = pointer(at: start) {
                    found.append(range)
                    start = range.upperBound
                } else {
                    start += 1
                }
            }
            return found
        }

        private func pointer(at start: Int) -> Range<Int>? {
            for place in documentPlaces + whatIsThis where match(place, at: start, in: units) && free(start, place) {
                return start..<start + place.units.count
            }
            for place in locationWords where match(place, at: start, in: units) && free(start, place) {
                if locates(start, start + place.units.count) { return start..<start + place.units.count }
            }
            for word in demonstratives where match(word.phrase, at: start, in: units) && free(start, word.phrase) {
                let end = start + word.phrase.units.count
                if let noun = frontNouns.first(where: { match($0, at: end, in: units, open: true) }) {
                    return start..<end + noun.units.count
                }
                guard word.pronoun, !beyondBare else { continue }
                if !word.far && end == units.count && endsAsRequest(start) || inFrame(word, start, end) { return start..<end }
            }
            return nil
        }

        /// For `@translate` and `@improve` (0.7.7, revision 5): the request is only the pointer, else it is the text to
        /// work on. In order: 把 or 将, or none; one pointer (a demonstrative alone, as "this" or "这个" point as the last
        /// word, or before a front noun; a place); 的, 说的 or 发的, or none; then nothing, "into <language>" in any
        /// interface language ("这个翻成日语", "this page into Japanese", "これを英語に翻訳して", "이거 영어로", "dies ins
        /// Englische", "esto al inglés"; revision 6) and nothing after, or a separator and an instruction ("上面的，翻成日
        /// 语", "this page, more formal"; not "这个，我觉得不行": `instructs`). Never a frame ("这个怎么卖", "what does this
        /// mean") nor "这是什么". The pointer, and where what goes with it ends (the instruction after it:
        /// `FrontPointer.remainder`); nil: it doesn't point.
        func converted() -> (pointer: Range<Int>, end: Int)? {
            let start = units.first.map { chineseObjectMarks.contains($0.text) } == true ? 1 : 0
            guard let pointer = convertedPointer(at: start) else { return nil }
            var end = pointer.upperBound
            if let joiner = joiners.first(where: { match($0, at: end, in: units) }) { end += joiner.units.count }
            // Japanese marks what is translated with を: "これを英語に翻訳して".
            if end < units.count, units[end].text == "を", goesInto(at: end + 1) { end += 1 }
            guard end == units.count || goesInto(at: end) || separators.contains(units[end].text) && instructs(at: end + 1)
            else { return nil }
            return (pointer, end)
        }

        private func convertedPointer(at start: Int) -> Range<Int>? {
            if let place = allPlaces.first(where: { match($0, at: start, in: units) && free(start, $0) }) {
                return start..<start + place.units.count
            }
            for word in demonstratives where match(word.phrase, at: start, in: units) && free(start, word.phrase) {
                let end = start + word.phrase.units.count
                if let noun = frontNouns.first(where: { match($0, at: end, in: units, open: true) }) {
                    return start..<end + noun.units.count
                }
                if word.pronoun, !word.far, !beyondBare { return start..<end }
            }
            return nil
        }

        /// Whether the location word at `start..<end` ("above", "上面", "以上", "上の", "위의", "oben", "arriba") stands for
        /// what is above (0.7.7, revision 5): (1) the whole request, or (2) its start, before 的, 说的, 写的, 这, 内容, a front
        /// noun or a comma ("上面说的对吗", "上面，翻成日语"); (3) before a front noun, 的, の or 의 between or not ("上面的消
        /// 息", "上の内容", "위의 내용", "above message"); (4) after one ("the message above", "texto acima", "mensaje de
        /// arriba", "Nachricht oben"); (5) after 把 or 将, or a request verb, 一下 or 下 between or not ("总结上面", "总结一下
        /// 上面", "解释下上面", "translate above"), but for what someone says they will do ("我总结下上面": `saysWhoDoesIt`);
        /// (6) before one and 一下 or 下 that end the request, a helper between or not ("上面翻译下", "上面帮我总结下").
        /// Never next to an amount (`nextToAmount`). Elsewhere it says where a thing is ("书在桌子上面", "机の上の本", "the
        /// temperature is above 30").
        func locates(_ start: Int, _ end: Int) -> Bool {
            if nextToAmount(start, end) { return false }
            let noun = { (index: Int) in frontNouns.contains { match($0, at: index, in: self.units, open: true) } }
            if start == 0, end == units.count || noun(end) || locationFollowers.contains(where: { match($0, at: end, in: units) })
                || closesSoftened(start, end) {
                return true
            }
            if noun(end) || nounLinks.contains(where: { match($0, at: end, in: units) && noun(end + $0.units.count) }) { return true }
            let nounBefore = { (index: Int) in frontNouns.contains { match($0, at: index - $0.units.count, in: self.units) } }
            if nounBefore(start) || start > 1 && units[start - 1].text == "de" && nounBefore(start - 1) { return true }
            let verbEnd = verbEnd(before: start, me: false)
            if verbEnd > 0, chineseObjectMarks.contains(units[verbEnd - 1].text) { return true }
            return verbStart(requestVerbs, endingAt: verbEnd).map { !saysWhoDoesIt(before: $0) } ?? false
        }

        /// Whether the location word at `start..<end` is next to an amount, so "more than" or where a thing is (revision
        /// 6): 以上 after a number, a measure word or a time unit, or a unit after a number ("100以上", "三个月以上", "100MB以
        /// 上", "100 MB以上"); any of them before a number ("above 2GB", "上面100"), but for a number of front nouns ("上面3
        /// 条消息"), or of what a measure word for them counts ("总结上面3条": the fourth review's F4).
        private func nextToAmount(_ start: Int, _ end: Int) -> Bool {
            if units[start].text == "以", start > 0 {
                let before = units[start - 1]
                if before.text.contains(where: \.isNumber) || amounts.contains(before.text) { return true }
                if before.kind == .word, start > 1, units[start - 2].text.contains(where: \.isNumber) { return true }
            }
            guard end < units.count, let first = units[end].text.first, first.isNumber, !isUnspaced(first) else { return false }
            if end + 1 < units.count, frontMeasures.contains(units[end + 1].text) { return false }
            return !(end + 1...end + 2).contains { index in frontNouns.contains { match($0, at: index, in: units, open: true) } }
        }

        /// Whether a demonstrative that ends the request, at `start`, points there (0.7.7, revision 6): it is the whole
        /// request ("this", "这个", "これ", "이거"), or a request verb stands right before it, 一下, 下 or "me" between or
        /// not ("summarize this", "总结一下这个", "总结下这个", "看一下这个", "看下这个", "check this", "explain me this";
        /// "explain this to me", its "to me" dropped at the end), as a Japanese one with its ending does ("翻訳して、これ").
        /// Else it is a sentence ("I love this", "我很喜欢这个", "I need this"), as is what someone says they will do ("我看
        /// 下这个", "让他看下这个": `saysWhoDoesIt`); a closed frame points anyway (`inFrame`).
        private func endsAsRequest(_ start: Int) -> Bool {
            guard start > 0 else { return true }
            let end = verbEnd(before: start, me: true)
            let softened = softeners.contains { match($0, at: end, in: units) }
            if let verb = verbStart(askingVerbs + (softened ? [look] : []), endingAt: end) { return !saysWhoDoesIt(before: verb) }
            return japaneseVerb(before: start)
        }

        /// Where a verb before `index` ends: before 一下 or 下 (or, `me`, "me") right before `index`, if one is there.
        private func verbEnd(before index: Int, me: Bool) -> Int {
            if let softener = softeners.first(where: { match($0, at: index - $0.units.count, in: units) }) {
                return index - softener.units.count
            }
            return me && index > 0 && units[index - 1].text == "me" ? index - 1 : index
        }

        /// Whether the Chinese pointer at `start..<end` starts the request, and a verb that 一下 or 下 at the end made ask is
        /// all that follows it, one helper between or not ("这个总结一下", "这个看下", "上面翻译下", "这个帮我总结下", "这个能翻
        /// 译下吗"; "这个总结" is "this summary", "这个总结了一下" a sentence, "这个我看下" what the speaker will do).
        private func closesSoftened(_ start: Int, _ end: Int) -> Bool {
            guard start == 0, endedSoftened, let verb = verbStart(softenedVerbs, endingAt: units.count) else { return false }
            return verb == end || helpers.contains { match($0, at: end, in: units) && end + $0.units.count == verb }
        }

        /// Where the verb that ends at `end` starts: the longest of `verbs` ("修改", not 改 after 修), or a verb that is one
        /// only first (`firstVerbs`: "回上面") that is all before `end`; nil, none. Before the pointer and after it alike
        /// (`endsAsRequest`, `closesSoftened`): a verb that asks one way asks the other ("修改下这个", "这个修改下").
        private func verbStart(_ verbs: [Phrase], endingAt end: Int) -> Int? {
            if let verb = verbs.first(where: { match($0, at: end - $0.units.count, in: units) }) { return end - verb.units.count }
            return firstVerbs.contains { end == $0.units.count && match($0, at: 0, in: units) } ? 0 : nil
        }

        /// Whether the verb at `index` says what the speaker, or someone else, will do (the review of the bare 下): a subject
        /// right before it, adverbs or helpers between or not ("我看下这个", "我来改下这个", "让他看下这个", "让我看下这个",
        /// "我能看下这个吗", "我帮你看下这个"). That is the user's own chat text, not a request; the 我 of 帮我 or 给我 is
        /// whom it is for ("你帮我看下这个" asks the AI).
        private func saysWhoDoesIt(before index: Int) -> Bool {
            var end = index
            while end > 0 {
                if let subject = subjects.first(where: { match($0, at: end - $0.units.count, in: units) }) {
                    let before = end - subject.units.count
                    if before == 0 || !forWhom.contains(units[before - 1].text) { return true }
                }
                guard let between = beforeTheVerb.first(where: { match($0, at: end - $0.units.count, in: units) }) else { return false }
                end -= between.units.count
            }
            return false
        }

        /// Japanese: a request verb with its ending, then a comma or none, right before `start` ("翻訳して、これ").
        private func japaneseVerb(before start: Int) -> Bool {
            var before = units[..<start].map(\.text).joined()
            if let last = before.last, "、,，".contains(last) { before.removeLast() }
            return japaneseVerbs.contains { verb in japaneseEndings.contains { before.hasSuffix(verb + $0) } }
        }

        private func free(_ start: Int, _ phrase: Phrase) -> Bool {
            !(start..<start + phrase.units.count).contains { blocked.contains($0) }
        }

        /// Whether the demonstrative at `start..<end` stands in a closed frame of its language: asked about ("what does this
        /// mean", "这个怎么回", "これは何", "이게 뭐야", "ça veut dire quoi", "qué significa eso") or worked on ("把这个…",
        /// "这个总结一下", "fasse das zusammen"); a Korean one, 좀 ("a bit") between or not ("이거 좀 요약해줘":
        /// `koreanRequest`).
        private func inFrame(_ word: Demonstrative, _ start: Int, _ end: Int) -> Bool {
            let meaning = meaningAsked.contains { match($0, at: start - $0.units.count, in: units) }
            switch word.tongue {
            case .english:
                return englishFrame(start, end)
            case .french:
                return meaning || match(FrontPointer.veutDire, at: end, in: units)
            case .chinese:
                if start > 0 && chineseObjectMarks.contains(units[start - 1].text) || closesSoftened(start, end) { return true }
                let next = end < units.count && units[end].text == "是" ? end + 1 : end
                return chineseFrames.contains { match($0, at: next, in: units) }
            case .japanese:
                return japaneseRequest(after: end)
            case .korean:
                return koreanRequest(after: end)
            case .german:
                return meaning || closedBySeparable && end == units.count
            case .spanish, .portuguese:
                return meaning
            }
        }

        /// "what does this mean", "what does that say"; at the end, "what is this", "what's this", "what are these"
        /// (revision 6).
        private func englishFrame(_ start: Int, _ end: Int) -> Bool {
            let before = { (offset: Int) in start >= offset ? self.units[start - offset].text : "" }
            if before(2) == "what", ["does", "do"].contains(before(1)) {
                return end < units.count && !units[end].open && ["mean", "say"].contains(units[end].text)
            }
            return end == units.count && (before(2) == "what" && ["is", "are"].contains(before(1)) || before(1) == "what's")
        }

        /// After a Korean pronoun: 좀 ("a bit") or none, a request verb, and only what asks after it, in its word or as the
        /// words after it ("이거 요약해줘", "이거 좀 설명해 주세요", "이거 요약 좀 해줘"); with no 좀, a question ("이게 뭐야").
        /// "이거 좀 설명하기 어렵네" ("it's a bit hard to explain"), "이거 좀 뭐랄까" are sentences.
        private func koreanRequest(after end: Int) -> Bool {
            let bit = end < units.count && units[end].text == "좀"
            let next = bit ? end + 1 : end
            guard next < units.count, units[next].kind == .word else { return false }
            let word = units[next].text
            if !bit, koreanQuestions.contains(where: { word.hasPrefix($0) }) { return true }
            guard let verb = koreanVerbs.first(where: { word.hasPrefix($0) }) else { return false }
            let ending = String(word.dropFirst(verb.count))
            return (ending.isEmpty || koreanAsks.contains(ending))
                && units[(next + 1)...].allSatisfy { $0.kind == .word && koreanAsks.contains($0.text) }
        }

        /// After これ or それ: a particle or none, ちょっと ("a bit") or none, then only a request ("を要約して", "は何", "にどう返信
        /// する", "を英語に翻訳して", "をちょっと要約して").
        private func japaneseRequest(after end: Int) -> Bool {
            var rest = units[end...].map(\.text).joined()
            if let particle = japaneseParticles.first(where: { rest.hasPrefix($0) }) { rest.removeFirst(particle.count) }
            if rest.hasPrefix("ちょっと") { rest.removeFirst("ちょっと".count) }
            if let language = japaneseLanguages.first(where: { rest.hasPrefix($0 + "に") }) { rest.removeFirst(language.count + 1) }
            if japaneseEndings.contains(rest) { return true }
            if rest.hasPrefix("どう") { rest.removeFirst(2) }
            if let verb = japaneseVerbs.first(where: { rest.hasPrefix($0) }) { rest.removeFirst(verb.count) }
            return japaneseEndings.contains(rest)
        }

        /// "into <language>" (翻成 <language>, "ins Englische", 英語に翻訳して, 영어로…: `intoForms`) and nothing after it.
        private func goesInto(at index: Int) -> Bool {
            let named = intoForms.contains { form in
                form.into.contains { verb in
                    let next = index + verb.units.count
                    return match(verb, at: index, in: units)
                        && form.languages.contains { match($0, at: next, in: units) && next + $0.units.count == units.count }
                }
            }
            return named || japaneseInto(at: index) || koreanInto(at: index)
        }

        /// Japanese, from `index` to the end: a language, に, 翻訳 or 訳 or none, then an ending or none ("英語に翻訳して",
        /// "英語にして"); or 英訳 and its like, an ending or none.
        private func japaneseInto(at index: Int) -> Bool {
            let rest = units[index...].map(\.text).joined()
            let starts = japaneseLanguageVerbs + japaneseLanguages.flatMap { language in japaneseIntoVerbs.map { language + "に" + $0 } }
            return starts.contains { start in
                rest.hasPrefix(start) && (rest.count == start.count || japaneseEndings.contains(String(rest.dropFirst(start.count))))
            }
        }

        /// Korean, from `index` to the end: a language with 로 or 으로 ("영어로"), then 번역… or a polite ending, or nothing.
        private func koreanInto(at index: Int) -> Bool {
            guard index < units.count, units[index].kind == .word, !units[index].open else { return false }
            let word = units[index].text
            guard koreanLanguages.contains(where: { word == $0 + "로" || word == $0 + "으로" }) else { return false }
            return units[(index + 1)...].allSatisfy {
                $0.kind == .word && !$0.open && ($0.text.hasPrefix("번역") || koreanIntoEndings.contains($0.text))
            }
        }

        /// What follows the separator after the pointer is an instruction for the window's text (revision 6): it starts
        /// with "into <language>", a language, a request verb, or how it should read (`styleWords`: "正式一点", "more
        /// formal"). Else it is a sentence, the text to work on ("这个，我觉得不行").
        private func instructs(at index: Int) -> Bool {
            guard index < units.count else { return false }
            let into = intoForms.contains { form in
                form.into.contains { verb in
                    match(verb, at: index, in: units) && form.languages.contains { match($0, at: index + verb.units.count, in: units) }
                }
            }
            return into || (allLanguages + requestVerbs + workVerbs + styleWords).contains { match($0, at: index, in: units) }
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
    /// Korean phrase's last word only its start (a particle may follow; after one syllable, only a particle: 글을, not
    /// 글로벌), being typed too where `open` allows it.
    static func match(_ phrase: Phrase, at start: Int, in units: [Unit], open: Bool = false) -> Bool {
        guard start >= 0, start + phrase.units.count <= units.count else { return false }
        for (offset, text) in phrase.units.enumerated() {
            let unit = units[start + offset]
            if phrase.ending != .exact, offset == phrase.units.count - 1 {
                guard unit.kind == .word, unit.text.hasPrefix(text), !unit.open || open else { return false }
                let after = String(unit.text.dropFirst(text.count))
                guard phrase.ending == .prefix || after.isEmpty || koreanParticles.contains(after) else { return false }
            } else {
                guard unit.text == text, !unit.open else { return false }
            }
        }
        return true
    }
}
