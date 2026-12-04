import Foundation

/// Whether a request typed after @ points at what is in front of the user ("@ 这个怎么回", "@ 总结这个", "@translate this"):
/// then the window the field is in is read (`FrontContext`), and shown before anything is sent. Decided here, on the
/// device, at once, by word lists: every interface language the app ships in (Simplified and Traditional Chinese, Japanese,
/// Korean, German, Spanish, French, Portuguese) and English, all of them always (each list's words are not words of another
/// one's: German has no "dies", Spanish no "esta", which mean else in English and unaccented Spanish). The same on every
/// platform.
///
/// Where a language writes spaces between words the words count only whole: Latin scripts' with neither a letter nor a
/// digit on either side ("this" yes, "thistle" no), Korean's at the start of a word (its particles attach: 이거를). Chinese
/// and Japanese write none: their words count anywhere, once the phrases where they point at nothing are taken out (这个月,
/// この前, それから), as `OneAt.isQuestion` does with its words.
public enum FrontPointer {
    /// Whether `text` (what is typed after the command, or after the magic key) points at what is in front.
    public static func points(at text: String) -> Bool {
        let text = text.lowercased()
        return !matches(in: text).isEmpty
    }

    /// Whether `text` is only the pointer ("这个", "this page", "上面的"): with nothing else, the window's text is the text
    /// worked on rather than context for a request (`Composer`, as a screenshot's: `ScreenText`).
    public static func isOnlyPointer(_ text: String) -> Bool {
        var rest = text.lowercased()
        let found = matches(in: rest)
        guard !found.isEmpty else { return false }
        for range in found.sorted(by: { $0.lowerBound > $1.lowerBound }) { rest.removeSubrange(range) }
        return rest.unicodeScalars.allSatisfy { filler.contains($0) }
    }

    // MARK: The words

    /// Latin-script words and phrases, whole, lowercased: English, German, Spanish, French, Portuguese.
    static let latin: [String] = [
        // English
        "this", "these", "above", "the above", "this page", "this message", "this email", "this thread", "this chat",
        "this conversation", "this text", "this article", "this file", "these files", "what he said", "what she said",
        "what they said", "what he wrote", "what she wrote", "what they wrote",
        // German
        "dieses", "diese", "diesen", "diesem", "dieser", "das hier", "oben", "obige", "obigen", "obiges", "diese seite",
        "diese nachricht",
        // Spanish
        "esto", "eso", "arriba", "lo de arriba", "este mensaje", "esta página", "este correo", "esta conversación",
        // French
        "ceci", "cela", "ça", "cette", "ci-dessus", "au-dessus", "ce message", "ce texte", "cette page",
        // Portuguese
        "isto", "isso", "acima", "esta mensagem", "este e-mail", "esta conversa",
    ]

    /// Latin phrases that hold a pointer word but point at nothing: a time ("this morning"), an idiom ("above all").
    static let latinExceptions: [String] = [
        "this morning", "this afternoon", "this evening", "this week", "this weekend", "this month", "this year",
        "this quarter", "above all", "diese woche", "diesen monat", "dieses jahr", "cette semaine", "cette année",
        "ce soir", "cette nuit",
    ]

    /// Korean words, at the start of a word (a particle may follow: 이거를, 위에서).
    static let korean: [String] = ["이거", "이것", "이건", "이걸", "이게", "그거", "그것", "그건", "위의", "위에", "위 내용",
                                   "이 글", "이 메시지", "이 페이지", "이 내용", "이 대화"]

    /// Chinese (Simplified and Traditional) and Japanese words, anywhere.
    static let unspaced: [String] = [
        // Simplified Chinese
        "这个", "这些", "这条", "这段", "这篇", "这封", "这页", "这张", "这句", "这则", "这是什么", "上面", "上边", "上述",
        "以上", "上文", "他说的", "她说的", "他们说的", "对方", "他发的", "她发的",
        // Traditional Chinese
        "這個", "這些", "這條", "這段", "這篇", "這封", "這頁", "這張", "這句", "這則", "這是什麼", "上邊", "他說的",
        "她說的", "他們說的", "對方", "他發的", "她發的",
        // Japanese
        "これ", "この", "こちら", "それ", "その", "上記", "上の", "彼が言った", "彼女が言った", "相手の",
    ]

    /// Phrases with those words that point at nothing: a time (这个月, この前), a conjunction (それから), an idiom (以上 after
    /// a number: "100以上" is more than 100, taken out by `numberBefore`).
    static let unspacedExceptions: [String] = [
        "这个月", "这个星期", "这个礼拜", "这个周", "这个时候", "这个季度", "这些天", "这些年", "上面试",
        "這個月", "這個星期", "這個禮拜", "這個週", "這個時候", "這個季度", "這些天", "這些年", "上面試",
        "このまま", "この前", "このごろ", "この頃", "この間", "このあいだ", "この後", "このあと", "これから", "これまで",
        "こちらこそ", "それから", "それで", "それでは", "それと", "それに", "それぞれ", "その後", "そのまま", "それとも",
        "それなら", "そのうち",
    ]

    /// What may be left beside the pointer for the request to be only it: spaces, punctuation, and the particles that only
    /// join it to nothing ("上面的", "这个吧").
    static let filler = CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters).union(.symbols)
        .union(CharacterSet(charactersIn: "的吧呢啊呀吗嗎了个個一下"))

    // MARK: Matching

    /// The ranges of the pointer words in `text` (lowercased), none overlapping: the longest first.
    static func matches(in text: String) -> [Range<String.Index>] {
        var taken: [Range<String.Index>] = []
        let blocked = exceptions(in: text)
        func free(_ range: Range<String.Index>) -> Bool {
            !taken.contains { $0.overlaps(range) } && !blocked.contains { $0.overlaps(range) }
        }
        for word in latin.sorted(by: { $0.count > $1.count }) {
            for range in ranges(of: word, in: text) where wholeWord(range, in: text) && free(range) { taken.append(range) }
        }
        for word in korean.sorted(by: { $0.count > $1.count }) {
            for range in ranges(of: word, in: text) where startsWord(range, in: text) && free(range) { taken.append(range) }
        }
        for word in unspaced.sorted(by: { $0.count > $1.count }) {
            for range in ranges(of: word, in: text) where free(range) && !(word == "以上" && numberBefore(range, in: text)) {
                taken.append(range)
            }
        }
        return taken
    }

    /// Where the exceptions are in `text`: the pointer words inside them don't count.
    static func exceptions(in text: String) -> [Range<String.Index>] {
        latinExceptions.flatMap { word in ranges(of: word, in: text).filter { wholeWord($0, in: text) } }
            + unspacedExceptions.flatMap { ranges(of: $0, in: text) }
    }

    static func ranges(of word: String, in text: String) -> [Range<String.Index>] {
        var found: [Range<String.Index>] = []
        var start = text.startIndex
        while start < text.endIndex, let range = text.range(of: word, range: start..<text.endIndex) {
            found.append(range)
            start = range.upperBound
        }
        return found
    }

    /// Neither a letter nor a digit right before `range` or right after it.
    static func wholeWord(_ range: Range<String.Index>, in text: String) -> Bool {
        startsWord(range, in: text) && (range.upperBound == text.endIndex || !isWordCharacter(text[range.upperBound]))
    }

    static func startsWord(_ range: Range<String.Index>, in text: String) -> Bool {
        range.lowerBound == text.startIndex || !isWordCharacter(text[text.index(before: range.lowerBound)])
    }

    static func isWordCharacter(_ character: Character) -> Bool { character.isLetter || character.isNumber }

    static func numberBefore(_ range: Range<String.Index>, in text: String) -> Bool {
        var index = range.lowerBound
        while index > text.startIndex {
            index = text.index(before: index)
            if text[index] == " " { continue }
            return text[index].isNumber
        }
        return false
    }
}
