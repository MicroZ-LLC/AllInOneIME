import Foundation

extension QuestionChat {
    /// The finished versions an @question answer offers when the user is writing something for the field (an email, a
    /// reply, a post: `Prompt`'s @question instructions), to insert as they are, as a coding agent offers options to pick
    /// from (owner, 0.7.8). The model ends its answer with one fenced block tagged `drafts`, the versions split by a line
    /// of `---`:
    ///
    ///     ```drafts
    ///     First version
    ///     ---
    ///     Second version
    ///     ```
    ///
    /// The block is taken out of the answer shown, its versions become the rows to pick. An answer without one (a
    /// question answered, a model that ignored the format) is shown as it always was. Read as it streams in: a block not
    /// yet closed gives no versions and is hidden from the answer shown, as is a last line that may be starting its fence.
    public enum Drafts {
        /// The tag on the block's opening fence.
        public static let tag = "drafts"
        /// The line between two versions.
        public static let separator = "---"
        /// The most versions taken from a block.
        public static let limit = 5

        /// `text` (an answer all in) as the answer to show and the versions it offers (none: no valid block, and then
        /// the answer is `text`). Every block is taken out of the answer; the versions are the last one's that has any.
        public static func parse(_ text: String) -> (answer: String, versions: [String]) {
            parse(text, complete: true)
        }

        /// `parse`, `complete`: the answer is all in; else it is still coming in, and a block not yet closed is hidden
        /// and gives none. All in, a block never closed (the model forgot the fence, or ran out) gives no versions, and
        /// the answer is shown whole, as any other: no half block stays hidden for good. A block closed with no version in
        /// it is no block: its fence lines go, as the converter drops every other code fence (`Converter.lines`), and the
        /// answer reads as before 0.7.8. A model that wrote two blocks (review of 0.7.8) has neither shown raw: both go,
        /// the last one's versions offered.
        public static func parse(_ text: String, complete: Bool, limit: Int = limit) -> (answer: String, versions: [String]) {
            var lines = Self.lines(text)
            if !complete, let last = lines.last, mayOpen(last, after: lines.dropLast()) {
                lines.removeLast()
                while lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeLast() }
            }
            let blocks = scan(lines, limit: limit, complete: complete)
            guard !blocks.isEmpty else { return (lines.joined(separator: "\n"), []) }
            // The answer around the blocks: a block of versions splits it (each part trimmed, an empty line between
            // them), an empty one's fences go; one not closed (the last) is hidden while it comes in, else kept whole.
            var parts: [[String]] = [[]], next = 0
            for block in blocks {
                parts[parts.count - 1] += lines[next..<block.start]
                guard let end = block.end else {
                    if complete { parts[parts.count - 1] += lines[block.start...] }
                    next = lines.count
                    break
                }
                if block.versions.isEmpty { parts[parts.count - 1] += lines[(block.start + 1)..<end] } else { parts.append([]) }
                next = end + 1
            }
            if next < lines.count { parts[parts.count - 1] += lines[next...] }
            let versions = blocks.last { $0.end != nil && !$0.versions.isEmpty }?.versions ?? []
            guard parts.count > 1 || !complete && blocks.last?.end == nil else { return (parts[0].joined(separator: "\n"), []) }
            return (parts.map { trimmed($0[...]) }.filter { !$0.isEmpty }.joined(separator: "\n\n"), versions)
        }

        /// `text` with no block of versions in it, for what isn't an @question's answer (a writing task the CLI's session
        /// answers: `Converter.sessionStream`), where nothing reads one: the block's first version where it offers any
        /// (what the drafts rule has the model write around one is a sentence about it), else the answer around it.
        public static func writing(_ text: String, complete: Bool) -> String {
            let (answer, versions) = parse(text, complete: complete)
            return versions.first ?? answer
        }

        /// `answer` and `versions` as the model wrote them (`parse` the other way round): what an earlier round is in the
        /// request, and what a saved conversation goes on from.
        public static func text(_ answer: String, versions: [String]) -> String {
            guard !versions.isEmpty else { return answer }
            let block = "```\(tag)\n" + versions.joined(separator: "\n\(separator)\n") + "\n```"
            return answer.isEmpty ? block : answer + "\n\n" + block
        }

        /// `text`'s lines, without their ends: "\n", "\r\n" or "\r" (none of them kept in a line, so none in the answer
        /// shown or a version). Split by Character, the standard library's, the same everywhere: "\r\n" is one, which
        /// `components(separatedBy: "\n")` splits on Apple's Foundation but not on Linux's (core-test (Linux), 0.7.8).
        static func lines(_ text: String) -> [String] {
            text.split(omittingEmptySubsequences: false) { $0 == "\n" || $0 == "\r\n" || $0 == "\r" }.map(String.init)
        }

        /// Whether `line` opens the block: "```drafts", in any case, spaces around it or after the backticks.
        static func isOpening(_ line: String) -> Bool {
            let line = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard line.hasPrefix("```") else { return false }
            return line.dropFirst(3).trimmingCharacters(in: .whitespaces).lowercased() == tag
        }

        /// Whether `line` closes it: "```" alone.
        static func isClosing(_ line: String) -> Bool { line.trimmingCharacters(in: .whitespacesAndNewlines) == "```" }

        /// Whether `line` is a fence inside a block: one opening a code block in a version ("```swift", or "```" alone
        /// where it is one of `bareOpenings`), or, with one open (`nested`), the "```" closing it. Not the block's: the
        /// line its versions go on to after it (review of 0.7.8: the bare fence closing a version's code closed the block
        /// early). Dropped, as every code fence is.
        static func isNested(_ line: String, nested: inout Bool, opens: Bool = false) -> Bool {
            let line = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard line.hasPrefix("```") else { return false }
            if nested {
                if line == "```" { nested = false }
                return true
            }
            guard line != "```" || opens else { return false }
            nested = true
            return true
        }

        /// The places in `lines` (an answer all in) of the "```" alone that open a code block in a version (review of
        /// 0.7.8: a code block with no language closed the block at its first fence, the rest of it shown as the answer).
        /// How many a block has up to the next block doesn't tell which closes it (a code block after it has them too:
        /// its text was taken into the last version). They pair up as code in its versions only up to the last pair
        /// after which the block plainly goes on: to another version (a `separator` line before the next bare fence),
        /// or to its end (nothing at all before the next one, nor before the next block or the answer's end: an empty
        /// code block, or one opened with nothing after it, is none). Else the first closes it, as while it comes in;
        /// one that never closes is the model's forgetting (`AICommand.closingBlock`).
        static func bareOpenings(_ lines: [String]) -> Set<Int> {
            var openings: Set<Int> = [], bare: [Int] = [], goesOn: [Bool] = [], tagged = false, inBlock = false
            // What is after the last bare fence so far: a separator line (not in code with a language), anything at all.
            var separated = false, empty = true
            func endFence() {
                if !bare.isEmpty { goesOn.append(separated || empty) }
                (separated, empty) = (false, true)
            }
            func endBlock() {
                endFence()
                // Pair k is bare[2k] and bare[2k + 1], the block going on after it where goesOn[2k + 1] says so.
                let pairs = stride(from: 1, to: bare.count, by: 2).filter { goesOn[$0] }.last.map { ($0 + 1) / 2 } ?? 0
                openings.formUnion((0..<pairs).map { bare[2 * $0] })
                (bare, goesOn) = ([], [])
            }
            for (index, line) in lines.enumerated() {
                let line = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if isOpening(line) {
                    endBlock()
                    (tagged, inBlock) = (false, true)
                } else if inBlock, line == "```", !tagged {
                    endFence()
                    bare.append(index)
                } else if inBlock {
                    // A fence of a code block with a language ("```swift") and the one closing it are no bare pair.
                    if line.hasPrefix("```") { tagged = line != "```" }
                    empty = empty && line.isEmpty
                    separated = separated || !tagged && line == separator
                }
            }
            endBlock()
            return openings
        }

        /// A block of `lines` (`scan`): its opening fence's line, its closing one's (nil: not closed), its versions.
        struct Block {
            var start: Int
            var end: Int?
            var versions: [String]
        }

        /// The blocks in `lines`, in order: each split at the `separator` lines into its versions, each trimmed, the empty
        /// ones left out, at most `limit` (an AI command's: `AICommand.limit`); a code block in a version (`isNested`)
        /// neither closes it nor splits it, one with no language too once the answer is all in (`complete`: `bareOpenings`).
        static func scan(_ lines: [String], limit: Int = limit, complete: Bool = false) -> [Block] {
            var blocks: [Block] = [], index = 0
            let openings = complete ? bareOpenings(lines) : []
            while index < lines.count {
                guard isOpening(lines[index]) else {
                    index += 1
                    continue
                }
                var block = Block(start: index, end: nil, versions: []), nested = false, current: [String] = []
                func endVersion() {
                    let version = trimmed(current[...])
                    if !version.isEmpty { block.versions.append(version) }
                    current = []
                }
                index += 1
                while index < lines.count, block.end == nil {
                    let line = lines[index], inCode = nested
                    if isNested(line, nested: &nested, opens: openings.contains(index)) {
                        // a code block's fence: not part of the version
                    } else if !inCode, isClosing(line) {
                        block.end = index
                    } else if !inCode, line.trimmingCharacters(in: .whitespacesAndNewlines) == separator {
                        endVersion()
                    } else {
                        current.append(line)
                    }
                    index += 1
                }
                endVersion()
                block.versions = Array(block.versions.prefix(limit))
                blocks.append(block)
            }
            return blocks
        }

        /// Whether the last line so far (`line`, `before` it the others) may be the start of the opening fence, still
        /// coming in: "`", "``", "```d" … "```draft", or "```" where it would open a fence (not close one: an even
        /// number of fences before it).
        private static func mayOpen(_ line: String, after before: ArraySlice<String>) -> Bool {
            let line = line.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !line.isEmpty, ("```" + tag).hasPrefix(line), line != "```" + tag else { return false }
            guard line == "```" else { return true }
            return before.filter { $0.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("```") }.count % 2 == 0
        }

        private static func trimmed(_ lines: ArraySlice<String>) -> String {
            lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}
