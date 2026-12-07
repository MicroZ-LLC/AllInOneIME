import Foundation

/// Whether a request typed after @ points at what is in front of the user ("@ 这个怎么回", "@ 总结这个", "@translate this"):
/// then the window the field is in is read (`FrontContext`), and shown before anything is sent. Decided here, on the
/// device, at once, by word lists (FrontPointer+Words.swift): every interface language the app ships in and English, all of
/// them always. The same on every platform.
///
/// Text typed after @ is usually the text to work on ("@please improve this sentence", "@ 这个方案我觉得可以"), so a
/// pointer word alone isn't enough; false wins, in this order:
/// - R1 content: a colon, a line break, a quote mark, a link or an email address: the text is there to be worked on.
/// - R2 length: a text, not a request about one: more than 6 words, or more than 15 Chinese or Japanese characters, where
///   the pointer is a bare demonstrative (the last word, a closed frame); more than 12 words, or 30 characters, where it
///   is a demonstrative before a front noun ("this page", "这封邮件") or a place ("above", "上面").
/// - R3 position: a word that points must stand where it points. A place that names only what is above in a document or a
///   conversation ("the above", "上述", "上記", "ci-dessus", "what she said", "他说的") anywhere; a word that also says
///   where a thing is ("above", "上面", "以上", "上の", "위의", "oben", "arriba", "acima") only where it stands for what is
///   above (`Request.locates`: "上面说的对吗", "总结上面", "the message above", "上の内容"; not "书在桌子上面", "above 30
///   degrees", "三个月以上", "100MB以上", "above 2GB"); a demonstrative ("this", "这个", "これ", "이거", "dies", "esto",
///   "ça", "isto") before a front noun ("this page", "这条消息", "この内容"), in a closed frame ("what does this mean",
///   "what is this", "这个怎么回", "把这个…", "これを要約して", "이거 요약해줘", "ça veut dire", "qué significa eso", "fasse
///   das zusammen"), or as the last word where it is the whole request or a request verb is right before it ("this",
///   "summarize this", "总结一下这个", "总结下这个"; not "I love this", "我很喜欢这个": `Request.endsAsRequest`, revision 6), or
///   first with a verb and 一下 or 下 after it, one helper between or not ("这个总结下", "这个帮我总结下"); never where
///   someone says they will do it ("我看下这个", "让他看下这个", "这个我看下": `Request.saysWhoDoesIt`). "That" and its
///   like ("eso", "isso", "cela", "das", "それ", "그거") only before a front noun or in a closed frame: "I know that" is a
///   sentence. The adjectives ("この", "ce", "este", "이") only before a front noun.
/// - For `@translate` and `@improve`, which work on a text, the request is the text unless it is only the pointer, as
///   `Request.converted` has it (0.7.7, revisions 5 and 6): 把, one pointer, 的, and then nothing, "into <language>" in
///   any interface language ("这个翻成日语", "これを英語に翻訳して", "이거 영어로", "esto al inglés"), or a comma and an
///   instruction ("上面的，翻成日语", "这个，正式一点"; not "这个，我觉得不行"). A frame ("这个怎么卖", "what does this mean")
///   is a sentence to translate there.
///
/// First the text is normalised: lowercased; "please" and its kin dropped; at the end, punctuation, Chinese particles
/// (的, 吧, 一下, 下…; not the 的 of "他说的" or "上面说的") and German separable particles ("fasse das zusammen"). Where a language writes spaces the words count
/// only whole ("this" yes, "thistle" no; a Korean word may carry a particle: 이거를); Chinese and Japanese, which write
/// none, anywhere, once the phrases where they point at nothing are taken out (这个月, この前, それから). While the text is
/// typed (`final` false) a spaced word that ends it is still being written ("esto" on the way to "estoy", "this" to
/// "thistle"): it counts only once something but a letter or a space follows it, typing pauses on it (`pause`), or at the
/// action key.
public enum FrontPointer {
    /// How long typing pauses before a word that ends the request counts (`Composer.frontPaused`): a word typed on within
    /// it is still being written.
    public static let pause: TimeInterval = 0.5

    /// Whether `text` (what is typed after the command, or after the magic key) points at what is in front. `final`: at
    /// the action key (else the last word may still be being typed); `converts`: for `@translate` and `@improve`.
    public static func points(at text: String, final: Bool = true, converts: Bool = false) -> Bool {
        guard let request = Request(text, final: final) else { return false }
        return !request.pointers(converts: converts).isEmpty
    }

    /// Whether `text` is only the pointer ("这个", "this page", "上面的"): with nothing else, the window's text is the text
    /// worked on rather than context for a request (`Composer`, as a screenshot's: `ScreenText`).
    public static func isOnlyPointer(_ text: String) -> Bool {
        guard let request = Request(text, final: true) else { return false }
        let pointers = request.pointers(converts: false)
        guard !pointers.isEmpty else { return false }
        let gone = Set(pointers.flatMap { request.joined($0) })
        return request.units.indices.allSatisfy { gone.contains($0) }
    }

    /// For `@translate` and `@improve`: `text` without what points at the window (`Request.converted`: 把, the pointer,
    /// 的) and the words that ask nicely; what is left is an instruction for the window's text ("上面的，翻成日语" →
    /// "翻成日语", "this page into Japanese" → "into Japanese", "这个" → ""). `text` itself where it doesn't point.
    public static func remainder(_ text: String) -> String {
        guard let request = Request(text, final: true), let converted = request.converted() else { return text }
        let gone = Set(request.dropped + request.units[..<converted.end].flatMap(\.range))
        var kept = ""
        for (index, character) in request.original.enumerated() where !gone.contains(index) {
            if character.isWhitespace, kept.last?.isWhitespace != false { continue }
            kept.append(character.isWhitespace ? " " : character)
        }
        return String(kept.drop { isEdge($0) }.reversed().drop { isEdge($0) }.reversed())
    }

    /// Spaces and punctuation at either end of what is left.
    private static func isEdge(_ character: Character) -> Bool {
        character.isWhitespace || character.isPunctuation || character.isSymbol
    }

    // MARK: Units

    /// A word of a language that writes spaces (Latin, Korean; a hyphen or an apostrophe inside it: "e-mail", "what's"),
    /// one Chinese or Japanese character, or a mark (punctuation, a symbol); spaces are none.
    struct Unit: Equatable, Sendable {
        enum Kind: Sendable { case word, unspaced, mark }
        var text: String
        var kind: Kind
        /// Where it is, in characters of the lowercased text.
        var range: Range<Int>
        /// The word that ends a text still being typed: it may yet become another.
        var open = false
    }

    /// A word list's entry as units: matched unit by unit; a Korean one's last word may go on (a particle: 이거를), but
    /// for the adjective 이, which must stand alone, and a word of one syllable, which only a particle may follow (글을,
    /// not 글로벌 or 글자: `koreanParticles`).
    struct Phrase: Sendable {
        /// How its last unit matches a word: whole, as a word's start, or whole or before a particle.
        enum Ending: Sendable { case exact, prefix, particle }
        let units: [String]
        let ending: Ending

        init(_ text: String) {
            units = FrontPointer.units(Array(text)).map(\.text)
            let korean = text.unicodeScalars.contains { (0xAC00...0xD7A3).contains($0.value) }
            ending = !korean || text == "이" ? .exact : units.last?.count == 1 ? .particle : .prefix
        }
    }

    /// What may follow a Korean word of one syllable that points ("이 글을 요약해줘").
    static let koreanParticles: Set<String> = ["을", "를", "은", "는", "이", "가", "의", "에"]

    static func units(_ characters: [Character]) -> [Unit] {
        var units: [Unit] = [], start: Int?
        func endWord(_ end: Int) {
            guard let begin = start else { return }
            let text = String(characters[begin..<end]).replacingOccurrences(of: "’", with: "'")
            units.append(Unit(text: text, kind: .word, range: begin..<end))
            start = nil
        }
        for (index, character) in characters.enumerated() {
            if character.isWhitespace {
                endWord(index)
            } else if isUnspaced(character) {
                endWord(index)
                units.append(Unit(text: String(character), kind: .unspaced, range: index..<index + 1))
            } else if character.isLetter || character.isNumber {
                if start == nil { start = index }
            } else if start != nil, "-'’".contains(character), index + 1 < characters.count,
                      characters[index + 1].isLetter, !isUnspaced(characters[index + 1]) {
                continue  // inside a word
            } else {
                endWord(index)
                units.append(Unit(text: String(character), kind: .mark, range: index..<index + 1))
            }
        }
        endWord(characters.count)
        return units
    }

    /// A Chinese character or Japanese kana: written without spaces between words.
    static func isUnspaced(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first else { return false }
        switch scalar.value {
        case 0x3040...0x30FF, 0x31F0...0x31FF, 0xFF66...0xFF9F, 0x3005: return true
        default: return scalar.properties.isIdeographic
        }
    }
}
