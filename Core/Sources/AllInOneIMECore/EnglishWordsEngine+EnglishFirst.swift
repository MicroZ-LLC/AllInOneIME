import Foundation

/// English words typed in the Chinese input without switching (the owner's trial, 0.7.6): letters that are no pinyin and
/// an English word ("hello", "github", "kubectl") have the word first, so Space puts it in; letters that are pinyin too
/// ("can", "he", "long") stay Chinese first, unless the text before the caret ends in an English word and a space
/// (`englishBefore`). A word picked right after a Latin letter or a digit goes in after a space (`spaceBefore`). Full
/// pinyin only: a Shuangpin scheme's keys read nearly every pair of letters as pinyin, and Zhuyin and Wubi have no words.
extension EnglishWordsEngine {
    /// `entries` (librime's page with the words put in) with the English word the letters typed are (`raw`) first, where
    /// it should be (above) and isn't: librime's own candidate for it, or the word offered, moved there; else, after
    /// English (`englishBefore`), for a word rime-ice's English dictionary or the words offered have that the page doesn't
    /// show, that word (the letters as typed for rime-ice's). A word removed (`removedKeys`) never.
    func englishFirst(_ entries: [Entry], _ snap: EngineSnapshot, raw: String) -> [Entry] {
        // With the caret inside them the page is for the letters before it: no word for all of them goes first.
        guard scheme == .full, snap.isComposing, !snap.isAsciiMode, snap.pageNumber == 0, !raw.isEmpty,
              raw.allSatisfy({ $0.isASCII && $0.isLetter }), nothingPicked(snap, raw: raw), !snap.caretInside else { return entries }
        let typed = raw.lowercased()
        guard !removedKeys.contains(typed), englishBefore || !Pinyin.isPinyin(typed, fuzzy: fuzzyPinyin, scheme: scheme) else {
            return entries
        }
        func isTyped(_ entry: Entry) -> Bool {
            let text = Self.text(of: entry, in: snap)
            return text.allSatisfy(\.isASCII) && EnglishWords.key(text) == typed
        }
        guard let first = entries.first, !isTyped(first) else { return entries }
        if let at = entries.firstIndex(where: isTyped) {
            var rest = entries
            let word = Self.text(of: rest.remove(at: at), in: snap)
            return [.word(word)] + rest
        }
        // Not on the page: librime offers rime-ice's words itself where they are no pinyin; after English, pinyin's page
        // has no room for them ("can": 参 残 惨 …), so the word goes first.
        guard englishBefore, entries.count < 10, made.keys.contains(typed) || dictionary.contains(typed) else { return entries }
        let offered = index.first { $0.key == typed }?.word
        return [.word(offered ?? raw)] + entries
    }

    /// `committed` as it goes in: an English word picked from what is shown (`picksShown`) right after a Latin letter or
    /// a digit (`spaceBefore`) after a space; anything else (Chinese, the letters put in as typed with ⏎) as it is.
    func spaced(_ committed: String) -> String {
        defer { picksShown = false }
        guard picksShown, spaceBefore, scheme == .full, let first = committed.first, first.isASCII, first.isLetter,
              committed.allSatisfy(\.isASCII) else { return committed }
        return " " + committed
    }

    /// Whether `keycode` (with `mask`) picks what is shown: Space, a digit, a punctuation mark, "[" or "]" (a word or
    /// librime's English one goes in whole before them: `putsInWhole`).
    static func picksShown(_ keycode: Int32, mask: Int32) -> Bool {
        guard mask & ~RimeKey.shiftMask == 0 else { return false }
        return keycode == RimeKey.space || (0x30...0x39).contains(keycode) || isPunctuation(keycode)
            || mask == 0 && isBracket(keycode)
    }
}
