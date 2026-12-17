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
    /// Every caller reads it line by line as `Scanner` says (its rules: fences and code in a version, the separator, an
    /// answer that ends in the block, a line still coming in).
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
        /// the last one's versions offered. Read as `Scanner` says.
        public static func parse(_ text: String, complete: Bool, limit: Int = limit) -> (answer: String, versions: [String]) {
            let lines = settled(Self.lines(text), complete: complete)
            return split(lines, scan(lines, limit: limit).blocks, unclosed: complete ? .shown : .hidden)
        }

        /// What a block never closed is (`split`): no block, its lines the answer's as written (an `@question` answer all
        /// in); hidden, no versions yet (one still coming in); closed where the answer ends (an AI command's).
        enum Unclosed { case shown, hidden, closed }

        /// `lines` as the answer to show and the versions it offers, `blocks` read out of them (`scan`): the answer around
        /// the blocks, a block of versions splitting it (each part trimmed, an empty line between them), an empty one's
        /// fences gone; the versions the last block's that has any.
        static func split(_ lines: [String], _ blocks: [Block], unclosed: Unclosed) -> (answer: String, versions: [String]) {
            guard !blocks.isEmpty else { return (lines.joined(separator: "\n"), []) }
            var parts: [[String]] = [[]], next = 0
            for block in blocks {
                parts[parts.count - 1] += lines[next..<block.start]
                next = lines.count
                guard let end = block.end ?? (unclosed == .closed ? lines.count : nil) else {
                    if unclosed == .shown { parts[parts.count - 1] += lines[block.start...] }
                    break
                }
                if block.versions.isEmpty { parts[parts.count - 1] += lines[(block.start + 1)..<end] } else { parts.append([]) }
                next = end + 1
            }
            if next < lines.count { parts[parts.count - 1] += lines[next...] }
            let versions = blocks.last { ($0.end != nil || unclosed == .closed) && !$0.versions.isEmpty }?.versions ?? []
            let hidden = unclosed == .hidden && blocks.last?.end == nil
            guard parts.count > 1 || hidden else { return (parts[0].joined(separator: "\n"), []) }
            return (parts.map { trimmed($0[...]) }.filter { !$0.isEmpty }.joined(separator: "\n\n"), versions)
        }

        /// `text` with no block of versions in it, for what isn't an @question's answer (a writing task the CLI's session
        /// answers: `Converter.sessionStream`, on the lines as the converter cleans them), where nothing reads one: the
        /// block's first version where it offers any, a block never closed read as closed where the text ends (what the
        /// drafts rule has the model write around one is a sentence about it), else the answer around it. Still coming
        /// in (not `complete`), the first version so far; a block opened with none yet, or a last line held back in the
        /// answer (`settled`: "```dr", which may yet open one), has nothing new to show (nil), not the sentence before it
        /// (reviews of #308: it showed first, then the version).
        public static func writing(_ text: String, complete: Bool) -> String? {
            let all = Self.lines(text), lines = settled(all, complete: complete), (blocks, place) = scan(lines)
            let (answer, versions) = split(lines, blocks, unclosed: .closed)
            if let first = versions.first { return first }
            let mayOpen = lines.count < all.count && place == .answer
            return !complete && (blocks.last.map { $0.end == nil } == true || mayOpen) ? nil : answer
        }

        /// `answer` and `versions` as the model wrote them (`parse` the other way round): what an earlier round is in the
        /// request, and what a saved conversation goes on from. A version with a line that reads otherwise in the block (a
        /// fence, a separator: YAML front matter) goes in a code block of its own (`written`), so that reading it again
        /// gives it back as it was (`Composer.loadThread`).
        public static func text(_ answer: String, versions: [String]) -> String {
            guard !versions.isEmpty else { return answer }
            let block = "```\(tag)\n" + versions.map(written).joined(separator: "\n\(separator)\n") + "\n```"
            return answer.isEmpty ? block : answer + "\n\n" + block
        }

        /// `text`'s lines, without their ends: "\n", "\r\n" or "\r" (none of them kept in a line, so none in the answer
        /// shown or a version). Split by Character, the standard library's, the same everywhere: "\r\n" is one, which
        /// `components(separatedBy: "\n")` splits on Apple's Foundation but not on Linux's (core-test (Linux), 0.7.8).
        static func lines(_ text: String) -> [String] {
            text.split(omittingEmptySubsequences: false) { $0 == "\n" || $0 == "\r\n" || $0 == "\r" }.map(String.init)
        }

        static func trimmed(_ lines: ArraySlice<String>) -> String {
            lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}
