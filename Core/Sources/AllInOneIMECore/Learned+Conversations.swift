import Foundation

/// The language each conversation was last typed in (`AutoLanguage`): by a salted hash of its app and window title
/// (`AutoLanguage.conversationKey`; the salt kept elsewhere), never the title; the language and when, nothing typed. The latest
/// `conversationsKept`. Privacy → Learned…'s Forget All forgets them; they have no row of their own (the settings'
/// acceptance tests fix the kinds of rows there).
extension LearnedStore {
    /// How many conversations are remembered: the latest typed in.
    public static let conversationsKept = 500
    /// How long a conversation's entry goes without being touched again while its language stays the same: its time
    /// (what the oldest are dropped by) is moved on at most this often, not with every key.
    static let conversationTouch: TimeInterval = 24 * 60 * 60

    /// The language the conversation `key` was last typed in; nil: none remembered.
    public func conversationLanguage(_ key: String?) -> Language? {
        guard let key else { return nil }
        return contents.withLock { $0.conversations[key]?.language }
    }

    /// The conversation `key` was typed in, in `language` (text put in, or a switch of the input language there): kept
    /// when that is new for it, or its entry is old; the oldest dropped past `conversationsKept`.
    public func conversationTyped(_ key: String, in language: Language, at date: Date = Date()) {
        let changed = contents.withLock { contents -> Bool in
            if let kept = contents.conversations[key], kept.language == language,
               date.timeIntervalSince(kept.last) < Self.conversationTouch { return false }
            contents.conversations[key] = ConversationLanguage(language: language, last: date)
            let over = contents.conversations.count - Self.conversationsKept
            if over > 0 {
                for old in contents.conversations.sorted(by: { $0.value.last < $1.value.last }).prefix(over) {
                    contents.conversations[old.key] = nil
                }
            }
            return true
        }
        if changed { keepSoon() }
    }

    /// A conversation's language, and when it was last kept.
    struct ConversationLanguage: Codable, Equatable {
        var language: Language
        var last: Date
    }
}
