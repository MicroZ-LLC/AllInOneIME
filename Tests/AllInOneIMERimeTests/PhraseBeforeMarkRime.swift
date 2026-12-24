import Foundation
@testable import AllInOneIMECore
@testable import AllInOneIMERime

enum PhraseBeforeMark {
    static let phrase = "Example phrase"

    struct Typed: CustomStringConvertible {
        var rows: [String]
        var highlighted: Int
        var committed: String?
        var composing: Bool
        var description: String { "\(rows.prefix(4)), ↓ on \(highlighted): \(committed ?? "nothing") in, composing \(composing)" }
    }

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
