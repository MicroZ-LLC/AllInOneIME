import Foundation

extension EnglishWordsEngine {
    /// The words offered, with what finding them takes: their index by their letters, and the letters themselves. Made
    /// where they are given (`words`), or ahead, off the main thread (`ahead`), for what they are made of.
    public struct Words: Sendable {
        public let words: [String]
        let index: [(key: String, word: String)]
        let keys: Set<String>

        public init(_ words: [String]) {
            var seen = Set<String>()
            self.words = words
            index = words.map { (EnglishWords.key($0), $0) }.filter { !$0.0.isEmpty && seen.insert($0.0).inserted }.sorted { $0.key < $1.key }
            keys = Set(index.map(\.key))
        }

        /// The words `EnglishWords.offered` gives for `config` and `jargon`, made now on the caller's thread and kept for
        /// what they are made of (`madeOf`): the first field's session takes them instead of making them (`ahead`). The
        /// shell makes them once librime is ready, off the main thread.
        public static func prepare(_ config: Config, jargon: [JargonEntry]) {
            let words = Words(EnglishWords.offered(config, jargon: jargon))
            prepared.withLock { $0 = (madeOf(config, jargon: jargon), words) }
        }

        /// The words made ahead for what `madeOf` says they are made of (`prepare`); nil: none made for it.
        public static func ahead(for madeOf: [String]) -> Words? {
            prepared.withLock { $0.flatMap { $0.madeOf == madeOf ? $0.words : nil } }
        }

        /// What the words offered are made of: the user's, then the jargon list's terms.
        public static func madeOf(_ config: Config, jargon: [JargonEntry]) -> [String] {
            config.englishWords + ["\u{0}"] + jargon.map(\.term)
        }

        private static let prepared = Locked<(madeOf: [String], words: Words)?>(initialState: nil)
    }
}
