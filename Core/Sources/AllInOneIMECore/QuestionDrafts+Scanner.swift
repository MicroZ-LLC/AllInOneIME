import Foundation

extension QuestionChat.Drafts {
    /// A fence line (`fence(_:)`): its backticks, and the info string after them (trimmed, lowercased; "" for a bare one).
    struct Fence: Equatable {
        var length: Int
        var info: String
    }

    /// `line` read as a fence: 3 or more backticks first (spaces around it aside), then its info string; nil for any other
    /// line.
    static func fence(_ line: String) -> Fence? {
        let line = line.trimmingCharacters(in: .whitespacesAndNewlines)
        let length = line.prefix { $0 == "`" }.count
        guard length >= 3 else { return nil }
        return Fence(length: length, info: line.dropFirst(length).trimmingCharacters(in: .whitespaces).lowercased())
    }

    /// The length of a fence that no line of `lines` closes: one longer than the longest fence among them, at least 3.
    static func fenceLength(around lines: [String]) -> Int {
        max(3, (lines.compactMap { fence($0)?.length }.max() ?? 0) + 1)
    }

    /// An answer's lines read one at a time, the one reading every caller has (the provider's answer and the CLI session's,
    /// streaming and all in, `@question`'s and an AI command's, a saved conversation's), by where it is:
    ///
    /// 1. A fence is a line of 3 or more backticks, then its info string (a bare one has none).
    /// 2. In the answer, a fence whose info string is `drafts` (any case) opens the block of versions; any other opens a
    ///    code block of the answer, which only a bare fence at least as long closes ("```drafts" in it is its code).
    /// 3. In the block, a bare fence at least as long as its own closes it (so in a "```drafts" block a bare "```" does,
    ///    as Markdown reads it; in a "````drafts" one it opens code). Any other fence opens a code block in a version,
    ///    which only a bare fence at least as long as its own closes. A code block's fences aren't part of the version;
    ///    every line between them is, whatever it says.
    /// 4. A line "---" in the block, outside its code blocks, is the line between two versions; anywhere else it is text.
    /// 5. Text before the block, and after it, is the answer's, never a version.
    /// 6. An answer that ends in the block: `@question`'s all in has no block (shown whole, as its spec has it); an AI
    ///    command's is closed there (`AICommand.round`, `AICommand.whole`), and cut off at the token limit its last
    ///    version is the one cut off, which goes where a finished one comes before it (#38). A block closed stays as it
    ///    is, whatever is cut off after it.
    /// 7. While the answer comes in, its last line, not ended yet, waits where it may still turn into a line of another
    ///    kind (`mayChange`): backticks alone (the block's end may yet be a version's "```swift"), "```dr" to "```drafts"
    ///    in the answer (it may yet be "```drafts.txt"), "-" to "---" in the block, and in an AI command's answer with no
    ///    block, read as versions with no fence around them (`unfenced`, `lastMayChange`). Read all in, or once it has
    ///    ended, it is what it is.
    ///
    /// Written back (`text`), a version with a line that reads otherwise in the block goes in a code block whose fence is
    /// longer than any in it, so that reading it again gives the same versions.
    struct Scanner {
        /// Where a line is read.
        enum Place: Equatable {
            /// The answer, outside its code blocks.
            case answer
            /// A code block of the answer, its fence this long.
            case code(Int)
            /// The block of versions, its fence this long.
            case block(Int)
            /// A code block in a version: the block's fence, the code's.
            case nested(block: Int, code: Int)
        }

        /// What a line is.
        enum Kind: Equatable {
            /// The answer's: its text, its code, its code's fences.
            case answer
            /// The block's opening fence; its closing one.
            case opening, closing
            /// A line of a version, its code's too; a fence of a code block in a version; the line between two versions.
            case version, codeFence, separator
        }

        private(set) var place = Place.answer

        /// The scanner once it has read `lines` from the answer's start.
        static func reading(_ lines: some Sequence<String>) -> Scanner {
            var scanner = Scanner()
            for line in lines { _ = scanner.read(line) }
            return scanner
        }

        /// Reads `line` (the rules above): what it is, and `place` after it.
        mutating func read(_ line: String) -> Kind {
            let fence = QuestionChat.Drafts.fence(line), bare = fence?.info.isEmpty == true
            switch place {
            case .answer:
                guard let fence else { return .answer }
                let opens = fence.info == QuestionChat.Drafts.tag
                place = opens ? .block(fence.length) : .code(fence.length)
                return opens ? .opening : .answer
            case let .code(length):
                if let fence, bare, fence.length >= length { place = .answer }
                return .answer
            case let .block(length):
                guard let fence else {
                    let separates = line.trimmingCharacters(in: .whitespacesAndNewlines) == QuestionChat.Drafts.separator
                    return separates ? .separator : .version
                }
                if bare, fence.length >= length {
                    place = .answer
                    return .closing
                }
                place = .nested(block: length, code: fence.length)
                return .codeFence
            case let .nested(block, code):
                guard let fence, bare, fence.length >= code else { return .version }
                place = .block(block)
                return .codeFence
            }
        }

        /// Whether `line`, the last of an answer still coming in, waits until the rest of it is in (rule 7): backticks
        /// alone (a fence's start, its end, or neither: "```" may yet be "```swift"); the block's opening fence so far
        /// ("```dr") in the answer, and the whole of it, which may yet be a code block's ("```drafts.txt": second review
        /// of #308, the versions went and came back), its tag read as `fence` reads it, spaces before it aside ("````
        /// drafts.txt": third review); the separator so far ("-", "---": "----" is a version's text) in the block.
        func mayChange(_ line: String) -> Bool {
            let line = line.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let ticks = line.prefix { $0 == "`" }.count, rest = line.dropFirst(ticks)
            guard !line.isEmpty, !rest.isEmpty else { return !line.isEmpty }
            switch place {
            case .answer: return ticks >= 3 && QuestionChat.Drafts.tag.hasPrefix(rest.trimmingCharacters(in: .whitespaces))
            case .block: return QuestionChat.Drafts.separator.hasPrefix(line)
            case .code, .nested: return false
            }
        }

        /// The fences that close what is open at `place`: a version's code block, then the block; none in the answer.
        var closingFences: [String] {
            switch place {
            case .answer, .code: return []
            case let .block(length): return [String(repeating: "`", count: length)]
            case let .nested(block, code): return [String(repeating: "`", count: code), String(repeating: "`", count: block)]
            }
        }
    }

    /// A block of `lines` (`scan`): its opening fence's line, its closing one's (nil: the answer ends in it), its versions
    /// (at most `limit`), its last line between two versions (nil: none) and how many versions come before that.
    struct Block {
        var start: Int
        var end: Int?
        var versions: [String] = []
        var lastSeparator: Int?
        var finished = 0
    }

    /// The blocks in `lines`, in order (`Scanner`): each split into its versions at its separators, each trimmed, the
    /// empty ones left out, at most `limit` (an AI command's: `AICommand.limit`); and where reading them ends.
    static func scan(_ lines: [String], limit: Int = limit) -> (blocks: [Block], end: Scanner.Place) {
        var scanner = Scanner(), blocks: [Block] = [], block: Block?, current: [String] = []
        func endVersion() {
            let version = trimmed(current[...])
            if !version.isEmpty { block?.versions.append(version) }
            current = []
        }
        for (index, line) in lines.enumerated() {
            switch scanner.read(line) {
            case .answer, .codeFence:
                continue
            case .opening:
                block = Block(start: index)
            case .version:
                current.append(line)
            case .separator:
                endVersion()
                let finished = block?.versions.count ?? 0
                block?.lastSeparator = index
                block?.finished = finished
            case .closing:
                endVersion()
                block?.end = index
                if let block { blocks.append(block) }
                block = nil
            }
        }
        endVersion()
        if let block { blocks.append(block) }
        for index in blocks.indices { blocks[index].versions = Array(blocks[index].versions.prefix(limit)) }
        return (blocks, scanner.place)
    }

    /// `lines` (an answer with no block) read as versions with no fence around them (an AI command's, `AICommand.round`):
    /// as in a block whose fence none of them closes (`opening`), every fence in them a code block's. Its lines' places
    /// are one on.
    static func unfenced(_ lines: [String], limit: Int = limit) -> Block {
        scan([opening(around: lines)] + lines, limit: limit).blocks.first ?? Block(start: 0)
    }

    /// The opening fence of a block around `lines` that none of them closes: longer than any fence in them.
    static func opening(around lines: [String]) -> String {
        String(repeating: "`", count: fenceLength(around: lines)) + tag
    }

    /// Whether the last of `lines`, an answer still coming in, waits (rule 7): read where the lines before it leave it,
    /// and, `unfenced` (an AI command's answer, `AICommand.round`) with no block before it, as a line of versions with
    /// no fence around them too (`unfenced`: a "-" there may be the start of the line between two; review of #308).
    static func lastMayChange(_ lines: [String], unfenced: Bool) -> Bool {
        guard let last = lines.last else { return false }
        let before = Array(lines.dropLast())
        if Scanner.reading(before).mayChange(last) { return true }
        guard unfenced, scan(before).blocks.isEmpty else { return false }
        return Scanner.reading([opening(around: lines)] + before).mayChange(last)
    }

    /// `lines` as far as they can be read: all of them once the answer is all in (`complete`); while it comes in, without
    /// a last line that may yet read otherwise (`lastMayChange`, `unfenced` as it has it), nor the blank lines before it.
    static func settled(_ lines: [String], complete: Bool, unfenced: Bool = false) -> [String] {
        guard !complete, lastMayChange(lines, unfenced: unfenced) else { return lines }
        var settled = Array(lines.dropLast())
        while settled.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { settled.removeLast() }
        return settled
    }

    /// The places in `lines` of the blocks read out of them, fences and all (`Converter.lines` keeps those fences): each
    /// block closed, and, still coming in (not `complete`), the last one so far. `unfenced` (an AI command's answer) with
    /// no block: every line, its versions' code fences too, which reading them as versions with no fence drops (`unfenced`;
    /// review of #308: a "---" in their code split a version).
    static func blockLines(_ lines: [String], complete: Bool, unfenced: Bool = false) -> Set<Int> {
        let blocks = scan(lines).blocks
        if unfenced, blocks.isEmpty { return Set(lines.indices) }
        return blocks.reduce(into: Set<Int>()) { kept, block in
            guard let end = block.end ?? (complete ? nil : lines.count - 1) else { return }
            kept.formUnion(block.start...end)
        }
    }

    /// `version` as the block has it (`text`): as it is, unless a line of it would read otherwise there (a fence, a
    /// separator), then in a code block of its own with a fence longer than any in it, which reading drops again.
    static func written(_ version: String) -> String {
        let lines = Self.lines(version)
        let plain = lines.allSatisfy { fence($0) == nil && $0.trimmingCharacters(in: .whitespacesAndNewlines) != separator }
        guard !plain else { return version }
        let fence = String(repeating: "`", count: fenceLength(around: lines))
        return "\(fence)text\n\(version)\n\(fence)"
    }
}
