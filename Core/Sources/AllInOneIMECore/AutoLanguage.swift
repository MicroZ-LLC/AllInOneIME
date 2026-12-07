import Crypto
import Foundation

/// The input language a text field starts in, chosen from what is around it (the owner's trial, 0.7.6): the user
/// shouldn't have to switch. The first of these that gives an answer, among the input languages that can be typed now:
/// the text already in the field before the caret (`language(ofText:)`), the language this conversation was last typed
/// in (`LearnedStore.conversationLanguage`, kept by a salted hash of the app and its window's title, where the title tells
/// the conversation: `ConversationRead.titleIsSpecific`), the language of the
/// conversation's last messages, as the shell could read them. None: as before, the app's starting input.
public enum AutoLanguage {
    /// How much of the text before the caret, or of the messages, is gone by: its last characters.
    public static let scanned = 200
    /// The least of a script that counts: Han characters, Hangul syllables, Devanagari words or Latin words (two letters
    /// or more each).
    static let least = 2

    /// Which of the three told the field's language (`decision`): for the log, never what was read.
    public enum Signal: String, Sendable {
        case before, remembered, messages
    }

    /// The language `before` (the field's text before the caret), `remembered` (the conversation's) and `messages` (the
    /// conversation's last messages) choose, in that order, among `usable`; nil: none of them tells one that can be
    /// typed, and the field starts as it would have.
    public static func decide(before: String?, remembered: Language?, messages: String?, among usable: [Language]) -> Language? {
        decision(before: before, remembered: remembered, messages: messages, among: usable)?.language
    }

    /// `decide`'s answer and the signal that gave it. The messages go by their text without the interface's
    /// (`messageText`: times, dates, names repeated); the text before the caret is the user's own, taken as it is.
    public static func decision(before: String?, remembered: Language?, messages: String?,
                                among usable: [Language]) -> (language: Language, signal: Signal)? {
        let french = usable.contains(.french)
        if let language = before.flatMap({ language(ofText: $0, french: french) }), usable.contains(language) {
            return (language, .before)
        }
        if let remembered, usable.contains(remembered) { return (remembered, .remembered) }
        if let language = messages.flatMap({ language(ofText: messageText($0), french: french) }), usable.contains(language) {
            return (language, .messages)
        }
        return nil
    }

    /// The language `text` is written in, by its script, from its last `scanned` characters: the script there is most of
    /// (`least` at the least: Han characters, Hangul syllables, Devanagari or Latin words); Latin letters are English, or
    /// French where French is typed (`french`) and the words read as French. Nil where there is too little to go by, two
    /// scripts are as much, or it is mostly code, a web address or a path.
    public static func language(ofText text: String, french: Bool = false) -> Language? {
        let tail = String(text.suffix(scanned))
        guard !looksLikeCode(tail) else { return nil }
        let words = tail.split(whereSeparator: \.isWhitespace).filter { !isAddressOrPath($0) }
        var counts: [Language: Int] = [:]
        for word in words {
            var latin = 0, devanagari = 0
            for scalar in word.unicodeScalars {
                if scalar.properties.isIdeographic {
                    counts[.chinese, default: 0] += 1
                } else if (0xAC00...0xD7A3).contains(scalar.value) || (0x3131...0x318E).contains(scalar.value) {
                    counts[.korean, default: 0] += 1
                } else if (0x0900...0x097F).contains(scalar.value) {
                    devanagari += 1
                } else if scalar.isASCII && scalar.properties.isAlphabetic || (0xC0...0x17F).contains(scalar.value) {
                    latin += 1
                }
            }
            if devanagari > 0 { counts[.hindi, default: 0] += 1 }
            if latin >= 2 { counts[.english, default: 0] += 1 }
        }
        // A Han character counts as much as a Latin word, though it says less: Chinese text with English terms in it
        // stays Chinese (a term or two never outvotes the characters around it), and a tie tells nothing. Mixed text
        // leaning Chinese is wanted: the Chinese input types the English words too (`EnglishWordsEngine.englishFirst`).
        guard let top = counts.max(by: { $0.value < $1.value }), top.value >= least,
              counts.filter({ $0.value == top.value }).count == 1 else { return nil }
        guard top.key == .english else { return top.key }
        return french ? Language.of(tail, french: true) : .english
    }

    /// Whether `text` is mostly code: many of its characters are code's marks, or it reads as one statement.
    static func looksLikeCode(_ text: String) -> Bool {
        let marks = text.filter { "{}[]();=<>\\_$#*`|&^~".contains($0) }.count
        let letters = text.filter { !$0.isWhitespace }.count
        return letters > 0 && marks * 8 > letters
    }

    /// Whether `word` is a web address, an e-mail address or a path: none of it counts.
    static func isAddressOrPath(_ word: Substring) -> Bool {
        word.contains("://") || word.hasPrefix("www.") || word.hasPrefix("/") || word.hasPrefix("~/")
            || word.filter({ $0 == "/" || $0 == "\\" }).count >= 2 || word.contains("@") && word.contains(".")
    }

    /// The key a conversation is remembered by (`LearnedStore.conversationLanguage`): a hash of the app and its window's
    /// title (Slack's "channel - workspace", a browser tab's title, a chat's name) without its unread count
    /// (`conversationTitle`), never the title itself, and of the conversation's `name` where the shell found one in the
    /// window (`ConversationRead.name`: where the title is only the app's, as in WhatsApp or Messages). Keyed by `salt`,
    /// this install's (`InputSession.conversationSalt`), so that one who holds learned.json can't check a guess of a
    /// title or a name against it. Nil without an app, a salt, or a title and a name.
    public static func conversationKey(app: String?, title: String?, name: String? = nil, salt: Data?) -> String? {
        let title = title.map(conversationTitle) ?? ""
        let name = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let app, !app.isEmpty, let salt, !salt.isEmpty, !title.isEmpty || !name.isEmpty else { return nil }
        // The unit separator keeps "a" + "bc" apart from "ab" + "c"; no name: the title's alone.
        let conversation = name.isEmpty ? title : title + "\u{1F}" + name
        // "conversation" first: never the same as a hash made with the same salt of something else (the week's apps).
        let text = "conversation\u{0}" + app.lowercased() + "\u{0}" + conversation
        let code = HMAC<SHA256>.authenticationCode(for: Data(text.utf8), using: SymmetricKey(data: salt))
        return code.map { String(format: "%02x", $0) }.joined()
    }

    /// Marks an app puts before its title while something is unread ("• Slack", "* Inbox").
    static let unreadMarks: Set<Character> = ["•", "●", "◦", "*"]

    /// `title` trimmed and without what changes as messages come in and are read: an unread mark first (`unreadMarks`), an
    /// unread count in brackets at its start or end ("(3) WhatsApp", "Inbox (12)", "[2] Chat", "(99+) Gmail"), or in the
    /// middle as a word of its own ("Inbox (3) - someone - Gmail"). The same conversation keeps one key then. A number in
    /// brackets that isn't a count goes too ("Report (2024) final" is "Report final"): that only gives titles that differ
    /// by it alone one key, in the same app, which is less harm than a new key for every message that comes in.
    static func conversationTitle(_ title: String) -> String {
        var title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        while let first = title.first, unreadMarks.contains(first) {
            title = title.dropFirst().trimmingCharacters(in: .whitespaces)
        }
        for (open, close) in [("(", ")"), ("[", "]")] as [(Character, Character)] {
            if title.first == open, let end = title.firstIndex(of: close),
               isCount(title[title.index(after: title.startIndex)..<end]) {
                title = title[title.index(after: end)...].trimmingCharacters(in: .whitespaces)
            }
            if title.last == close, let start = title.lastIndex(of: open),
               isCount(title[title.index(after: start)..<title.index(before: title.endIndex)]) {
                title = title[..<start].trimmingCharacters(in: .whitespaces)
            }
        }
        let words = title.split(separator: " ", omittingEmptySubsequences: false)
        if words.contains(where: isBracketedCount) { title = words.filter { !isBracketedCount($0) }.joined(separator: " ") }
        return title
    }

    /// Whether `word` is a count in brackets: "(3)", "[12]", "(99+)".
    private static func isBracketedCount(_ word: Substring) -> Bool {
        guard word.count > 2, let open = word.first, let close = word.last,
              open == "(" && close == ")" || open == "[" && close == "]" else { return false }
        return isCount(word.dropFirst().dropLast())
    }

    /// Whether `text` is a count: digits, "+" after them at most ("99+").
    private static func isCount(_ text: Substring) -> Bool {
        let digits = text.last == "+" ? text.dropLast() : text
        return !digits.isEmpty && digits.allSatisfy { $0.isASCII && $0.isNumber }
    }

    /// How much of the text before the caret is looked at for Chinese (`endsInEnglishWord`).
    static let englishBeforeScan = 40

    /// Whether the text before the caret ends in an English word and a space ("I ", "thanks, ") with no Chinese in its
    /// last `englishBeforeScan` characters: where letters that are pinyin and an English word ("can", "he") offer the
    /// English word first (`EnglishWordsEngine.englishBefore`). Not in Chinese with an English term in it ("这个 bug "):
    /// "hen", "you", "men" there are pinyin.
    public static func endsInEnglishWord(_ before: String?) -> Bool {
        guard let before, before.last == " ", !String(before.suffix(englishBeforeScan)).containsHan else { return false }
        var word = before.dropLast()
        if word.last == "," { word = word.dropLast() }
        let letters = word.reversed().prefix { $0.isASCII && ($0.isLetter || $0 == "'") }
        return letters.contains(where: \.isLetter) && (letters.count == word.count || !isWordCharacter(word.dropLast(letters.count).last))
    }

    /// Whether an English word put in after `before` (the text before the caret) takes a space before it: right after a
    /// Latin letter or a digit; not after Chinese text, a space or a mark, nor at the start, nor where it isn't known.
    public static func spaceBefore(after before: String?) -> Bool {
        guard let last = before?.last else { return false }
        return last.isASCII && (last.isLetter || last.isNumber)
    }

    private static func isWordCharacter(_ character: Character?) -> Bool {
        guard let character else { return false }
        return character.isLetter || character.isNumber
    }
}

/// What the shell read of the conversation a field is in (`SessionOutput.readConversation`, `SessionEvent.conversation`),
/// off the session's thread: its window's title, the conversation's name in the window, the field's text before the caret,
/// its last messages, and what tells whether it is a conversation and which (`titleIsSpecific`, `inToolbar`). Nil: not
/// read. Nothing of it is kept or logged: the title and the name only as their hash (`AutoLanguage.conversationKey`).
public struct ConversationRead: Equatable, Sendable {
    public struct Parts: OptionSet, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        /// The focused window's title, and the conversation's name where the window shows one apart from it.
        public static let title = Parts(rawValue: 1 << 0)
        /// The field's text before the caret (`AutoLanguage.scanned` characters at most).
        public static let text = Parts(rawValue: 1 << 1)
        /// The last messages near the field, where the shell can read them cheaply (best effort) and they are a
        /// conversation's (`ConversationShape`).
        public static let messages = Parts(rawValue: 1 << 2)
    }

    public var title: String?
    /// The conversation's name, where the window shows it apart from its title (WhatsApp's, Messages' chat).
    public var name: String?
    public var before: String?
    public var messages: String?
    /// Whether the title tells this conversation from the app's others, as far as the shell can tell: a web page's
    /// (a browser tab's, an Electron app's page), or one with the chat's name found (`name`). False: a native app's
    /// window title, which may be the same for all its chats; no language is remembered by it (`InputSession`).
    public var titleIsSpecific: Bool
    /// The field is no conversation's: in a toolbar (a browser's address bar), a search field, an item edited in a list,
    /// or no field text is typed in (`ConversationShape.fieldRefusal`). Only its own text and the app's starting input
    /// tell its language; nothing is remembered for it.
    public var inToolbar: Bool

    public init(title: String? = nil, name: String? = nil, before: String? = nil, messages: String? = nil,
                titleIsSpecific: Bool = false, inToolbar: Bool = false) {
        self.title = title
        self.name = name
        self.before = before
        self.messages = messages
        self.titleIsSpecific = titleIsSpecific
        self.inToolbar = inToolbar
    }

    /// Whether a name was found (`name`, not blank).
    var named: Bool { !(name?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) }
}
