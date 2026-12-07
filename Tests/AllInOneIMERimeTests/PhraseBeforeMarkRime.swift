import Foundation
@testable import AllInOneIMECore
@testable import AllInOneIMERime

/// 0.7.7: with the highlight moved onto a Text Replacement's phrase (made up), a punctuation key puts the phrase in, then
/// the mark librime puts in with nothing composed, as librime puts in its own candidate highlighted before the mark
/// (HighlightedCandidateKeysAcceptanceTests has it with a stand-in, HighlightedCandidateRimeAcceptanceTests in full
/// pinyin). The scenarios of the other ways of typing Chinese (Shuangpin, Zhuyin, Wubi) call it on their session, as the
/// app sets it up.
enum PhraseBeforeMark {
    static let phrase = "Example phrase"

    struct Typed: CustomStringConvertible {
        /// The rows shown for the keys, and the row highlighted after ↓.
        var rows: [String]
        var highlighted: Int
        /// What went in after the key, and whether something is still composed.
        var committed: String?
        var composing: Bool
        var description: String { "\(rows.prefix(4)), ↓ on \(highlighted): \(committed ?? "nothing") in, composing \(composing)" }
    }

    /// `keys` typed on `session` (in `schema`) with the phrase for them, ↓, then `key` (with `mask`).
    static func type(_ keys: String, on session: PinyinEngine, schema: String, then key: Int32, mask: Int32 = 0) -> Typed {
        let engine = TextReplacementsEngine(base: EnglishWordsEngine(base: session, dictionary: EnglishDictionary([]))) {
            [keys: phrase]
        }
        _ = engine.selectSchema(schema)
        engine.clearComposition()
        for byte in keys.utf8 { _ = engine.processKey(Int32(byte), mask: 0) }
        let rows = engine.snapshot().candidates.map(\.text)
        _ = engine.processKey(RimeKey.down, mask: 0)
        let highlighted = engine.snapshot().highlighted
        _ = engine.processKey(key, mask: mask)
        let typed = Typed(rows: rows, highlighted: highlighted, committed: engine.takeCommit(),
                          composing: engine.snapshot().isComposing)
        engine.clearComposition()
        return typed
    }
}
