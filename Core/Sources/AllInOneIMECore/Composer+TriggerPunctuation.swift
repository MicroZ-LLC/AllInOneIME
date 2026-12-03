import Foundation

/// A magic key pinyin types as Chinese punctuation (`Config.punctuationTriggers`: ! ！, $ ¥, ^ ……), typed right after
/// Chinese text, is that punctuation, not the command list (owner, 2026-12-02): "你好！". At a sentence's start, after a
/// space or a line break, and where the character before the caret isn't known, it opens the list as before; right after
/// a word it is text, as any magic key is (`continuesWord`). Every other magic key works as before: the default @ after
/// Chinese is a mention ("谢谢@张三").
extension Composer {
    /// Whether `trigger`, the magic key, may be Chinese punctuation where it is typed: one pinyin types as Chinese
    /// punctuation, in Chinese input (not English, not the engine's Latin mode). The character before the caret then
    /// decides (`triggerIsChinesePunctuation`); the session reads it from the field for such a key only.
    public func triggerMayBePunctuation(_ trigger: String) -> Bool {
        guard trigger.count == 1, let symbol = trigger.first else { return false }
        return Config.punctuationTriggers.contains(symbol) && input == .language(.chinese)
    }

    /// Whether the magic key typed now goes to the engine as its Chinese punctuation: it may be (`triggerMayBePunctuation`)
    /// and the character before the caret ends Chinese text (`endsChinese`).
    func triggerIsChinesePunctuation() -> Bool {
        guard triggerMayBePunctuation(commandTrigger), let before = characterBeforeCaret() else { return false }
        return Self.endsChinese(before)
    }

    /// Whether the magic key `trigger` typed right after `before` opens no command list: after a word it is text
    /// (`continuesWord`), after Chinese the punctuation where it may be (`triggerMayBePunctuation`). The session reads no
    /// selection for it then.
    public func triggerOpensNoList(after before: Character, trigger: String) -> Bool {
        Self.continuesWord(before) || triggerMayBePunctuation(trigger) && Self.endsChinese(before)
    }

    /// Whether `c` ends Chinese text: a CJK character, kana, CJK or full-width punctuation (`joinsLines`), or the Chinese
    /// punctuation pinyin types outside those blocks (“ ” ‘ ’ … — · ¥). Never a space, the ideographic one (U+3000, in the
    /// CJK block) included: after it the magic key opens the list, as after any space.
    static func endsChinese(_ c: Character) -> Bool {
        !c.isWhitespace && (joinsLines(c) || chinesePunctuationElsewhere.contains(c))
    }

    /// Chinese punctuation outside the CJK and full-width blocks: rime-ice's quotes, ellipsis, dash, middle dot and yen.
    private static let chinesePunctuationElsewhere: Set<Character> = ["“", "”", "‘", "’", "…", "—", "·", "¥"]
}
