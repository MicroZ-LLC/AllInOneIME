import Foundation

/// The marks that put the candidate highlighted in before them (`EnglishWordsEngine`, `TextReplacementsEngine`), and
/// "[" and "]", which in full pinyin and Shuangpin put in a Chinese candidate's first or last character alone (rime-ice's
/// `select_first_character`, `select_last_character`) and any other candidate whole, then the bracket (0.7.7).
extension EnglishWordsEngine {
    /// Marks that go in after the word highlighted: not those librime uses while composing (' between syllables, - =
    /// turning the page, "`" before a shape code or rime-ice's own filter: `ShapeCode.trigger`, which a tap of the right
    /// Option types too).
    static func isPunctuation(_ keycode: Int32) -> Bool {
        guard (0x21...0x7E).contains(keycode), let scalar = Unicode.Scalar(UInt32(keycode)) else { return false }
        let character = Character(scalar)
        return !character.isLetter && !character.isNumber && !"'-=[]`".contains(character)
    }

    /// [ or ]: rime-ice's keys for its candidate's first or last character (`select_first_character`,
    /// `select_last_character`); a word, which has none to pick, goes in before the mark.
    static func isBracket(_ keycode: Int32) -> Bool { keycode == 0x5B || keycode == 0x5D }

    /// Whether "[" or "]" (`keycode`, with `mask`) puts librime's candidate `text` in whole before the bracket, as a word
    /// highlighted: one that isn't Chinese (no Han: rime-ice's English words), in full pinyin and Shuangpin. A Chinese
    /// one is rime-ice's to cut to its first or last character; Wubi, Quick and Zhuyin keep their schemas' keys.
    static func putsInWhole(_ text: String, before keycode: Int32, mask: Int32, scheme: PinyinScheme) -> Bool {
        mask == 0 && isBracket(keycode) && scheme.isPinyin && !text.containsHan
    }
}
